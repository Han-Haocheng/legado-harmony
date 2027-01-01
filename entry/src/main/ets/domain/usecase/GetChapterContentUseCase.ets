import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { BookSourceDao } from '../../data/dao/BookSourceDao';
import { NoStackTraceException } from '../../exception/NoStackTraceException';

/**
 * 上游 model/webBook/WebBook 的**窄口替身**（C 类：平台替身）。
 *
 * 上游 GetChapterContentUseCase 直接调 WebBook 的三个 suspend 静态方法；本端 model/webBook/WebBook
 * 整块尚未移植（产品树里只有 UI 注释提到它），所以把用例**实际用到的**三个入口收成这个端口，
 * 由接入方注入实现（在线抓取管线就绪后实现本接口即可，用例与调用方都不用改）。
 *
 * 替身可证范围：用例的分支与顺序（书源缺失抛错、tocUrl 为空先取详情、目录取失败抛错、正文取不到由调用方决定）。
 * 替身失效范围：真实抓取（网络、规则解析、缓存）、WebBook 内部的并发与重试 —— 这些都在端口实现方，本类不证明。
 * 因此**不得**把本端口的空实现行为当成上游语义。
 */
export interface WebBookPort {
  /** 上游 WebBook.getBookInfoAwait(source, book)：tocUrl 为空时先取书籍详情（会回写 book.tocUrl） */
  getBookInfo(source: BookSource, book: Book): Promise<void>;

  /** 上游 WebBook.getChapterListAwait(source, book)：返回目录（失败即抛错，对应上游 Result 的 getOrThrow） */
  getChapterList(source: BookSource, book: Book): Promise<BookChapter[]>;

  /** 上游 WebBook.getContentAwait(source, book, chapter, nextChapterUrl, false)：返回正文 */
  getContent(source: BookSource, book: Book, chapter: BookChapter, nextChapterUrl: string | null): Promise<string>;
}

/** 上游 getToc 的返回 Pair<List<BookChapter>, BookSource>（ArkTS 无 Pair，用具名字段） */
export interface TocBundle {
  toc: BookChapter[];
  source: BookSource;
}

/**
 * 章节正文用例 —— 上游 domain/usecase/GetChapterContentUseCase.kt（58 行）的接入版。
 * CheckBookContentQualityUseCase 只用到 getToc / getContent，本端按该调用面接入；
 * 上游第三个方法 getDurChapterIndex 未接入（它只转发 help/book/BookHelp.getDurChapter，
 * 本端 BookHelp 已有同语义的 static getDurChapter，接入时一行转发即可，本次不预制无调用方的方法）。
 *
 * 与上游的形状差异（平台边界，逐条登记）：
 *   1) suspend → async/Promise（本端没有协程）。
 *   2) 构造参数 (bookSourceDao, bookChapterDao) → (bookSourceDao, webBook)：上游 bookChapterDao 在本类里
 *      **一次都没用**（只声明了字段），本端不复制这个未用依赖；WebBook 静态调用改成注入端口（见 WebBookPort）。
 *   3) 书源不存在时上游抛 NoStackTraceException("书源不存在")，本端复用同一异常类（exception/NoStackTraceException.ets）。
 */
export class GetChapterContentUseCase {
  private readonly bookSourceDao: BookSourceDao;
  private readonly webBook: WebBookPort;

  constructor(bookSourceDao: BookSourceDao, webBook: WebBookPort) {
    this.bookSourceDao = bookSourceDao;
    this.webBook = webBook;
  }

  /** 上游 getToc(book: Book): Pair<List<BookChapter>, BookSource> */
  async getToc(book: Book): Promise<TocBundle> {
    const source: BookSource | null = await this.bookSourceDao.getBookSource(book.origin);
    if (source === null) {
      throw new NoStackTraceException('书源不存在');
    }
    if (book.tocUrl.length === 0) {
      await this.webBook.getBookInfo(source, book);
    }
    const toc: BookChapter[] = await this.webBook.getChapterList(source, book);
    return { toc: toc, source: source };
  }

  /** 上游 getContent(book, chapter, nextChapterUrl): String */
  async getContent(book: Book, chapter: BookChapter, nextChapterUrl: string | null): Promise<string> {
    const source: BookSource | null = await this.bookSourceDao.getBookSource(book.origin);
    if (source === null) {
      throw new NoStackTraceException('书源不存在');
    }
    return this.webBook.getContent(source, book, chapter, nextChapterUrl);
  }
}
