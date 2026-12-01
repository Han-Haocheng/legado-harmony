import { Book } from '../../data/entities/Book';
import { BookSource } from '../../data/entities/BookSource';

/**
 * 上游 domain/usecase/ImportBookshelfUseCase.kt（110 行）的 1:1 落地。
 *
 * 文本分三路：绝对 URL 先下载再递归；JSON 数组走 importByJson；其它抛「格式不对」。
 * importByJson：书源全启用列表逐个 preciseSearchAwait，命中后同 url 已存在则 update，
 * 否则 insert；groupId > 0 时先写进分组。调进度回调前先吐「导入中...」。
 *
 * TODO(接入)：
 *  1. 上游 Context/Uri 读文本、OkHttp 下载 → ImportTextPort；
 *  2. BookRepository（getBook(name,author)/getBook(bookUrl)/insert/update）、
 *     BookSourceRepository.getAllEnabledPart()、WebBook.preciseSearchAwait、下载设置 threadCount → 端口；
 *  3. **并发降级**：上游用 `Semaphore(threadCount)` 限制并发，本端先串行处理（语义等价、吞吐不同），
 *     待产品有协程池后再按 threadCount 恢复并发；
 *  4. GSON.fromJsonArray → JSON.parse + 类型检查（非法 JSON 抛错，与上游一致）。
 */
export interface ImportTextPort {
  readUri(uri: string): Promise<string>;

  downloadText(url: string): Promise<string>;
}

export interface ImportBookPort {
  getBookByUrl(bookUrl: string): Promise<Book | null>;

  getBookByNameAuthor(name: string, author: string): Promise<Book | null>;

  insert(book: Book): Promise<void>;

  update(book: Book): Promise<void>;
}

export interface ImportSourcePart {
  getBookSource(): Promise<BookSource | null>;
}

export interface ImportSourcePort {
  getAllEnabledPart(): Promise<ImportSourcePart[]>;
}

export interface ImportWebBookPort {
  preciseSearchAwait(source: BookSource, name: string, author: string): Promise<Book | null>;
}

export interface ImportSettingsPort {
  threadCount(): number;
}

/** 上游 `Result<Unit>`：ArkTS 无 Result，改成显式成败对象。 */
/** 备份 JSON 的单行形状：只有 name/author 是导入判定用的键，其余忽略。 */
interface ImportedBookJson {
  name?: string;
  author?: string;
}

export class ImportBookshelfResult {
  success: boolean;
  message: string;

  constructor(success: boolean, message: string) {
    this.success = success;
    this.message = message;
  }
}

export class ImportBookshelfUseCase {
  private readonly textPort: ImportTextPort;
  private readonly bookRepository: ImportBookPort;
  private readonly bookSourceRepository: ImportSourcePort;
  private readonly webBook: ImportWebBookPort;
  private readonly settings: ImportSettingsPort;

  constructor(textPort: ImportTextPort, bookRepository: ImportBookPort,
    bookSourceRepository: ImportSourcePort, webBook: ImportWebBookPort, settings: ImportSettingsPort) {
    this.textPort = textPort;
    this.bookRepository = bookRepository;
    this.bookSourceRepository = bookSourceRepository;
    this.webBook = webBook;
    this.settings = settings;
  }

  /** 上游 `import(str: String, groupId: Long, onProgress)` */
  async importText(str: string, groupId: number,
    onProgress: (message: string) => Promise<void> = async (message: string): Promise<void> => {}): Promise<ImportBookshelfResult> {
    try {
      const text: string = str.trim();
      if (ImportBookshelfUseCase.isAbsUrl(text)) {
        const downloaded: string = await this.textPort.downloadText(text);
        return await this.importText(downloaded, groupId, onProgress);
      }
      if (ImportBookshelfUseCase.isJsonArray(text)) {
        await this.importByJson(text, groupId, onProgress);
        return new ImportBookshelfResult(true, '');
      }
      return new ImportBookshelfResult(false, '格式不对');
    } catch (err) {
      const error: Error = err as Error;
      return new ImportBookshelfResult(false, error.message);
    }
  }

  /** 上游第二个重载 `import(uri: Uri, ...)`：ArkTS 无重载，改名为 importFromUri。 */
  async importFromUri(uri: string, groupId: number,
    onProgress: (message: string) => Promise<void> = async (message: string): Promise<void> => {}): Promise<ImportBookshelfResult> {
    try {
      const text: string = await this.textPort.readUri(uri);
      return await this.importText(text, groupId, onProgress);
    } catch (err) {
      const error: Error = err as Error;
      return new ImportBookshelfResult(false, error.message);
    }
  }

  private async importByJson(json: string, groupId: number,
    onProgress: (message: string) => Promise<void>): Promise<void> {
    await onProgress('导入中...');
    const parts: ImportSourcePart[] = await this.bookSourceRepository.getAllEnabledPart();
    const parsed: object = JSON.parse(json);
    if (!Array.isArray(parsed)) {
      throw new Error('格式不对');
    }
    const rows: object[] = parsed as object[];

    for (const row of rows) {
      const bookInfo: ImportedBookJson = row as ImportedBookJson;
      const name: string = bookInfo.name === undefined ? '' : bookInfo.name;
      const author: string = bookInfo.author === undefined ? '' : bookInfo.author;
      if (name.length === 0 || (await this.bookRepository.getBookByNameAuthor(name, author)) !== null) {
        continue;
      }
      let foundBook: Book | null = null;
      for (const part of parts) {
        const source: BookSource | null = await part.getBookSource();
        if (source === null) {
          continue;
        }
        foundBook = await this.webBook.preciseSearchAwait(source, name, author);
        if (foundBook !== null) {
          break;
        }
      }
      if (foundBook !== null) {
        const book: Book = foundBook;
        if (groupId > 0) {
          book.group = groupId;
          if (await this.bookRepository.getBookByUrl(book.bookUrl) !== null) {
            await this.bookRepository.update(book);
          } else {
            await this.bookRepository.insert(book);
          }
        } else if (await this.bookRepository.getBookByUrl(book.bookUrl) !== null) {
          await this.bookRepository.update(book);
        } else {
          await this.bookRepository.insert(book);
        }
      }
      // 上游命中不到时只 toast「没有搜索到<name><author>」，不中断整批导入；toast 由 UI 层负责。
    }
  }

  private static isAbsUrl(text: string): boolean {
    return text.startsWith('http://') || text.startsWith('https://');
  }

  private static isJsonArray(text: string): boolean {
    return text.startsWith('[');
  }
}
