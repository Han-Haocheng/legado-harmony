import { common } from '@kit.AbilityKit';
import { Book, ReadConfig } from '../../entities/Book';
import { BookChapter } from '../../entities/BookChapter';
import { BookSource } from '../../entities/BookSource';
import { ReadRecordSession } from '../../entities/ReadRecordSession';
import { BookDao } from '../../../data/dao/BookDao';
import { BookChapterDao } from '../../../data/dao/BookChapterDao';
import { BookSourceDao } from '../../../data/dao/BookSourceDao';
import { ReadRecordRepository } from '../ReadRecordRepository';
import { BackupSettingsGateway } from '../../../domain/gateway/BackupSettingsGateway';
import { BookCacheDownloadGateway } from '../../../domain/gateway/BookCacheDownloadGateway';
import { MangaReaderDataGateway } from '../../../domain/gateway/MangaReaderDataGateway';
import {
  MangaBookPresentation, MangaBookState, MangaChapterContent, MangaPageContent, MangaProgressState,
  OpenedMangaBook
} from '../../../domain/model/manga/MangaReaderSessionModels';
import { ReadingProgress } from '../../../domain/model/ReadingProgress';
import { GetReadingProgressUseCase } from '../../../domain/usecase/GetReadingProgressUseCase';
import { UploadReadingProgressUseCase } from '../../../domain/usecase/UploadReadingProgressUseCase';
import { CacheDownloadRequest, ChapterRange } from '../../../domain/usecase/BatchCacheDownloadUseCase';
import { BookHelp } from '../../../help/book/BookHelp';
import { isLocal } from '../../../help/book/BookExtensions';
import { NoStackTraceException } from '../../../service/localBook/import/Models';
import { LocalBookSource, LocalSourceKind } from '../../../model/localBook/LocalBookSource';
import { WebBook } from '../../../model/webBook/WebBook';
import { MangaChapterPageLoader } from '../../../ui/book/manga/MangaChapterPageLoader';
import { LocalMangaLoader } from './LocalMangaLoader';

/** 上游 constant/SourceType.kt：`const val book = 0`（RssSource 才有 1；漫画阅读只可能是书源） */
const SOURCE_TYPE_BOOK: number = 0;

/**
 * MangaReaderDataRepository —— 上游 data/repository/manga/MangaReaderDataRepository.kt（269 行）逐项复刻，
 * `implements MangaReaderDataGateway` 的 11 个成员全部落地（无半实现，缺依赖的分支显式抛错并标 TODO）。
 *
 * 成员顺序与上游一致：构造 → observeBookPresentation / openBook / loadChapter / prefetchChapter /
 * retainChapterResources / releaseAllChapterResources / persistProgress / applyProgress / resume / pause /
 * syncProgress → findNewerProgress / syncOrUpload / compareProgress / toProgressState / localBookExists。
 *
 * ## 形态差异（不是语义差异）
 *
 * | 项 | 上游 | 本端 | 理由 |
 * |---|---|---|---|
 * | 构造第 2 参 | `database: AppDatabase` | `bookDao` / `bookSourceDao` / `bookChapterDao` 三件 | 本端 data/AppDatabase.ets 只有静态 store 句柄、没有 `bookDao` 属性（同 AppStartupRepository 的既有做法） |
 * | 第 1 参 | `application: Application` | `context: common.UIAbilityContext` | 只用到 `cacheDir`（LocalMangaLoader 的 cacheRoot） |
 * | Flow 形态 | `flowGetBook(...).map{}.distinctUntilChanged()` | 一次性快照 Promise | gateway 接口已定 Flow→Promise（见 domain/gateway/MangaReaderDataGateway.ets 文件头）；distinctUntilChanged 对单次快照恒成立 |
 * | `Book.copy()` | Kotlin data class copy | `book.copy()`（实体已有，见 data/entities/Book.ets:421） | 同形 |
 * | `book.toProgressState()` | Book 扩展函数 | 私有方法 `toProgressState(book)` | ArkTS 无扩展函数；调用点与顺序不变 |
 * | `coerceIn` | Int 标准库 | 私有静态 `safeChapterIndex` / `atLeastZero`（纯函数，供对拍） | 单一实现，生产代码直接调用 |
 * | `db.bookDao.update(book)` | 单条 | `update([book])` | 实体 DAO 的 update 签名是数组（data/dao/BookDao.ets:185） |
 * | `bookChapterDao.insert(*chapters)` | vararg | `insert(bookUrl, chapters)` | 本端 DAO 签名带 bookUrl（data/dao/BookChapterDao.ets:12） |
 * | 章节数 | `bookChapterDao.getChapterCount(bookUrl)` 单值查询 | `getChapterList(bookUrl).length` | 本端 DAO **没有 getChapterCount**（见 TODO 6）；取值等价、代价是一次多读 |
 * | 单章预取选择器 | `ChapterSelection.Single(i)` | `ChapterRange{startIndex:i, endIndex:i}` | 本端 CacheDownloadRequest.selection 只有 Range 投影（domain/usecase/BatchCacheDownloadUseCase.ets:14-27）；单章 ≡ 退化区间 |
 * | 预取来源 | `CacheDownloadSource.ReadPreload` | 字面量 `'ReadPreload'` | 本端只有 CACHE_SOURCE_BATCH 常量，来源字段是 string |
 * | MangaChapterContent | 上下游同一个 domain 模型 | `MangaChapterPageLoader` 返回 ui 层同名类后再投影成 domain 模型 | ui/book/manga/MangaChapterPageLoader.ets 自带一份同名类型（既有 C 类重复），此处做字段投影，不复制加载逻辑 |
 *
 * ## 依赖缺口（TODO，逐条写清缺哪个方法；不造空实现）
 *
 * 1. TODO(LocalBook.getChapterList)：本地书但**不是**目录/压缩包漫画时，上游走 `LocalBook.getChapterList(book)`；
 *    model/localBook/LocalBook.ets 只移植了 importFile/importMangaDirectory/upBookInfo 等，没有 getChapterList。
 *    该分支显式抛 NoStackTraceException 并指名缺口。
 * 2. TODO(Book.simulatedTotalChapterNum / readSimulating)：上游 help/book/BookExtensions.kt:710/734 的这两个
 *    扩展函数未移植；readSimulating 本端按等价表达式内联（book.readConfig.readSimulating），
 *    但 simulatedTotalChapterNum 需要 Clock.todayIn + config.startDate 的 LocalDate 差，未移植 → 该分支显式抛错。
 * 3. TODO(SourceType.getSourceType)：上游 help/source/BaseSourceExtensions.kt:15 的扩展未移植；
 *    漫画阅读的 source 恒是 BookSource → SourceType.book=0，本端用 SOURCE_TYPE_BOOK 常量内联。
 * 4. TODO(BuildConfig.DEBUG + Backup.autoBack)：上游 pause() 末尾 `if (inBookshelf && !BuildConfig.DEBUG) Backup.autoBack(application)`。
 *    本端既无 BuildConfig.DEBUG 常量（只找到 DownloadCacheSettings 里借用的 UA 版本号），
 *    help/storage/Backup.ets 也只有 BackupExporter/exportZip、**没有 autoBack**。该分支保留判定与注释，不做任何落盘动作。
 * 5. TODO(ArchiveUtils 条目过滤 / zlib .zip 约束)：见 LocalMangaLoader.ets 文件头 TODO 1、2。
 * 6. TODO(BookChapterDao.getChapterCount)：本端 DAO 契约缺该单值查询（BookCacheManageRepository.ets:46-48 同样记为缺口），
 *    本文件用 getChapterList().length 等价替代。
 */
export class MangaReaderDataRepository implements MangaReaderDataGateway {
  private readonly context: common.UIAbilityContext;
  private readonly bookDao: BookDao;
  private readonly bookSourceDao: BookSourceDao;
  private readonly bookChapterDao: BookChapterDao;
  private readonly getReadingProgressUseCase: GetReadingProgressUseCase;
  private readonly uploadReadingProgressUseCase: UploadReadingProgressUseCase;
  private readonly backupSettingsGateway: BackupSettingsGateway;
  private readonly readRecordRepository: ReadRecordRepository;
  private readonly bookCacheDownloadGateway: BookCacheDownloadGateway;

  private readingStartedAt: number | null = null;
  private readonly chapterPageLoader: MangaChapterPageLoader = new MangaChapterPageLoader();
  private readonly localMangaLoader: LocalMangaLoader;

  constructor(
    context: common.UIAbilityContext,
    bookDao: BookDao,
    bookSourceDao: BookSourceDao,
    bookChapterDao: BookChapterDao,
    getReadingProgressUseCase: GetReadingProgressUseCase,
    uploadReadingProgressUseCase: UploadReadingProgressUseCase,
    backupSettingsGateway: BackupSettingsGateway,
    readRecordRepository: ReadRecordRepository,
    bookCacheDownloadGateway: BookCacheDownloadGateway,
  ) {
    this.context = context;
    this.bookDao = bookDao;
    this.bookSourceDao = bookSourceDao;
    this.bookChapterDao = bookChapterDao;
    this.getReadingProgressUseCase = getReadingProgressUseCase;
    this.uploadReadingProgressUseCase = uploadReadingProgressUseCase;
    this.backupSettingsGateway = backupSettingsGateway;
    this.readRecordRepository = readRecordRepository;
    this.bookCacheDownloadGateway = bookCacheDownloadGateway;
    // 上游 LocalMangaLoader(java.io.File(application.cacheDir, "local-manga"))
    this.localMangaLoader = new LocalMangaLoader(context.cacheDir + '/local-manga');
  }

  // ---------------- 纯函数（上游内联表达式抽出，生产代码直接调用） ----------------

  /** 上游 `book.durChapterIndex.coerceIn(0, (simulatedCount - 1).coerceAtLeast(0))` */
  static safeChapterIndex(durChapterIndex: number, simulatedCount: number): number {
    const upper: number = MangaReaderDataRepository.atLeastZero(simulatedCount - 1);
    if (durChapterIndex < 0) {
      return 0;
    }
    return durChapterIndex > upper ? upper : durChapterIndex;
  }

  /** 上游 `Int.coerceAtLeast(0)`（book.durChapterPos.coerceAtLeast(0)） */
  static atLeastZero(value: number): number {
    return value < 0 ? 0 : value;
  }

  // ---------------- gateway：11 个成员 ----------------

  /** 上游 override fun observeBookPresentation(bookUrl: String): Flow<MangaBookPresentation> */
  async observeBookPresentation(bookUrl: string): Promise<MangaBookPresentation> {
    const book: Book | null = await this.bookDao.flowGetBook(bookUrl);
    const config: ReadConfig | null = book === null ? null : book.readConfig;
    const scrollMode: number | null = config === null ? null : config.mangaScrollMode;
    const sidePaddingDp: number | null = config === null ? null : config.webtoonSidePaddingDp;
    // 上游 .map { }.distinctUntilChanged()：单次快照没有「连续重复」可去重
    return new MangaBookPresentation(scrollMode, sidePaddingDp);
  }

  /** 上游 override suspend fun openBook(bookUrl, inBookshelf, chapterChanged): OpenedMangaBook */
  async openBook(bookUrl: string | null, inBookshelf: boolean, chapterChanged: boolean): Promise<OpenedMangaBook> {
    let book: Book | null = null;
    if (bookUrl !== null && bookUrl.length > 0) {
      book = await this.bookDao.getBook(bookUrl);
    }
    if (book === null) {
      book = await this.bookDao.lastReadBook();
    }
    if (book === null) {
      throw new NoStackTraceException('没有找到该书籍');
    }
    if (isLocal(book) && !this.localBookExists(book)) {
      throw new NoStackTraceException('没有找到该书籍');
    }
    const source: BookSource | null = await this.bookSourceDao.getBookSource(book.origin);
    if (!isLocal(book) && book.tocUrl.length === 0) {
      if (source === null) {
        throw new NoStackTraceException('漫画详情加载失败');
      }
      const activeSource: BookSource = source;
      const oldBook: Book = book.copy();
      await WebBook.getBookInfoAwait(activeSource, book, false);
      if (oldBook.bookUrl === book.bookUrl) {
        await this.bookDao.update([book]);
      } else {
        await this.bookDao.replace(oldBook, book);
        BookHelp.updateCacheFolder(oldBook, book);
      }
    }
    let chapterCount: number = await this.chapterCountOf(book.bookUrl);
    if (chapterCount === 0 || book.isLocalModified()) {
      if (isLocal(book)) {
        let chapters: BookChapter[];
        if (this.localMangaLoader.supports(book)) {
          chapters = await this.localMangaLoader.chapters(book);
          book.totalChapterNum = chapters.length;
          book.latestChapterTitle = chapters.length > 0 ? chapters[chapters.length - 1].title : '';
        } else {
          // TODO(依赖缺口 1)：上游 LocalBook.getChapterList(book) —— 本端 model/localBook/LocalBook.ets 无该方法
          throw new NoStackTraceException(
            'MangaReaderDataRepository.openBook: 缺 LocalBook.getChapterList(book)（非目录/压缩包的本地书目录解析未移植）');
        }
        await this.bookChapterDao.delByBook(book.bookUrl);
        await this.bookChapterDao.insert(book.bookUrl, chapters);
        await this.bookDao.update([book]);
        chapterCount = chapters.length;
      } else {
        if (source === null) {
          throw new NoStackTraceException('加载目录失败');
        }
        const activeSource: BookSource = source;
        const oldBook: Book = book.copy();
        const chapters: BookChapter[] = await WebBook.getChapterListAwait(activeSource, book, true);
        if (oldBook.bookUrl === book.bookUrl) {
          await this.bookDao.update([book]);
        } else {
          await this.bookDao.replace(oldBook, book);
          BookHelp.updateCacheFolder(oldBook, book);
        }
        await this.bookChapterDao.delByBook(oldBook.bookUrl);
        await this.bookChapterDao.insert(book.bookUrl, chapters);
        chapterCount = chapters.length;
      }
    }
    if (chapterCount === 0) {
      chapterCount = await this.chapterCountOf(book.bookUrl);
    }
    const simulatedCount: number = this.simulatedChapterCount(book, chapterCount);
    const safeChapter: number = MangaReaderDataRepository.safeChapterIndex(book.durChapterIndex, simulatedCount);
    // 上游：if (!chapterChanged) findNewerProgress(book) else null
    let newerProgress: MangaProgressState | null = null;
    if (!chapterChanged) {
      newerProgress = await this.findNewerProgress(book);
    }
    const chapterList: BookChapter[] = await this.bookChapterDao.getChapterList(book.bookUrl);
    const chapterTitles: string[] = chapterList.map((chapter: BookChapter): string => chapter.title);
    const config: ReadConfig | null = book.readConfig;
    const bookState: MangaBookState = new MangaBookState(
      book.bookUrl,
      book.name,
      book.author,
      book.coverUrl,
      book.customCoverUrl,
      book.origin,
      source === null ? '' : source.bookSourceName,
      source === null ? null : SOURCE_TYPE_BOOK,
      inBookshelf,
      config === null ? null : config.mangaScrollMode,
      config === null ? null : config.webtoonSidePaddingDp,
      isLocal(book),
      chapterTitles,
    );
    return new OpenedMangaBook(
      bookState,
      safeChapter,
      MangaReaderDataRepository.atLeastZero(book.durChapterPos),
      simulatedCount,
      newerProgress,
    );
  }

  /** 上游 override suspend fun loadChapter(bookUrl, chapterIndex): MangaChapterContent */
  async loadChapter(bookUrl: string, chapterIndex: number): Promise<MangaChapterContent> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      throw new NoStackTraceException('没有找到该书籍');
    }
    const chapter: BookChapter | null = await this.bookChapterDao.getChapter(bookUrl, chapterIndex);
    if (chapter === null) {
      throw new NoStackTraceException('加载目录失败');
    }
    if (isLocal(book) && this.localMangaLoader.supports(book)) {
      return await this.localMangaLoader.load(book, chapter);
    }
    const loaded = await this.chapterPageLoader.load(book, chapter, true);
    // ui/book/manga/MangaChapterPageLoader.ets 自带同名 MangaChapterContent（既有 C 类重复）：投影成 domain 模型。
    // 逐条 new MangaPageContent(url, index, urls.size)（上游 43-45 行），并补上游 MangaPageContent 的 pageCount。
    const pages: MangaPageContent[] = [];
    for (let index: number = 0; index < loaded.pages.length; index++) {
      pages.push(new MangaPageContent(loaded.pages[index].url, index, loaded.pages.length));
    }
    return new MangaChapterContent(loaded.chapterIndex, loaded.chapterTitle, loaded.chapterUrl, pages,
      loaded.isVolume, loaded.chapterSubject);
  }

  /** 上游 override suspend fun prefetchChapter(bookUrl, chapterIndex) */
  async prefetchChapter(bookUrl: string, chapterIndex: number): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return;
    }
    if (isLocal(book)) {
      return;
    }
    const selection: ChapterRange = { startIndex: chapterIndex, endIndex: chapterIndex };
    const request: CacheDownloadRequest = {
      bookUrl: bookUrl,
      selection: selection,
      // 上游 CacheDownloadSource.ReadPreload（本端只有 CACHE_SOURCE_BATCH 常量，来源字段是 string）
      source: 'ReadPreload',
    };
    await this.bookCacheDownloadGateway.start(request);
  }

  /** 上游 override suspend fun retainChapterResources(bookUrl, chapterIndexes) */
  async retainChapterResources(bookUrl: string, chapterIndexes: Set<number>): Promise<void> {
    this.chapterPageLoader.retain(bookUrl, chapterIndexes);
  }

  /** 上游 override suspend fun releaseAllChapterResources() */
  async releaseAllChapterResources(): Promise<void> {
    // 上游 chapterPageLoader.close()：本端 MangaChapterPageLoader 的等价入口是 clear()（只丢章缓存，无外部句柄）
    this.chapterPageLoader.clear();
    this.localMangaLoader.close();
  }

  /** 上游 override suspend fun persistProgress(bookUrl, chapterIndex, pageIndex) */
  async persistProgress(bookUrl: string, chapterIndex: number, pageIndex: number): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return;
    }
    book.durChapterIndex = chapterIndex;
    book.durChapterPos = pageIndex;
    book.durChapterTime = Date.now();
    const chapter: BookChapter | null = await this.bookChapterDao.getChapter(bookUrl, chapterIndex);
    if (chapter !== null) {
      book.durChapterTitle = chapter.title;
    }
    await this.bookDao.update([book]);
  }

  /** 上游 override suspend fun applyProgress(bookUrl, progress) */
  async applyProgress(bookUrl: string, progress: MangaProgressState): Promise<void> {
    await this.persistProgress(bookUrl, progress.chapterIndex, progress.pageIndex);
  }

  /** 上游 override suspend fun resume(bookUrl) */
  async resume(bookUrl: string): Promise<void> {
    if (this.readingStartedAt === null) {
      this.readingStartedAt = Date.now();
    }
  }

  /** 上游 override suspend fun pause(bookUrl, inBookshelf) */
  async pause(bookUrl: string, inBookshelf: boolean): Promise<void> {
    const start: number | null = this.readingStartedAt;
    if (start === null) {
      return;
    }
    this.readingStartedAt = null;
    const end: number = Date.now();
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return;
    }
    if (end - start >= 10000) {
      const session: ReadRecordSession = new ReadRecordSession();
      session.bookName = book.name;
      session.bookAuthor = book.author;
      session.bookUrl = book.bookUrl;
      session.startTime = start;
      session.endTime = end;
      await this.readRecordRepository.saveReadSession(session);
    }
    if (this.backupSettingsGateway.currentSettings.syncBookProgressPlus) {
      await this.uploadReadingProgressUseCase.execute(this.toProgressState(book));
    }
    if (inBookshelf) {
      // TODO(BuildConfig.DEBUG/dependencies 4)：上游 !BuildConfig.DEBUG 时 Backup.autoBack(application)。
      // 本端缺 BuildConfig.DEBUG 常量与 Backup.autoBack —— 自动备份不执行，不留假动作。
    }
  }

  /** 上游 override suspend fun syncProgress(bookUrl): MangaProgressState? */
  async syncProgress(bookUrl: string): Promise<MangaProgressState | null> {
    if (!this.backupSettingsGateway.currentSettings.syncBookProgressPlus) {
      return null;
    }
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return null;
    }
    return await this.syncOrUpload(book);
  }

  // ---------------- 上游私有成员 ----------------

  /** 上游 private suspend fun findNewerProgress(book: Book): MangaProgressState? */
  private async findNewerProgress(book: Book): Promise<MangaProgressState | null> {
    if (!this.backupSettingsGateway.currentSettings.syncBookProgress) {
      return null;
    }
    return await this.syncOrUpload(book);
  }

  /** 上游 private suspend fun syncOrUpload(book: Book): MangaProgressState? */
  private async syncOrUpload(book: Book): Promise<MangaProgressState | null> {
    const remote: ReadingProgress | null = await this.getReadingProgressUseCase.execute(book.name, book.author);
    const newer: MangaProgressState | null = this.compareProgress(book, remote);
    if (newer === null) {
      await this.uploadReadingProgressUseCase.execute(this.toProgressState(book));
    }
    return newer;
  }

  /** 上游 private fun compareProgress(book: Book, progress: ReadingProgress?): MangaProgressState? */
  private compareProgress(book: Book, progress: ReadingProgress | null): MangaProgressState | null {
    if (progress === null) {
      return null;
    }
    const remoteIsNewer: boolean = progress.durChapterIndex > book.durChapterIndex ||
      (progress.durChapterIndex === book.durChapterIndex &&
        progress.durChapterPos > book.durChapterPos);
    if (!remoteIsNewer) {
      return null;
    }
    return new MangaProgressState(
      progress.name,
      progress.author,
      progress.durChapterIndex,
      progress.durChapterPos,
      progress.durChapterTitle,
      progress.durChapterTime,
    );
  }

  /** 上游 private fun Book.toProgressState(): ReadingProgress */
  private toProgressState(book: Book): ReadingProgress {
    return new ReadingProgress(book.name, book.author, book.durChapterIndex, book.durChapterPos,
      book.durChapterTime, book.durChapterTitle);
  }

  /**
   * 上游 private fun localBookExists(book: Book): Boolean = runCatching { LocalBook.getBookInputStream(book) }.isSuccess
   *
   * C 类替身：本端 model/localBook/LocalBook.ets 没有 getBookInputStream，复用既有同判据探针
   * LocalBookSource.kindOf（statSync 大小 > 0）。可证范围：文件存在且非空；
   * 失效范围：size=0 的空文件（上游开流会成功）、存在但不可读（上游开流抛错）。
   */
  private localBookExists(book: Book): boolean {
    return LocalBookSource.kindOf(book) === LocalSourceKind.PRESENT;
  }

  /** 上游 private suspend fun bookChapterDao.getChapterCount(bookUrl) 的等价取数（TODO 6） */
  private async chapterCountOf(bookUrl: string): Promise<number> {
    const chapters: BookChapter[] = await this.bookChapterDao.getChapterList(bookUrl);
    return chapters.length;
  }

  /** 上游 `if (book.readSimulating()) book.simulatedTotalChapterNum() else chapterCount`（TODO 2） */
  private simulatedChapterCount(book: Book, chapterCount: number): number {
    const config: ReadConfig | null = book.readConfig;
    const readSimulating: boolean = config !== null && config.readSimulating;
    if (!readSimulating) {
      return chapterCount;
    }
    throw new NoStackTraceException(
      'MangaReaderDataRepository: 缺 Book.simulatedTotalChapterNum()（help/book/BookExtensions 未移植 readSimulating/simulatedTotalChapterNum），阅读时长模拟不可用');
  }
}
