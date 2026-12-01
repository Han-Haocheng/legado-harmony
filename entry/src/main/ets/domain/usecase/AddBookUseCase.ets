import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';

/**
 * 上游 domain/usecase/AddBookUseCase.kt（80 行）的 1:1 落地。
 *
 * 按行拆分书链 → 已在架的直接计成功 → 取 baseUrl 找「添加书籍」源 → 找不到就逐条试
 * hasBookUrlPattern 的正则 → 建 Book → WebBook 拉详情/目录 → 同名同作者已在架则迁移并补目录，
 * 否则按 minOrder-1 排到书架最前。
 *
 * 上游外层没有 try：单条失败静默跳过（runCatching 包住详情抓取），因此这里也只吞单条异常。
 *
 * TODO(接入)：以下依赖在产品树均无实现，全部收成端口：
 *  BookRepository 的 getBook(name, author) / insertChapters / getMinOrder、
 *  BookSourceRepository 的 getHasBookUrlPattern / getBookSourceAddBook、
 *  WebBook 三个 await 入口、Book.migrateTo、NetworkUtils.getBaseUrl、两个设置网关。
 * 端口落地前本用例不可调用。
 */
export interface AddBookRepositoryPort {
  getBook(bookUrl: string): Promise<Book | null>;

  getBookByNameAuthor(name: string, author: string): Promise<Book | null>;

  insert(book: Book): Promise<void>;

  insertChapters(bookUrl: string, chapters: BookChapter[]): Promise<void>;

  getMinOrder(): Promise<number>;
}

export interface AddBookSourcePort {
  /** 上游 `List<BookSourcePart>`：每项惰性解出 BookSource */
  getHasBookUrlPattern(): Promise<AddBookSourcePart[]>;

  getBookSourceAddBook(baseUrl: string): Promise<BookSource | null>;
}

export interface AddBookSourcePart {
  getBookSource(): Promise<BookSource | null>;
}

export interface AddBookWebBookPort {
  getBookInfoAwait(source: BookSource, book: Book): Promise<Book>;

  getChapterListAwait(source: BookSource, book: Book): Promise<BookChapter[]>;
}

export interface AddBookMigrationPort {
  /** 上游 `Book.migrateTo(target, chapters, replaceEnabled, chineseConverterType)` */
  migrateTo(target: Book, source: Book, chapters: BookChapter[], replaceEnabled: boolean,
    chineseConverterType: number): Promise<void>;
}

export interface AddBookSettingsPort {
  replaceEnableDefault(): boolean;

  chineseConverterType(): number;
}

export interface AddBookNetworkPort {
  getBaseUrl(bookUrl: string): string | null;
}

export class AddBookUseCase {
  private readonly bookRepository: AddBookRepositoryPort;
  private readonly bookSourceRepository: AddBookSourcePort;
  private readonly otherSettings: AddBookSettingsPort;
  private readonly readSettings: AddBookSettingsPort;
  private readonly webBook: AddBookWebBookPort;
  private readonly migration: AddBookMigrationPort;
  private readonly network: AddBookNetworkPort;

  constructor(bookRepository: AddBookRepositoryPort, bookSourceRepository: AddBookSourcePort,
    otherSettings: AddBookSettingsPort, readSettings: AddBookSettingsPort,
    webBook: AddBookWebBookPort, migration: AddBookMigrationPort, network: AddBookNetworkPort) {
    this.bookRepository = bookRepository;
    this.bookSourceRepository = bookSourceRepository;
    this.otherSettings = otherSettings;
    this.readSettings = readSettings;
    this.webBook = webBook;
    this.migration = migration;
    this.network = network;
  }

  async execute(bookUrls: string, onProgress: (count: number) => Promise<void> = async (count: number): Promise<void> => {}): Promise<number> {
    let successCount: number = 0;
    const urls: string[] = bookUrls.split('\n');
    const hasBookUrlPattern: AddBookSourcePart[] = await this.bookSourceRepository.getHasBookUrlPattern();

    for (const url of urls) {
      const bookUrl: string = url.trim();
      if (bookUrl.length === 0) {
        continue;
      }
      if (await this.bookRepository.getBook(bookUrl) !== null) {
        successCount++;
        await onProgress(successCount);
        continue;
      }
      const baseUrl: string | null = this.network.getBaseUrl(bookUrl);
      if (baseUrl === null) {
        continue;
      }
      let source: BookSource | null = await this.bookSourceRepository.getBookSourceAddBook(baseUrl);
      if (source === null) {
        for (const part of hasBookUrlPattern) {
          try {
            const bs: BookSource | null = await part.getBookSource();
            if (bs === null) {
              continue;
            }
            const pattern: string | null = bs.bookUrlPattern;
            if (pattern === null) {
              continue;
            }
            if (new RegExp(pattern).test(bookUrl)) {
              source = bs;
              break;
            }
          } catch (err) {
            // 上游同样吞掉单源异常
          }
        }
      }
      if (source === null) {
        continue;
      }
      const book: Book = new Book();
      book.bookUrl = bookUrl;
      book.origin = source.bookSourceUrl;
      book.originName = source.bookSourceName;

      try {
        const bookInfo: Book = await this.webBook.getBookInfoAwait(source, book);
        const dbBook: Book | null = await this.bookRepository.getBookByNameAuthor(bookInfo.name, bookInfo.author);
        if (dbBook !== null) {
          const toc: BookChapter[] = await this.webBook.getChapterListAwait(source, bookInfo);
          await this.migration.migrateTo(dbBook, bookInfo, toc, this.otherSettings.replaceEnableDefault(),
            this.readSettings.chineseConverterType());
          await this.bookRepository.insert(bookInfo);
          await this.bookRepository.insertChapters(bookInfo.bookUrl, toc);
        } else {
          bookInfo.order = (await this.bookRepository.getMinOrder()) - 1;
          await this.bookRepository.insert(bookInfo);
        }
        successCount++;
        await onProgress(successCount);
      } catch (err) {
        // 上游 runCatching：单条失败只丢这条
      }
    }
    return successCount;
  }
}
