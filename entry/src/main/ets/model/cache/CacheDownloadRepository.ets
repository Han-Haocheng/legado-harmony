import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { BookChapterDao } from '../../data/dao/BookChapterDao';
import { NoStackTraceException } from '../../service/localBook/import/Models';

/** 上游 kotlinx.coroutines.CoroutineStart 的投影（本类只用到 DEFAULT / LAZY 两态） */
export class CoroutineStart {
  static readonly DEFAULT: string = 'DEFAULT';
  static readonly LAZY: string = 'LAZY';
}

/** 上游 CoroutineScope 的投影：本端没有协程作用域，只需一个可传入的标记对象 */
export interface CoroutineScopeLike {
  readonly name: string;
}

/** 上游 CoroutineContext 的投影（同上） */
export interface CoroutineContextLike {
  readonly name: string;
}

/** 上游 kotlinx.coroutines.sync.Semaphore 的投影：只作参数透传，本类不消费 */
export interface SemaphoreLike {
  readonly permits: number;
}

/** 上游 suspend (completed: Int, total: Int) -> Unit 的回调形状 */
export type ProgressCallback = (completed: number, total: number) => Promise<void>;

/**
 * 上游 Coroutine.async(...) 返回值的投影。
 *
 * 上游是「可 LAZY 启动的 Deferred」：LAZY 时构造完成但任务体不跑，start() 才跑。
 * 本端没有协程调度器，所以把它做成一个惰性 Promise 句柄——语义对齐的是上游被本类用到的
 * 那部分：构造不执行、startNow() 之后才执行且只执行一次、await() 复用同一结果。
 */
export class CacheTask<T> {
  private readonly block: () => Promise<T>;
  private started: Promise<T> | null = null;

  constructor(block: () => Promise<T>) {
    this.block = block;
  }

  get isStarted(): boolean {
    return this.started !== null;
  }

  /** 上游 Coroutine.start()/await()：首次调用才真正跑任务体 */
  startNow(): Promise<T> {
    if (this.started === null) {
      this.started = this.block();
    }
    return this.started;
  }

  await(): Promise<T> {
    return this.startNow();
  }
}

/**
 * 上游 help/book/BookHelp 的图片缓存面（本类消费的 6 个方法）。
 *
 * 为什么是端口而不是直接 import：产品侧 help/book/BookHelp.ets 目前只转到「书名/作者/目录定位」
 * 那一批，hasExplicitImageContent / hasImageContent / hasContent / getContent / saveImages /
 * isChapterImageCacheComplete 都还没转写。按本仓 3c/3d 口径，不写透传替身，改成显式端口，
 * 等 BookHelp 的图片缓存批次落地后由 AppModule 注入真实实现。
 */
export interface BookCachePort {
  hasExplicitImageContent(book: Book, chapter: BookChapter): boolean;

  hasImageContent(book: Book, chapter: BookChapter): boolean;

  hasContent(book: Book, chapter: BookChapter): boolean;

  /** 上游 BookHelp.getContent(book, chapter)：正文缺失返回 null */
  getContent(book: Book, chapter: BookChapter): string | null;

  /** 上游 BookHelp.saveImages(..., concurrentCount, onProgress, explicitDownload)：返回失败数 */
  saveImages(bookSource: BookSource, book: Book, chapter: BookChapter, content: string,
    concurrentCount: number, onProgress: ProgressCallback | null, explicitDownload: boolean): Promise<number>;

  /** 上游 BookHelp.isChapterImageCacheComplete(book, chapter, failures) */
  isChapterImageCacheComplete(book: Book, chapter: BookChapter, failures: number): boolean;
}

/**
 * 上游 model/webBook/WebBook 的取正文面（本类消费的 2 个方法）。
 *
 * 同理：WebBook（509 行，书源网络）尚未产品化，这里只声明端口，不写假实现。
 */
export interface ContentDownloadPort {
  /** 上游 WebBook.getContent(scope, bookSource, book, chapter, context, start, executeContext, semaphore) */
  getContent(scope: CoroutineScopeLike, bookSource: BookSource, book: Book, chapter: BookChapter,
    context: CoroutineContextLike, start: string, executeContext: CoroutineContextLike,
    semaphore: SemaphoreLike | null): CacheTask<string>;

  /** 上游 WebBook.getContentAwait(bookSource, book, chapter) */
  getContentAwait(bookSource: BookSource, book: Book, chapter: BookChapter): Promise<string>;
}

/**
 * 上游 model/cache/CacheDownloadRepository.kt（108 行）的产品侧落地。
 *
 * 它本身没有业务逻辑，全是委托编排：把参数原样下传给 BookChapterDao / BookHelp / WebBook，
 * 并在两处用 NoStackTraceException 表达「图片缓存未完成」。因此本文件保持 1:1 的方法集合与
 * 调用顺序，差异只有绑定方式：
 *  - appDb.bookChapterDao -> 构造注入 data/dao/BookChapterDao（产品树已有实现）；
 *  - BookHelp 的图片缓存面 / WebBook -> BookCachePort / ContentDownloadPort（见上，产品侧未转写）；
 *  - Coroutine / CoroutineScope / CoroutineContext / Semaphore -> CacheTask / 同名投影接口。
 */
export class CacheDownloadRepository {
  private readonly bookChapterDao: BookChapterDao;
  /** null = 端口未装配（见构造函数注释与 requireCachePort/requireContentPort） */
  private readonly bookCache: BookCachePort | null;
  private readonly contentDownload: ContentDownloadPort | null;

  /**
   * 端口是可选的：产品树目前还没有这两个端口的实现，AppModule 只装配 DAO（见 init）。
   * 传入 null 时实例仍可构造，但用到端口的方法会抛可读错误——不静默返回假值。
   */
  constructor(bookChapterDao: BookChapterDao, bookCache: BookCachePort | null = null,
    contentDownload: ContentDownloadPort | null = null) {
    this.bookChapterDao = bookChapterDao;
    this.bookCache = bookCache;
    this.contentDownload = contentDownload;
  }

  /** 上游 getChapter(bookUrl, index) */
  async getChapter(bookUrl: string, index: number): Promise<BookChapter | null> {
    return this.bookChapterDao.getChapter(bookUrl, index);
  }

  /**
   * 端口取用点：未装配就抛可读错误（fail-closed）。
   * 为什么不在构造时强制：产品树还没有 BookHelp 图片缓存批次与 WebBook，
   * 强行要求实现就只能造假替身（本仓 3c/3d 明令禁止）。
   */
  private requireCachePort(): BookCachePort {
    // 先落到局部常量再判空：ArkTS 不对 this.xxx 的只读字段做窄化，
    // 直接 return this.bookCache 会报「BookCachePort | null 不可赋给 BookCachePort」。
    const port: BookCachePort | null = this.bookCache;
    if (port === null) {
      throw new Error('BookCachePort 未装配：help/book/BookHelp.ets 的图片缓存批次尚未转写');
    }
    return port;
  }

  private requireContentPort(): ContentDownloadPort {
    const port: ContentDownloadPort | null = this.contentDownload;
    if (port === null) {
      throw new Error('ContentDownloadPort 未装配：model/webBook/WebBook.ets 尚未转写');
    }
    return port;
  }

  /** 上游 hasImageContent：explicitDownload 决定走「显式图片下载」还是「普通图片内容」判定 */
  hasImageContent(book: Book, chapter: BookChapter, explicitDownload: boolean = false): boolean {
    const cache: BookCachePort = this.requireCachePort();
    if (explicitDownload) {
      return cache.hasExplicitImageContent(book, chapter);
    }
    return cache.hasImageContent(book, chapter);
  }

  /** 上游 hasContent(book, chapter) */
  hasContent(book: Book, chapter: BookChapter): boolean {
    return this.requireCachePort().hasContent(book, chapter);
  }

  /** 上游 saveCachedImagesTask：返回 LAZY 任务，startNow()/await() 才真正下图片 */
  saveCachedImagesTask(scope: CoroutineScopeLike, context: CoroutineContextLike, bookSource: BookSource,
    book: Book, chapter: BookChapter, start: string = CoroutineStart.LAZY,
    onProgress: ProgressCallback | null = null, explicitDownload: boolean = false): CacheTask<void> {
    const task: CacheTask<void> = new CacheTask<void>(async (): Promise<void> => {
      await this.saveCachedImagesAwait(bookSource, book, chapter, onProgress, explicitDownload);
    });
    // 上游非 LAZY 的 start 会立即执行；本端按同一语义在这里就启动
    if (start !== CoroutineStart.LAZY) {
      task.startNow();
    }
    return task;
  }

  /** 上游 saveCachedImagesAwait：缺正文 / 缓存不完整各自抛 NoStackTraceException（文案逐字） */
  async saveCachedImagesAwait(bookSource: BookSource, book: Book, chapter: BookChapter,
    onProgress: ProgressCallback | null = null, explicitDownload: boolean = false): Promise<void> {
    const cache: BookCachePort = this.requireCachePort();
    const content: string | null = cache.getContent(book, chapter);
    if (content === null) {
      throw new NoStackTraceException(book.name + ' ' + chapter.title + ' 图片缓存未完成：缺少正文');
    }
    const failures: number =
      await cache.saveImages(bookSource, book, chapter, content, 1, onProgress, explicitDownload);
    if (!cache.isChapterImageCacheComplete(book, chapter, failures)) {
      throw new NoStackTraceException(book.name + ' ' + chapter.title + ' 图片缓存未完成');
    }
  }

  /** 上游 downloadContentTask：透传 semaphore，供外部并发闸门使用 */
  downloadContentTask(scope: CoroutineScopeLike, bookSource: BookSource, book: Book, chapter: BookChapter,
    context: CoroutineContextLike, start: string = CoroutineStart.LAZY,
    executeContext: CoroutineContextLike | null = null,
    semaphore: SemaphoreLike | null = null): CacheTask<string> {
    const execute: CoroutineContextLike = executeContext === null ? context : executeContext;
    return this.requireContentPort()
      .getContent(scope, bookSource, book, chapter, context, start, execute, semaphore);
  }

  /** 上游 cacheContentTask：包一层 task，任务体才调 getContentAwait */
  cacheContentTask(scope: CoroutineScopeLike, bookSource: BookSource, book: Book, chapter: BookChapter,
    context: CoroutineContextLike, start: string = CoroutineStart.LAZY,
    executeContext: CoroutineContextLike | null = null): CacheTask<string> {
    const download: ContentDownloadPort = this.requireContentPort();
    const task: CacheTask<string> = new CacheTask<string>(async (): Promise<string> => {
      return download.getContentAwait(bookSource, book, chapter);
    });
    if (start !== CoroutineStart.LAZY) {
      task.startNow();
    }
    return task;
  }

  /** 上游 downloadContentAwait */
  async downloadContentAwait(bookSource: BookSource, book: Book, chapter: BookChapter): Promise<string> {
    return this.requireContentPort().getContentAwait(bookSource, book, chapter);
  }
}
