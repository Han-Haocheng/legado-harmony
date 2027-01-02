/**
 * 上游：app/src/main/java/io/legado/app/help/book/VideoBookPreloader.kt（60 行）
 *
 * 视频书加入书架后先把详情和目录补齐：不预取的话，播放页打开时要串行等「详情 → 目录 → 正文」三次请求。
 * 幂等（同一本书在预取完成前重复调用只跑一次）；最多 4 个并发（对应上游 Semaphore(MAX_CONCURRENT)）。
 *
 * 平台替换（平台替身，档 4；登记见 docs/known-deviations.md「help 批 H5」）：
 *  - Koin `GlobalContext.get().get<VideoContentRepository/BookRepository>()` + `appDb.*Dao` → 可注入
 *    `VideoBookPreloaderDeps`（`configure(deps)`）；未注入时不预热（preload 内的异常按上游 catch Throwable 吞掉），
 *    对应上游「预取是尽力而为，失败留给播放页自己重试」。失效范围：未接线前视频书加入书架不会预热。
 *  - `CoroutineScope(SupervisorJob() + Dispatchers.IO)` + `launch` → 异步 Promise 任务（preload 仍为 void 入口）；
 *    另导出 `whenIdle()`（测试/接线等待点，上游无对应物）：等所有已启动预取结束。
 *  - `kotlinx.coroutines.sync.Semaphore(4)` + `withPermit` → 本类 permit 计数 + FIFO 等待队列（最多 4 个在跑，第 5 个等待）。
 *  - `ConcurrentHashMap.newKeySet<String>()` → Set<string>（单线程事件循环；失效范围：多线程并发调用）。
 *  - `Book.isVideo` → 产品 Book.isVideo（同一实现）；`chapter.index = index` 逐项赋值照抄上游。
 *  - `BookRepository.replaceChaptersAndUpdateBook(book, chapters, oldBookUrl)` → 端口方法（上游同名方法，本端 BookRepository
 *    尚未搬运，接线时由 deps 提供实现；不在本类内联第二份）。
 */
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';

/** 上游依赖收成端口：appDb（bookDao / bookChapterDao / bookSourceDao）+ VideoContentRepository + BookRepository。 */
export interface VideoBookPreloaderDeps {
  getBook(bookUrl: string): Promise<Book | null>;
  getChapterList(bookUrl: string): Promise<BookChapter[]>;
  getBookSource(origin: string): Promise<BookSource | null>;
  loadBookInfo(source: BookSource, book: Book): Promise<void>;
  loadChapters(source: BookSource, book: Book): Promise<BookChapter[]>;
  replaceChaptersAndUpdateBook(book: Book, chapters: BookChapter[], oldBookUrl: string): Promise<void>;
}

/** 上游 `object VideoBookPreloader` → ArkTS 静态类。 */
export class VideoBookPreloader {
  private static readonly MAX_CONCURRENT: number = 4;
  private static deps: VideoBookPreloaderDeps | null = null;
  private static readonly runningKeys: Set<string> = new Set<string>();
  private static active: number = 0;
  private static readonly permitWaiters: (() => void)[] = [];
  private static readonly idleWaiters: (() => void)[] = [];

  /** 接线/测试注入点（对应上游 Koin 单例与 appDb 全局）。 */
  static configure(deps: VideoBookPreloaderDeps | null): void {
    VideoBookPreloader.deps = deps;
  }

  /** 幂等：同一本书在预取完成前重复调用只会跑一次。 */
  static preload(bookUrl: string): void {
    if (VideoBookPreloader.runningKeys.has(bookUrl)) {
      return;
    }
    VideoBookPreloader.runningKeys.add(bookUrl);
    VideoBookPreloader.launch(bookUrl);
  }

  /** 等待所有已启动预取结束（测试/接线等待点；上游无对应物）。 */
  static async whenIdle(): Promise<void> {
    while (VideoBookPreloader.runningKeys.size > 0 || VideoBookPreloader.active > 0
      || VideoBookPreloader.permitWaiters.length > 0) {
      await new Promise<void>((resolve: () => void) => {
        VideoBookPreloader.idleWaiters.push(resolve);
      });
    }
  }

  private static async acquire(): Promise<void> {
    if (VideoBookPreloader.active < VideoBookPreloader.MAX_CONCURRENT) {
      VideoBookPreloader.active++;
      return;
    }
    await new Promise<void>((resolve: () => void) => {
      VideoBookPreloader.permitWaiters.push(resolve);
    });
  }

  private static release(): void {
    const next: (() => void) | undefined = VideoBookPreloader.permitWaiters.shift();
    if (next !== undefined) {
      next();
    } else {
      VideoBookPreloader.active--;
    }
  }

  private static notifyIdle(): void {
    if (VideoBookPreloader.runningKeys.size > 0 || VideoBookPreloader.active > 0
      || VideoBookPreloader.permitWaiters.length > 0) {
      return;
    }
    while (VideoBookPreloader.idleWaiters.length > 0) {
      const waiter: (() => void) | undefined = VideoBookPreloader.idleWaiters.shift();
      if (waiter !== undefined) {
        waiter();
      }
    }
  }

  private static async launch(bookUrl: string): Promise<void> {
    try {
      await VideoBookPreloader.acquire();
      try {
        const deps: VideoBookPreloaderDeps | null = VideoBookPreloader.deps;
        if (deps === null) {
          throw new Error('VideoBookPreloader: 依赖未注入（configure）');
        }
        const book: Book | null = await deps.getBook(bookUrl);
        if (book === null) {
          return;
        }
        if (!Book.isVideo(book)) {
          return;
        }
        // 已有目录说明不必再拉，避免覆盖用户正在用的目录
        const existing: BookChapter[] = await deps.getChapterList(bookUrl);
        if (existing.length > 0) {
          return;
        }
        const source: BookSource | null = await deps.getBookSource(book.origin);
        if (source === null) {
          return;
        }
        const oldBookUrl: string = book.bookUrl;
        if (book.tocUrl.length === 0) {
          await deps.loadBookInfo(source, book);
        }
        const chapters: BookChapter[] = await deps.loadChapters(source, book);
        if (chapters.length === 0) {
          return;
        }
        for (let index: number = 0; index < chapters.length; index++) {
          chapters[index].index = index;
        }
        // 目录与书籍信息一次事务落库，避免中途失败留下空目录
        await deps.replaceChaptersAndUpdateBook(book, chapters, oldBookUrl);
      } finally {
        VideoBookPreloader.release();
      }
    } catch (err) {
      // 预取是尽力而为，失败留给播放页自己重试
    } finally {
      VideoBookPreloader.runningKeys.delete(bookUrl);
      VideoBookPreloader.notifyIdle();
    }
  }
}
