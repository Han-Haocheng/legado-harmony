import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { OtherSettingsGateway } from '../gateway/OtherSettingsGateway';
import { ReadSettingsGateway } from '../gateway/ReadSettingsGateway';
import { getBaseUrl } from '../../service/source/BookSourceUtils';

/**
 * 上游 domain/usecase/AddBookUseCase.kt（80 行）的 1:1 落地：按换行拆链接批量加书。
 *
 * 数据层/平台缺口（不在本批写域，按接口注入 + 登记；实现类补齐后可替换端口）：
 *  - BookRepository.getBook(name, author) 重载 → AddBookBookRepositoryPort.getBookByNameAuthor；
 *  - BookRepository.insertChapters(*chapters) → 产品既有签名 insertChapters(bookUrl, chapters)；
 *  - BookSourceRepository.getHasBookUrlPattern() / getBookSourceAddBook(baseUrl) → 同签名端口；
 *  - BookSourcePart.getBookSource()（上游同步读 Room）→ AddBookSourcePartPort.getBookSource(): Promise；
 *  - Book.migrateTo(newBook, toc, defaultReplaceEnabled, chineseConverterType) → AddBookBookMigrationPort.migrateTo；
 *  - WebBook.getBookInfoAwait / getChapterListAwait → AddBookWebBookPort（同 ChangeBookSourceUseCase 窄口做法）；
 *  - NetworkUtils.getBaseUrl → service/source/BookSourceUtils.getBaseUrl（README/WebDav 已复用该实现）。
 * 形态差异：suspend→async；gateway 的 `currentSettings` 属性→方法（`await currentSettings()`）。
 */
export interface AddBookBookRepositoryPort {
  /** 上游 BookRepository.getBook(bookUrl: String): Book? */
  getBookByUrl(bookUrl: string): Promise<Book | null>;

  /** 上游 BookRepository.getBook(name: String, author: String): Book? */
  getBookByNameAuthor(name: string, author: string): Promise<Book | null>;

  /** 上游 suspend fun insert(book: Book) */
  insert(book: Book): Promise<number>;

  /** 上游 suspend fun insertChapters(vararg chapters: BookChapter)；本端按产品既有签名带 bookUrl */
  insertChapters(bookUrl: string, chapters: BookChapter[]): Promise<void>;

  /** 上游 suspend fun getMinOrder(): Int */
  getMinOrder(): Promise<number>;
}

export interface AddBookSourcePartPort {
  /** 上游 BookSourcePart.getBookSource(): BookSource? */
  getBookSource(): Promise<BookSource | null>;
}

export interface AddBookBookSourceRepositoryPort {
  /** 上游 suspend fun getBookSourceAddBook(baseUrl: String): BookSource? */
  getBookSourceAddBook(baseUrl: string): Promise<BookSource | null>;

  /** 上游 suspend fun getHasBookUrlPattern(): List<BookSourcePart> */
  getHasBookUrlPattern(): Promise<AddBookSourcePartPort[]>;
}

export interface AddBookWebBookPort {
  /** 上游 WebBook.getBookInfoAwait(bookSource, book): Book */
  getBookInfoAwait(bookSource: BookSource, book: Book): Promise<Book>;

  /** 上游 WebBook.getChapterListAwait(bookSource, book): Result<List<BookChapter>>（本端失败即抛） */
  getChapterListAwait(bookSource: BookSource, book: Book): Promise<BookChapter[]>;
}

export interface AddBookBookMigrationPort {
  /** 上游 Book.migrateTo(newBook, toc, defaultReplaceEnabled, chineseConverterType): Book */
  migrateTo(oldBook: Book, newBook: Book, toc: BookChapter[], defaultReplaceEnabled: boolean,
    chineseConverterType: number): Promise<Book>;
}

export class AddBookUseCase {
  private readonly bookRepository: AddBookBookRepositoryPort;
  private readonly bookSourceRepository: AddBookBookSourceRepositoryPort;
  private readonly otherSettingsGateway: OtherSettingsGateway;
  private readonly readSettingsGateway: ReadSettingsGateway;
  private readonly webBook: AddBookWebBookPort;
  private readonly bookMigration: AddBookBookMigrationPort;

  constructor(
    bookRepository: AddBookBookRepositoryPort,
    bookSourceRepository: AddBookBookSourceRepositoryPort,
    otherSettingsGateway: OtherSettingsGateway,
    readSettingsGateway: ReadSettingsGateway,
    webBook: AddBookWebBookPort,
    bookMigration: AddBookBookMigrationPort,
  ) {
    this.bookRepository = bookRepository;
    this.bookSourceRepository = bookSourceRepository;
    this.otherSettingsGateway = otherSettingsGateway;
    this.readSettingsGateway = readSettingsGateway;
    this.webBook = webBook;
    this.bookMigration = bookMigration;
  }

  async execute(bookUrls: string,
    onProgress: (count: number) => Promise<void> = async (count: number): Promise<void> => {}): Promise<number> {
    let successCount: number = 0;
    const urls: string[] = bookUrls.split('\n');
    const hasBookUrlPattern: AddBookSourcePartPort[] = await this.bookSourceRepository.getHasBookUrlPattern();

    for (const url of urls) {
      const bookUrl: string = url.trim();
      if (bookUrl.length === 0) {
        continue;
      }
      if ((await this.bookRepository.getBookByUrl(bookUrl)) !== null) {
        successCount++;
        await onProgress(successCount);
        continue;
      }
      const baseUrl: string | null = getBaseUrl(bookUrl);
      if (baseUrl === null) {
        continue;
      }
      let source: BookSource | null = await this.bookSourceRepository.getBookSourceAddBook(baseUrl);
      if (source === null) {
        for (const bookSourcePart of hasBookUrlPattern) {
          try {
            const bs: BookSource | null = await bookSourcePart.getBookSource();
            if (bs === null) {
              continue;
            }
            const pattern: string | null = bs.bookUrlPattern;
            if (pattern === null) {
              continue;
            }
            if (AddBookUseCase.matchesFull(bookUrl, pattern)) {
              source = bs;
              break;
            }
          } catch (err) {
            // 上游 catch (_: Exception) {}：单源正则/读取异常不中断回退扫描
          }
        }
      }
      if (source === null) {
        continue;
      }
      const bookSource: BookSource = source;
      const book: Book = new Book();
      book.bookUrl = bookUrl;
      book.origin = bookSource.bookSourceUrl;
      book.originName = bookSource.bookSourceName;

      try {
        const bookInfo: Book = await this.webBook.getBookInfoAwait(bookSource, book);
        const dbBook: Book | null = await this.bookRepository.getBookByNameAuthor(bookInfo.name, bookInfo.author);
        if (dbBook !== null) {
          const toc: BookChapter[] = await this.webBook.getChapterListAwait(bookSource, bookInfo);
          const defaultReplaceEnabled: boolean =
            (await this.otherSettingsGateway.currentSettings()).replaceEnableDefault;
          const chineseConverterType: number =
            (await this.readSettingsGateway.currentSettings()).chineseConverterType;
          await this.bookMigration.migrateTo(dbBook, bookInfo, toc, defaultReplaceEnabled, chineseConverterType);
          await this.bookRepository.insert(bookInfo);
          await this.bookRepository.insertChapters(bookInfo.bookUrl, toc);
        } else {
          bookInfo.order = (await this.bookRepository.getMinOrder()) - 1;
          await this.bookRepository.insert(bookInfo);
        }
        successCount++;
        await onProgress(successCount);
      } catch (err) {
        // 上游 kotlin.runCatching { ... }：单条链接失败不中断整批，也不计成功、不回调进度
      }
    }
    return successCount;
  }

  /** 上游 bookUrl.matches(pattern.toRegex())：Kotlin Regex.matches 要求整个串匹配（JS test 默认子串匹配）。 */
  private static matchesFull(bookUrl: string, pattern: string): boolean {
    const regex: RegExp = new RegExp(pattern);
    const match: RegExpExecArray | null = regex.exec(bookUrl);
    return match !== null && match.index === 0 && match[0].length === bookUrl.length;
  }
}
