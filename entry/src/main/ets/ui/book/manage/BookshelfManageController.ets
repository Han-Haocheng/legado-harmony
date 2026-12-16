import { Book } from '../../../data/entities/Book';
import { BookGroup } from '../../../data/entities/BookGroup';
import { BookSource } from '../../../data/entities/BookSource';
import { ReplaceRule } from '../../../data/entities/ReplaceRule';
import { SearchBook } from '../../../data/entities/SearchBook';
import { BookChapter } from '../../../data/entities/BookChapter';
import { removeType } from '../../../domain/usecase/ResolveBookshelfConflictUseCase';
import { BookType } from '../../../constant/BookType';
import { CacheBook, CacheQueueEntry } from '../../../model/CacheBook';
import { AppModule } from '../../../di/AppModule';
import { SettingsGateways } from '../../../help/config/settings/SettingsGateways';
import { BookExportSettings } from '../../../help/config/settings/BookExportSettings';
import { BookshelfSettings } from '../../../help/config/settings/BookshelfSettings';
import { Logger } from '../../../utils/AppLog';
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { ChangeSourceSettings } from '../../../help/config/settings/ChangeSourceSettings';
import {
  BatchChangeBookSourceResult,
  BatchChangeSourceCandidate,
  BatchChangeSourcePreviewItem,
  BatchChangeSourcePreviewStatus,
} from '../../../domain/usecase/ChangeBookSourceUseCase';
import { ChangeSourceWorkflow } from '../info/ChangeSourcePorts';
import { ChangeSourceMigrationOptions } from '../../../domain/model/ChangeSourceMigrationOptions';
import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { BookExportService, BookExportPlan } from '../../../service/bookexport/BookExportService';
import {
  BookshelfManageEffect,
  BookshelfManageIntent,
  BookshelfManageIntentKind,
  BookshelfManageUiState,
  BookshelfSortMode,
  GroupOption,
  selectionOfInvertVisible,
  selectionOfSelectVisible,
  sortBooks,
} from './BookshelfManageModels';

/**
 * 书架管理的读写控制器，承载上游 ui/book/manage/BookshelfManageScreenViewModel.kt（1,128 行）
 * 里"本端数据层能支撑"的那部分行为。
 *
 * 上游能力与本端现状（逐项，都是真实状态，不是伪造）：
 *   ✅ dispatch（Intent 唯一入口）、初始化 / 分组订阅 / 书籍订阅（一次性读改写，见 README）
 *   ✅ 组名刷新、选中集合三入口（统一收口 applySelection）、移入分组、删除书籍
 *   ✅ 换源候选预览的纯控制四动作（skip / select / update / remove）+ 预览跳详情（含未入架落搜索表）
 *   ✅ 变更回传（emitBookChanged / emitBooksChanged → 宿主 onBooksChanged → requestShelfRefresh）
 *   ✅ 导出设置（BookExportSettings 走 help/config 的 ConfigGateway，上游同一个 Gateway）
 *   ✅ 批量换源（domain/usecase/ChangeBookSourceUseCase.batchChangeTo，上游 :818 → :1033 逐本）
 *   ✅ 导出执行（service/bookexport/BookExportService，issue #155；picker 选位 + 组装 + 落盘）
 *   ❌ 缓存/下载（CacheBook 服务未移植）、删除源文件（LocalConfig / SAF 未移植）、
 *      预览的迁移/加书架执行面（波 2 数据面）
 * 不可用能力（导出执行已由 service/bookexport 承接，issue #155）在接线落地时直接给出真实实现；
 * 剩余未接能力不在控制面保留占位方法。
 *
 * 一次性读改写（issue #140 波 1 #11/#12 登记项）：上游 initialize → observeGroups/observeBooks 用
 * Flow 订阅，数据变化自动重发；本端没有 Flow 通道，改为「一次性读 + 动作后显式 emitBooksChanged」，
 * 行为等价（数据变化后列表/书架都会刷新），触发机制不同，属 C 类登记（可证范围 = 管理页与书架页的
 * 列表刷新；失效范围 = 无 AppStorage 'shelfRefreshTick' 监听的宿主不会收到通知）。
 */
export class BookshelfManageController {
  state: BookshelfManageUiState = new BookshelfManageUiState();
  private allBooks: Book[] = [];
  /** 上游 _effects：一次性副作用队列，宿主 takeEffects() 取走执行 */
  private effects: BookshelfManageEffect[] = [];
  /** 上游 cacheCounts（ConcurrentHashMap）：bookUrl → 已缓存章数（数据面 #5/#18，见 calculateCacheCount） */
  private cacheCounts: Map<string, number> = new Map<string, number>();
  /** 上游 pendingDownloadBookUrls：已排入下载队列、尚未开始的书（#8） */
  private pendingDownloadBookUrls: Set<string> = new Set<string>();
  /** 上游 downloadFailureMessages（#7） */
  private downloadFailureMessages: Map<string, string> = new Map<string, string>();
  /** 上游 pendingDownloadStatusBookUrls + pendingCacheCountRefreshBookUrls（#20/#19 的 flush 入参） */
  private pendingDownloadStatusBookUrls: Set<string> = new Set<string>();
  private pendingCacheCountRefreshBookUrls: Set<string> = new Set<string>();
  private pendingDownloadRunningRefresh: boolean = false;
  /** 上游 DOWNLOAD_STATUS_REFRESH_INTERVAL_MILLIS（:62）与 observeDownloadAndExportChanges 的 1s 循环 */
  private flushTimerId: number = -1;
  private observersStarted: boolean = false;

  takeEffects(): BookshelfManageEffect[] {
    const drained: BookshelfManageEffect[] = this.effects;
    this.effects = [];
    return drained;
  }

  private emit(effect: BookshelfManageEffect): void {
    this.effects.push(effect);
  }

  /**
   * 上游 dispatch（BookshelfManageScreenViewModel.kt:231）：Intent 唯一入口，按上游 when 顺序分发。
   * 只建波 1 已承接的 kind；数据面动作（下载/缓存/迁移执行/导出开关）等波 2/3 落地后按上游顺序补分支。
   */
  async dispatch(intent: BookshelfManageIntent): Promise<void> {
    if (intent.kind === BookshelfManageIntentKind.INITIALIZE) {
      await this.initialize(intent.groupId);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.CHANGE_GROUP) {
      await this.changeGroup(intent.groupId);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.TOGGLE_BOOK_SELECTION) {
      this.toggleBookSelection(intent.bookUrl);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SELECT_VISIBLE_BOOKS) {
      this.selectVisibleBooks();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.INVERT_VISIBLE_BOOKS) {
      this.invertVisibleBooks();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.CLEAR_BOOK_SELECTION) {
      this.clearBookSelection();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.MOVE_BOOKS_TO_GROUP) {
      await this.moveSelectedToGroup(intent.groupId);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.DELETE_BOOKS) {
      await this.deleteSelectedBooks();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SKIP_PREVIEW_ITEM) {
      this.skipPreviewItem(intent.bookUrl);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SELECT_PREVIEW_CANDIDATE) {
      this.selectPreviewCandidate(intent.bookUrl, intent.candidateIndex);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.UPDATE_PREVIEW_ITEM) {
      this.updatePreviewItem(intent.bookUrl, intent.source as BookSource, intent.book as Book,
        intent.chapterCount);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.REMOVE_PREVIEW_ITEM) {
      this.removePreviewItem(intent.bookUrl);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.OPEN_BOOK_INFO_PREVIEW) {
      await this.openBookInfoPreview(intent.book as Book, intent.chapterCount === 1);
      return;
    }
    // ---- 波 2（issue #140）：数据面动作分派（上游 when 顺序 :737-:1108） ----
    if (intent.kind === BookshelfManageIntentKind.CLEAR_CACHES_FOR_BOOKS) {
      const cleared: number = await this.clearCachesForBooks(intent.bookUrls);
      this.emit(BookshelfManageEffect.showMessage('缓存已清理 ' + cleared.toString() + ' 本'));
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.MOVE_BOOK_ORDER) {
      await this.moveBookOrder(intent.fromIndex, intent.toIndex);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.CHANGE_BOOK_SOURCE) {
      await this.changeBookSource(intent.bookUrl, intent.source as BookSource,
        intent.book as Book, intent.chapters);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.MIGRATE_PREVIEW_ITEM) {
      await this.migratePreviewItem(intent.bookUrl);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.ADD_PREVIEW_ITEM_TO_SHELF) {
      await this.addPreviewItemToShelf(intent.bookUrl);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.MIGRATE_ALL_PREVIEW_ITEMS) {
      await this.migrateAllPreviewItems();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.ADD_ALL_PREVIEW_ITEMS_TO_SHELF) {
      await this.addAllPreviewItemsToShelf();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.CLEAR_BOOK_CACHE) {
      const ok: boolean = await this.clearCacheForBook(intent.book as Book);
      this.emit(BookshelfManageEffect.showMessage(ok ? '缓存已清理' : '清理缓存失败'));
      return;
    }
    // ---- 波 3（issue #140）：下载执行/进度分派（上游 when 顺序 :663-:791） ----
    if (intent.kind === BookshelfManageIntentKind.START_DOWNLOAD_FOR_VISIBLE_BOOKS) {
      const count: number = await this.startDownloadForVisibleBooks(intent.downloadAllChapters);
      if (count === 0) {
        this.emit(BookshelfManageEffect.showMessage('没有可缓存的书籍'));
      }
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.TOGGLE_BOOK_DOWNLOAD) {
      await this.toggleBookDownload(intent.book as Book);
      return;
    }

    if (intent.kind === BookshelfManageIntentKind.DOWNLOAD_BOOKS) {
      await this.downloadBooks(intent.bookUrls, intent.downloadAllChapters);
      return;
    }
    // ---- 本批（Goal #162）：dispatch 覆盖完整化（上游 when 顺序 :243-:358；数据面均已就位） ----
    if (intent.kind === BookshelfManageIntentKind.STOP_DOWNLOAD) {
      // 上游 :243 CacheBook.stop(context)：清队列，正在跑的章节完成当前章后停止
      CacheBook.stop();
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.DELETE_BOOK_DOWNLOAD) {
      // 上游 :245 CacheBook.remove(context, bookUrl)
      CacheBook.remove(intent.bookUrl);
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.DISMISS_CHANGE_SOURCE_STATUS) {
      // 上游 :292 清换源状态三件套（不动 isChangingSource）
      this.state.changeSourceProgress = '';
      this.state.changeSourceMessage = '';
      this.state.changeSourceError = '';
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.DISMISS_BATCH_CHANGE_PREVIEW) {
      // 上游 :299 batchChangePreviewItems = emptyList()
      this.state.batchChangePreviewItems = [];
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_EXPORT_USE_REPLACE) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.exportUseReplace = intent.enabled;
        return next;
      });
      // 上游 :308-:310 SetExportUseReplace 附带 ShowMessage
      this.emit(BookshelfManageEffect.showMessage(intent.enabled ? '替换净化功能已开启' : '替换净化功能已关闭'));
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_ENABLE_CUSTOM_EXPORT) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.enableCustomExport = intent.enabled;
        return next;
      });
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_EXPORT_NO_CHAPTER_NAME) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.exportNoChapterName = intent.enabled;
        return next;
      });
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_EXPORT_TO_WEB_DAV) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.exportToWebDav = intent.enabled;
        return next;
      });
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_EXPORT_PICTURE_FILE) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.exportPictureFile = intent.enabled;
        return next;
      });
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_PARALLEL_EXPORT_BOOK) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.parallelExportBook = intent.enabled;
        return next;
      });
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_EXPORT_TYPE) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.exportType = intent.exportType;
        return next;
      });
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_MANGA_EXPORT_FORMAT) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.mangaExportFormat = intent.exportFormat;
        return next;
      });
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_EXPORT_CHARSET) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.exportCharset = intent.exportCharset;
        return next;
      });
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_BOOK_EXPORT_FILE_NAME) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.bookExportFileName = intent.exportFileName;
        return next;
      });
      return;
    }
    if (intent.kind === BookshelfManageIntentKind.SET_EPISODE_EXPORT_FILE_NAME) {
      this.saveExportSettings((current: BookExportSettings): BookExportSettings => {
        const next: BookExportSettings = current.clone();
        next.episodeExportFileName = intent.episodeExportFileName;
        return next;
      });
      return;
    }
  }

  /**
   * 上游 initialize（:414）：设分组 → 观察分组/书籍 → 刷新组名 → 重解选中
   * （从书籍详情返回时 Initialize 会重跑，顺带清掉在别处被删掉的选中项）。
   */
  async initialize(groupId: number): Promise<void> {
    this.state.groupId = groupId;
    await this.observeGroups();
    await this.observeBooks(groupId);
    await this.refreshGroupName(groupId);
    this.resolveSelectedBooks();
  }

  /** 上游 observeGroups（:431）改写：Flow 订阅 → 一次性读（只更新 groupList，不动 books） */
  private async observeGroups(): Promise<void> {
    this.state.groupList = await AppModule.bookGroupRepository.flowAll();
  }

  /** 上游 observeBooks（:440）改写：Flow + 排序映射 → 一次性读 + applyFilter（分组过滤与排序口径同前） */
  private async observeBooks(groupId: number): Promise<void> {
    this.state.groupId = groupId;
    this.allBooks = await AppModule.books.getAll();
    this.applyFilter();
  }

  /** 上游 refreshGroupName（:577）：ByID 查组名；查不到（-1/0 等内置分组）回落「无分组」文案 */
  private async refreshGroupName(groupId: number): Promise<void> {
    const group: BookGroup | null = await AppModule.bookGroupRepository.getByID(groupId);
    if (group !== null) {
      this.state.groupName = group.groupName;
    } else if (groupId === -1) {
      // -1 = 全部（本端既有虚拟项文案，setGroup 同口径）；上游无该 id 时回落 no_group 文案
      this.state.groupName = '全部';
    } else {
      this.state.groupName = '无分组';
    }
  }

  /** 重载（本端一次性读的公共入口）：排序设置 + 书籍 + 分组 → applyFilter → 章数装载（上游 observeBooks 的 loadCacheCounts 调用点） */
  async load(): Promise<void> {
    try {
      const bookshelf: BookshelfSettings = SettingsGateways.bookshelf.currentSettings;
      this.state.bookSort = bookshelf.bookshelfSort;
      this.state.bookSortOrder = bookshelf.bookshelfSortOrder;
      this.allBooks = await AppModule.books.getAll();
      this.state.groupList = await AppModule.bookGroupRepository.flowAll();
      this.applyFilter();
      // 上游 observeBooks collect 尾部 loadCacheCounts(books)（:477）；一次性读改写挂在重载尾部。
      await this.loadCacheCounts();
      // 上游 initialize → observeDownloadAndExportChanges（:419）；本端在首次重载后挂接。
      this.startObservers();
    } catch (err) {
      Logger.error('BookshelfManageController.load failed: ' + (err as Error).message);
    }
  }

  /** 分组筛选：-1 = 全部；0 = 未分组；其余为自定义分组（页面直接切换用，不经 dispatch） */
  setGroup(groupId: number): void {
    this.state.groupId = groupId;
    for (const group of this.state.groupList) {
      if (group.groupId === groupId) {
        this.state.groupName = group.groupName;
        break;
      }
    }
    if (groupId === -1) {
      this.state.groupName = '全部';
    }
    this.applyFilter();
  }

  groupOptions(): GroupOption[] {
    const options: GroupOption[] = [];
    options.push(new GroupOption(-1, '全部'));
    options.push(new GroupOption(0, '未分组'));
    for (const group of this.state.groupList) {
      options.push(new GroupOption(group.groupId, group.groupName));
    }
    return options;
  }

  sortLabel(): string {
    return BookshelfSortMode.label(this.state.bookSort)
      + (this.state.bookSortOrder === 1 ? ' ↑' : ' ↓');
  }

  /** 上游 ChangeGroup：切分组 → 重读该组 → 刷新组名（调用顺序与上游一致，见 :425-:429） */
  async changeGroup(groupId: number): Promise<void> {
    this.setGroup(groupId);
    await this.observeBooks(groupId);
    await this.refreshGroupName(groupId);
  }

  /** 上游 applySelection（:368）：三处选中入口统一收口到它 */
  private applySelection(selection: string[]): void {
    this.state.selectedBookUrls = selection;
    this.resolveSelectedBooks();
  }

  toggleBookSelection(bookUrl: string): void {
    const next: string[] = this.state.selectedBookUrls.slice();
    const index: number = next.indexOf(bookUrl);
    if (index >= 0) {
      next.splice(index, 1);
    } else {
      next.push(bookUrl);
    }
    this.applySelection(next);
  }

  selectVisibleBooks(): void {
    this.applySelection(selectionOfSelectVisible(
      this.state.selectedBookUrls, this.visibleBookUrls()));
  }

  invertVisibleBooks(): void {
    this.applySelection(selectionOfInvertVisible(
      this.state.selectedBookUrls, this.visibleBookUrls()));
  }

  clearBookSelection(): void {
    this.applySelection([]);
  }

  /** 上游 moveBooksToGroup：批量落 group，然后重载（选中集合仍在，但实体按最新库重查） */
  async moveSelectedToGroup(groupId: number): Promise<boolean> {
    const urls: string[] = this.state.selectedBookUrls.slice();
    if (urls.length === 0) {
      return false;
    }
    try {
      for (const url of urls) {
        await AppModule.bookGroups.moveBook(url, groupId);
      }
      await this.load();
      this.resolveSelectedBooks();
      // 上游靠 books Flow 自动重发列表；一次性读改写下改为显式回传（见文件头登记）
      this.emitBooksChanged(urls);
      return true;
    } catch (err) {
      Logger.error('moveSelectedToGroup failed: ' + (err as Error).message);
      return false;
    }
  }

  /** 上游 DeleteBooks：删书籍行 + 章节缓存；删除源文件能力未移植 */
  async deleteSelectedBooks(): Promise<number> {
    const urls: string[] = this.state.selectedBookUrls.slice();
    let deleted: number = 0;
    try {
      for (const url of urls) {
        await AppModule.books.delete(url);
        await AppModule.chapters.delByBook(url);
        deleted++;
      }
      this.clearBookSelection();
      await this.load();
      // 上游靠 books Flow 自动重发列表；一次性读改写下改为显式回传（见文件头登记）
      this.emitBooksChanged(urls);
    } catch (err) {
      Logger.error('deleteSelectedBooks failed: ' + (err as Error).message);
    }
    return deleted;
  }

  /** 上游 books 列表投影：分组过滤 + 排序 */
  private applyFilter(): void {
    let filtered: Book[] = this.allBooks;
    if (this.state.groupId === 0) {
      filtered = this.allBooks.filter((book: Book) => book.groupId === 0);
    } else if (this.state.groupId !== -1) {
      filtered = this.allBooks.filter((book: Book) => book.groupId === this.state.groupId);
    }
    this.state.books = sortBooks(filtered, this.state.bookSort, this.state.bookSortOrder);
  }

  visibleBookUrls(): string[] {
    const urls: string[] = [];
    for (const book of this.state.books) {
      urls.push(book.bookUrl);
    }
    return urls;
  }

  /** 上游 resolveSelectedBooks：回查实体（书可能在本页之外被删，url 不能继续留在选中集合） */
  private resolveSelectedBooks(): void {
    const resolved: Book[] = [];
    const stillExists: string[] = [];
    for (const url of this.state.selectedBookUrls) {
      const book: Book | undefined = this.allBooks.find((item: Book) => item.bookUrl === url);
      if (book !== undefined) {
        resolved.push(book);
        stillExists.push(url);
      }
    }
    this.state.selectedBookUrls = stillExists;
    this.state.selectedBooks = resolved;
  }

  // ---------------- 导出设置（上游 BookExportSettingsGateway） ----------------

  exportSettings(): BookExportSettings {
    return SettingsGateways.bookExport.currentSettings;
  }

  saveExportSettings(transform: (current: BookExportSettings) => BookExportSettings): void {
    SettingsGateways.bookExport.update(transform);
  }

  // ---------------- 批量换源 ----------------

  /**
   * 上游 batchChangeBookSource 读的是「换源设置里的迁移开关」（ChangeSourceSettings），
   * 不是页面临时状态 —— 与详情页换源共用同一份设置，两个入口语义才一致。
   */
  currentChangeSourceOptions(): ChangeSourceMigrationOptions {
    const settings: ChangeSourceSettings = ChangeSourceSettings.read(AppConfigStore.preferences);
    const options: ChangeSourceMigrationOptions = new ChangeSourceMigrationOptions();
    options.migrateChapters = settings.migrateChapters;
    options.migrateReadingProgress = settings.migrateReadingProgress;
    options.migrateGroup = settings.migrateGroup;
    options.migrateCover = settings.migrateCover;
    options.migrateCategory = settings.migrateCategory;
    options.migrateRemark = settings.migrateRemark;
    options.migrateAuthor = settings.migrateAuthor;
    options.migrateReadConfig = settings.migrateReadConfig;
    options.deleteDownloadedChapters = settings.deleteDownloadedChapters;
    return options;
  }

  /** 批量换源的目标源下拉：启用中的书源（上游同一个 bookSourceDao.enabled 过滤） */
  async loadEnabledSources(): Promise<BookSource[]> {
    try {
      return await AppModule.bookSources.getAllEnabled();
    } catch (err) {
      Logger.error('BookshelfManageController.loadEnabledSources failed: ' + (err as Error).message);
      return [];
    }
  }

  /**
   * 上游 BookshelfManageScreenViewModel.batchChangeBookSource → 逐本 changeTo。
   * 逐本语义由 domain 用例承担：本地书 / 同源跳过，搜索或目录失败计入 failed，不中断队列。
   *
   * 返回计数供页面提示；进度写进 state.changeSourceProgress（页面直接显示）。
   */
  async batchChangeSource(source: BookSource): Promise<BatchChangeBookSourceResult> {
    const books: Book[] = this.state.selectedBooks.slice();
    this.state.isChangingSource = true;
    this.state.changeSourceProgress = '0 / ' + books.length.toString();
    this.state.changeSourceMessage =
      '开始换源：' + books.length.toString() + ' 本 → ' + source.bookSourceName;
    this.state.changeSourceError = '';
    let result: BatchChangeBookSourceResult = new BatchChangeBookSourceResult(0, 0, 0);
    try {
      result = await ChangeSourceWorkflow.batchChangeTo(books, source, this.currentChangeSourceOptions(),
        (current: number, total: number, bookName: string): void => {
          this.state.changeSourceProgress = current.toString() + ' / ' + total.toString() + '  ' + bookName;
        });
      let message: string = '换源完成：成功 ' + result.changedCount.toString()
        + ' 本，失败 ' + result.failedCount.toString()
        + ' 本，跳过 ' + result.skippedCount.toString() + ' 本';
      // 降级项不是「成功」的一部分：逐项显示，避免用户以为阅读器已跟着换源刷新。
      if (result.warnings.length > 0) {
        message += '（降级 ' + result.warnings.length.toString() + ' 项：' + result.warnings[0] + '）';
      }
      this.state.changeSourceMessage = message;
      this.state.selectedBookUrls = [];
      this.state.selectedBooks = [];
      await this.load();
    } catch (err) {
      this.state.changeSourceError = '批量换源失败：' + (err as Error).message;
      Logger.error('BookshelfManageController.batchChangeSource failed: ' + (err as Error).message);
    } finally {
      this.state.isChangingSource = false;
      this.state.changeSourceProgress = '';
    }
    return result;
  }

  // ---------------- 换源候选预览：纯控制四动作 + 移除 + 跳详情（上游 :889-:1017） ----------------
  // 上游把「批量换源」拆成两段：先 prepare 出候选预览列表（数据面，波 2/3 接），再对预览逐项
  // skip / select / update / remove / open。本波先补齐控制流与状态断言；items 的装填入口在波 2/3。

  /** 上游 skipPreviewItem（:917）：该预览项置 Skipped（不可变更新，其余项原样） */
  private skipPreviewItem(oldBookUrl: string): void {
    this.state.batchChangePreviewItems = this.state.batchChangePreviewItems.map(
      (item: BatchChangeSourcePreviewItem) => {
        if (item.oldBook.bookUrl === oldBookUrl) {
          return new BatchChangeSourcePreviewItem(item.oldBook, item.candidates, item.selectedCandidateIndex,
            BatchChangeSourcePreviewStatus.SKIPPED);
        }
        return item;
      });
  }

  /** 上游 selectPreviewCandidate（:931）：候选下标夹到 [0, size-1]，状态置 Matched */
  private selectPreviewCandidate(oldBookUrl: string, candidateIndex: number): void {
    this.state.batchChangePreviewItems = this.state.batchChangePreviewItems.map(
      (item: BatchChangeSourcePreviewItem) => {
        if (item.oldBook.bookUrl === oldBookUrl) {
          const clamped: number = Math.min(Math.max(candidateIndex, 0), Math.max(item.candidates.length - 1, 0));
          return new BatchChangeSourcePreviewItem(item.oldBook, item.candidates, clamped,
            BatchChangeSourcePreviewStatus.MATCHED);
        }
        return item;
      });
  }

  /** 上游 updatePreviewItem（:951）：新候选插到队首、选中下标归 0、状态置 Matched（章数写回候选书） */
  private updatePreviewItem(oldBookUrl: string, source: BookSource, book: Book, chapterCount: number): void {
    this.state.batchChangePreviewItems = this.state.batchChangePreviewItems.map(
      (item: BatchChangeSourcePreviewItem) => {
        if (item.oldBook.bookUrl === oldBookUrl) {
          book.totalChapterNum = chapterCount;
          const candidates: BatchChangeSourceCandidate[] =
            [new BatchChangeSourceCandidate(source, book, chapterCount)];
          for (const existing of item.candidates) {
            candidates.push(existing);
          }
          return new BatchChangeSourcePreviewItem(item.oldBook, candidates, 0,
            BatchChangeSourcePreviewStatus.MATCHED);
        }
        return item;
      });
  }

  /** 上游 removePreviewItem（:1017）：预览队列去掉该项 + cacheVersion 自增 */
  private removePreviewItem(oldBookUrl: string): void {
    const remaining: BatchChangeSourcePreviewItem[] = [];
    for (const item of this.state.batchChangePreviewItems) {
      if (item.oldBook.bookUrl !== oldBookUrl) {
        remaining.push(item);
      }
    }
    this.state.batchChangePreviewItems = remaining;
    this.state.cacheVersion = this.state.cacheVersion + 1;
  }

  /**
   * 上游 openBookInfoPreview（:1006）：未入架的候选书先把实体落搜索表
   * （详情页 initData 按 bookUrl 查不到书会按「临时书」兜底，落表后才能查到），再发 OpenBookInfo。
   */
  private async openBookInfoPreview(book: Book, inBookshelf: boolean): Promise<void> {
    if (!inBookshelf) {
      const searchBook: SearchBook = BookshelfManageController.toSearchBook(book);
      await AppModule.searchRepository.saveSearchBooks([searchBook]);
    }
    this.emit(BookshelfManageEffect.openBookInfo(book.bookUrl, book.name, book.author));
  }

  /**
   * 上游 Book.toSearchBook()（app/src/main/java/io/legado/app/data/entities/Book.kt:385）的字段映射。
   * model/webBook/BookList.ets:255 已有一份同映射（私有静态，实体方法归属别的写域，同因先例）；
   * 本文件不能 import 它，只能按上游逐字再映一份 —— 族登记见 docs/facts/reuse-index.json
   * 的 bookToSearchBook，实体方法落地后两份一起删。
   */
  private static toSearchBook(book: Book): SearchBook {
    const searchBook: SearchBook = new SearchBook();
    searchBook.bookUrl = book.bookUrl;
    searchBook.origin = book.origin;
    searchBook.originName = book.originName;
    searchBook.originOrder = book.originOrder;
    searchBook.name = book.name;
    searchBook.author = book.author;
    searchBook.kind = book.kind;
    searchBook.coverUrl = book.coverUrl;
    searchBook.intro = book.intro;
    searchBook.wordCount = book.wordCount;
    searchBook.latestChapterTitle = book.latestChapterTitle;
    searchBook.tocUrl = book.tocUrl;
    searchBook.type = book.type;
    searchBook.variable = book.variable;
    searchBook.infoHtml = book.infoHtml;
    searchBook.tocHtml = book.tocHtml;
    return searchBook;
  }

  // ---------------- 变更回传（上游 :1118-:1126 + 一次性读改写） ----------------

  /**
   * 上游 emitBookChanged（:1118）：cacheVersion 自增 + NotifyBookChanged 副作用。
   * 本端 NotifyBookChanged 由页面收口成 syncState + requestShelfRefresh（见 Screen.onBooksChanged）。
   */
  private emitBookChanged(bookUrl: string): void {
    this.state.cacheVersion = this.state.cacheVersion + 1;
    this.emit(BookshelfManageEffect.notifyBookChanged(bookUrl));
  }

  /**
   * 上游 emitBooksChanged（:1123）：空集早退 + cacheVersion 自增（上游无副作用，靠 Flow 重发列表）。
   * 一次性读改写下补一条 NOTIFY_BOOKS_CHANGED：书架页（MainNavigator.requestShelfRefresh）
   * 与管理页（syncState）都重读库 —— 这是 #11/#12 登记的行为等价替代，不是上游原语义。
   */
  private emitBooksChanged(bookUrls: string[]): void {
    if (bookUrls.length === 0) {
      return;
    }
    this.state.cacheVersion = this.state.cacheVersion + 1;
    this.emit(BookshelfManageEffect.notifyBooksChanged(bookUrls));
  }

  // ---------------- 波 3 下载/导出/进度（issue #140 #6/#7/#8/#13/#16/#20/#21/#24/#25/#30） ----------------

  /** 上游 isBookDownloading（:400）：准入表在册 或 该书有等待/在跑章节 */
  isBookDownloading(bookUrl: string): boolean {
    if ((CacheBook.getPendingAdmission().get(bookUrl) ?? 0) > 0) {
      return true;
    }
    const state = CacheBook.getState(bookUrl);
    return state !== null && (state.waitingCount > 0 || state.runningIndices.length > 0);
  }

  /** 上游 getDownloadFailureMessage（:406）：Map 直读（或 null） */
  getDownloadFailureMessage(bookUrl: string): string | null {
    return this.downloadFailureMessages.get(bookUrl) ?? null;
  }

  /** 上游 isBookPreparingDownload（:410）：集合直读 */
  isBookPreparingDownload(bookUrl: string): boolean {
    return this.pendingDownloadBookUrls.has(bookUrl);
  }

  /**
   * 上游 observeDownloadAndExportChanges（:482）改写：CacheBook 5 条 Flow → 回调挂接 +
   * 1s flush 循环（上游 :535 delay 轮询同频）。导出更新流（ExportBookService）未移植，留波 3 导出面。
   */
  startObservers(): void {
    if (this.observersStarted) {
      return;
    }
    this.observersStarted = true;
    CacheBook.onCacheSuccess = (chapter: BookChapter): void => {
      this.pendingCacheCountRefreshBookUrls.add(chapter.bookUrl);
      this.pendingDownloadRunningRefresh = true;
    };
    CacheBook.onQueueChanged = (bookUrl: string): void => {
      this.pendingDownloadStatusBookUrls.add(bookUrl);
      this.pendingDownloadRunningRefresh = true;
    };
    CacheBook.onStateChange = (): void => {
      this.pendingDownloadRunningRefresh = true;
    };
    this.flushTimerId = setInterval((): void => {
      void this.flushDownloadStatusRefresh();
    }, 1000);
  }

  stopObservers(): void {
    this.observersStarted = false;
    if (this.flushTimerId !== -1) {
      clearInterval(this.flushTimerId);
      this.flushTimerId = -1;
    }
  }

  /** 上游 syncDownloadRunning（:571）：isDownloadRunning = 状态面重算（本端 UiState 无此字段，读 CacheBook） */
  isDownloadRunning(): boolean {
    return CacheBook.isDownloadRunning();
  }

  /**
   * 上游 flushDownloadStatusRefresh（:623，逻辑一致）：取 pending 集 → 章数重算/状态清点 →
   * emitBooksChanged。本端 calculateCacheCount 与 emitBooksChanged 均已在波 2 落地。
   */
  private async flushDownloadStatusRefresh(): Promise<void> {
    const cacheRefreshBookUrls: string[] = Array.from(this.pendingCacheCountRefreshBookUrls);
    for (const url of cacheRefreshBookUrls) {
      this.pendingCacheCountRefreshBookUrls.delete(url);
    }
    const statusBookUrls: string[] = Array.from(this.pendingDownloadStatusBookUrls);
    for (const url of statusBookUrls) {
      this.pendingDownloadStatusBookUrls.delete(url);
    }
    const shouldSyncDownloadRunning: boolean = this.pendingDownloadRunningRefresh
      || cacheRefreshBookUrls.length > 0 || statusBookUrls.length > 0;
    this.pendingDownloadRunningRefresh = false;
    const changedBookUrls: string[] = [];
    const visibleBookUrls: string[] = this.visibleBookUrls();
    for (const bookUrl of cacheRefreshBookUrls) {
      if (visibleBookUrls.indexOf(bookUrl) >= 0) {
        const book: Book | null = await AppModule.books.getBook(bookUrl);
        if (book !== null) {
          this.cacheCounts.set(bookUrl, await this.calculateCacheCount(book));
          changedBookUrls.push(bookUrl);
        }
      }
    }
    for (const bookUrl of statusBookUrls) {
      if (visibleBookUrls.indexOf(bookUrl) >= 0) {
        changedBookUrls.push(bookUrl);
      }
    }
    if (shouldSyncDownloadRunning) {
      // 上游 syncDownloadRunning：isDownloadRunning 写进 state；本端读面直连 CacheBook，无需写 state
    }
    this.emitBooksChanged(changedBookUrls);
  }

  /** 上游 startDownloadForVisibleBooks（:663）：批量下发（count 走 effects，finally sync） */
  async startDownloadForVisibleBooks(downloadAllChapters: boolean): Promise<number> {
    const bookUrls: string[] = this.visibleBookUrls();
    for (const url of bookUrls) {
      this.downloadFailureMessages.delete(url);
    }
    const books: Book[] = this.state.books.filter(
      (book: Book) => bookUrls.indexOf(book.bookUrl) >= 0);
    try {
      // 上游 Book.lastChapterIndex（Book.kt:177）= totalChapterNum - 1（本端实体无该 getter，按上游定义内联）
      const entries: CacheQueueEntry[] = books.map((book: Book) => new CacheQueueEntry(
        book,
        downloadAllChapters ? 0 : book.durChapterIndex,
        book.totalChapterNum - 1));
      CacheBook.startAll(entries);
      return entries.length;
    } finally {
      // 上游 onFinally syncDownloadRunning（本端读面直连）
    }
  }

  /** 上游 toggleBookDownload（:677）：下载中/待准入 → remove；否则 pending + executeRange */
  async toggleBookDownload(book: Book): Promise<void> {
    if (Book.isLocal(book)) {
      return;
    }
    if (this.isBookDownloading(book.bookUrl) || this.pendingDownloadBookUrls.has(book.bookUrl)) {
      CacheBook.remove(book.bookUrl);
      this.pendingDownloadBookUrls.delete(book.bookUrl);
      this.emitBookChanged(book.bookUrl);
      return;
    }
    this.pendingDownloadBookUrls.add(book.bookUrl);
    this.downloadFailureMessages.delete(book.bookUrl);
    this.emitBookChanged(book.bookUrl);
    if (book.totalChapterNum - 1 < book.durChapterIndex) {
      this.pendingDownloadBookUrls.delete(book.bookUrl);
      return;
    }
    CacheBook.start(book, book.durChapterIndex, book.totalChapterNum - 1);
    const state = CacheBook.getState(book.bookUrl);
    if (state !== null && state.successCount === 0 && state.waitingCount === 0
      && state.runningIndices.length === 0) {
      this.pendingDownloadBookUrls.delete(book.bookUrl);
      this.downloadFailureMessages.set(book.bookUrl, '没有可缓存的章节');
      this.emitBookChanged(book.bookUrl);
      this.emit(BookshelfManageEffect.showMessage('没有可缓存的章节'));
    }
  }

  /** 上游 downloadBooks（:776）：批量下发 + 队列文案 */
  async downloadBooks(bookUrls: string[], downloadAllChapters: boolean): Promise<number> {
    if (bookUrls.length === 0) {
      return 0;
    }
    for (const url of bookUrls) {
      this.downloadFailureMessages.delete(url);
    }
    const books: Book[] = [];
    for (const url of bookUrls) {
      const book: Book | null = await AppModule.books.getBook(url);
      if (book !== null) {
        books.push(book);
      }
    }
    const entries: CacheQueueEntry[] = books.map((book: Book) => new CacheQueueEntry(
      book,
      downloadAllChapters ? 0 : book.durChapterIndex,
      book.totalChapterNum - 1));
    CacheBook.startAll(entries);
    if (entries.length > 0) {
      this.emit(BookshelfManageEffect.showMessage('已加入缓存队列: ' + entries.length.toString() + ' 本'));
    } else {
      this.emit(BookshelfManageEffect.showMessage('没有可缓存的书籍'));
    }
    return entries.length;
  }

  // ---------------- 波 2 数据面（issue #140 #5/#18/#19/#22/#28/#42，1:1 出 golden） ----------------

  /** 上游 getCacheCount（:398）：Map 直读，未装载返回 undefined（Int? 语义） */
  getCacheCount(bookUrl: string): number | undefined {
    return this.cacheCounts.get(bookUrl);
  }

  /**
   * 上游 calculateCacheCount（:653，1:1）：min(正文文件数 + 卷数, 总章数)。
   * 正文文件数 = BookHelp.getChapterFiles 等价（BookCacheMaintenanceRepository.getCachedFileNames）
   * 里 .nb 结尾的文件；卷数/总章数走 chapters 表（BookRepository.getVolumeCount / getChapterCount）。
   */
  private async calculateCacheCount(book: Book): Promise<number> {
    const cacheNames: string[] = await AppModule.bookCacheMaintenanceRepository.getCachedFileNames(book);
    if (cacheNames.length === 0) {
      return 0;
    }
    const totalCount: number = await AppModule.books.getChapterCount(book.bookUrl);
    let cachedFileCount: number = 0;
    for (const name of cacheNames) {
      if (name.endsWith('.nb')) {
        cachedFileCount++;
      }
    }
    const volumeCount: number = await AppModule.books.getVolumeCount(book.bookUrl);
    return Math.min(cachedFileCount + volumeCount, totalCount);
  }

  /**
   * 上游 loadCacheCounts（:586，1:1）：只装载可见书、非本地书；换组后清掉不可见条目；
   * 有变化时 cacheVersion 自增。一次性读改写下由 observeBooks（applyFilter 后）调用。
   */
  async loadCacheCounts(): Promise<void> {
    const visibleBookUrls: string[] = this.visibleBookUrls();
    for (const bookUrl of Array.from(this.cacheCounts.keys())) {
      if (visibleBookUrls.indexOf(bookUrl) < 0) {
        this.cacheCounts.delete(bookUrl);
      }
    }
    const changedBookUrls: string[] = [];
    for (const book of this.state.books) {
      if (!Book.isLocal(book) && !this.cacheCounts.has(book.bookUrl)) {
        this.cacheCounts.set(book.bookUrl, await this.calculateCacheCount(book));
        changedBookUrls.push(book.bookUrl);
      }
    }
    if (changedBookUrls.length > 0) {
      this.state.cacheVersion = this.state.cacheVersion + 1;
    }
  }

  /** 上游 scheduleCacheCountRefresh（:609）数据面缺口替代：缓存页动作后直接重算该书 */
  async refreshCacheCount(bookUrl: string): Promise<void> {
    if (bookUrl.length === 0) {
      return;
    }
    const book: Book | null = await AppModule.books.getBook(bookUrl);
    if (book === null) {
      return;
    }
    this.cacheCounts.set(bookUrl, await this.calculateCacheCount(book));
    this.state.cacheVersion = this.state.cacheVersion + 1;
  }

  /** 上游 clearCachesForBooks（:737）数据面：逐本删缓存目录 + 章数清零 + 单本回传 */
  async clearCachesForBooks(bookUrls: string[]): Promise<number> {
    let cleared: number = 0;
    for (const bookUrl of bookUrls) {
      const ok: boolean = await AppModule.bookCacheCleanupRepository.clear(bookUrl);
      if (ok) {
        cleared++;
      }
      this.cacheCounts.set(bookUrl, 0);
      this.emitBookChanged(bookUrl);
    }
    return cleared;
  }

  /** 上游 clearCacheForBook（:1108）数据面：单本清缓存；书不存在（clear 返回 false）不计入 */
  async clearCacheForBook(book: Book): Promise<boolean> {
    const ok: boolean = await AppModule.bookCacheCleanupRepository.clear(book.bookUrl);
    if (ok) {
      this.cacheCounts.set(book.bookUrl, 0);
      this.emitBookChanged(book.bookUrl);
    }
    return ok;
  }

  // ---------------- 波 2 控制接线（#29 moveBookOrder / #31 单本换源） ----------------

  /**
   * 上游 moveBookOrder（:752，逻辑一致）：拖拽重排 → 按 sort 方向重算 order → 落库。
   * order 写回走波 2 补的 BookRepository.updateAll（上游 update(vararg)，sortId=books.order_num）。
   * 断言：落库后按 sortId 升序查 bookUrl 顺序 = 重排后顺序。
   */
  async moveBookOrder(fromIndex: number, toIndex: number): Promise<boolean> {
    const books: Book[] = this.state.books;
    if (fromIndex < 0 || fromIndex >= books.length || toIndex < 0 || toIndex >= books.length
      || fromIndex === toIndex) {
      return false;
    }
    const reordered: Book[] = books.slice();
    const moved: Book = reordered[fromIndex];
    reordered.splice(fromIndex, 1);
    reordered.splice(toIndex, 0, moved);
    const isDescending: boolean = this.state.bookSortOrder === 1;
    const maxOrder: number = reordered.length;
    for (let index: number = 0; index < reordered.length; index++) {
      reordered[index].order = isDescending ? maxOrder - index : index + 1;
    }
    this.state.books = reordered;
    this.state.cacheVersion = this.state.cacheVersion + 1;
    try {
      await AppModule.books.updateAll(reordered);
    } catch (err) {
      Logger.error('moveBookOrder save failed: ' + (err as Error).message);
      this.emit(BookshelfManageEffect.showMessage('排序保存失败'));
      return false;
    }
    this.emitBooksChanged(reordered.map((book: Book) => book.bookUrl));
    return true;
  }

  /**
   * 上游 changeBookSource（:797，逻辑一致）：单本换源。域语义由 ChangeSourceWorkflow.changeTo
   * 承担（与详情页同一实现，含事务）；成功后章数缓存清零 + 单本回传。
   */
  async changeBookSource(oldBookUrl: string, source: BookSource, book: Book,
    chapters: BookChapter[]): Promise<boolean> {
    const oldBook: Book | null = await AppModule.books.getBook(oldBookUrl);
    if (oldBook === null) {
      return false;
    }
    try {
      await ChangeSourceWorkflow.changeTo(oldBook, book, chapters, this.currentChangeSourceOptions());
    } catch (err) {
      Logger.error('changeBookSource failed: ' + (err as Error).message);
      this.emit(BookshelfManageEffect.showMessage('换源失败'));
      return false;
    }
    this.cacheCounts.delete(oldBookUrl);
    this.cacheCounts.set(book.bookUrl, 0);
    this.emitBookChanged(book.bookUrl);
    this.emit(BookshelfManageEffect.showMessage('换源完成'));
    return true;
  }

  // ---------------- 波 2 预览执行面（#33/#37/#40/#41，复用既有 BookRepository） ----------------

  /**
   * 上游 migratePreviewItem（:889，逻辑一致）：按选中候选执行 changeTo → 清缓存计数 →
   * removePreviewItem → 单本回传。目录失败抛错（上游 error("获取目录失败")）走 onError 文案。
   */
  async migratePreviewItem(oldBookUrl: string): Promise<boolean> {
    const item: BatchChangeSourcePreviewItem | undefined = this.state.batchChangePreviewItems.find(
      (entry: BatchChangeSourcePreviewItem) => entry.oldBook.bookUrl === oldBookUrl);
    if (item === undefined) {
      return false;
    }
    const candidate: BatchChangeSourceCandidate | null = item.selectedCandidate;
    if (candidate === null) {
      return false;
    }
    try {
      const chapters: BookChapter[] | null = await ChangeSourceWorkflow.useCase.loadCandidateChapters(
        candidate.source, candidate.book);
      if (chapters === null) {
        throw new Error('获取目录失败');
      }
      const oldBook: Book | null = await AppModule.books.getBook(oldBookUrl);
      await ChangeSourceWorkflow.changeTo(oldBook !== null ? oldBook : item.oldBook,
        candidate.book, chapters, this.state.batchChangeOptions);
    } catch (err) {
      Logger.error('migratePreviewItem failed: ' + (err as Error).message);
      this.emit(BookshelfManageEffect.showMessage('迁移失败\n' + (err as Error).message));
      return false;
    }
    this.cacheCounts.delete(oldBookUrl);
    this.cacheCounts.set(candidate.book.bookUrl, 0);
    this.removePreviewItem(oldBookUrl);
    this.emitBookChanged(candidate.book.bookUrl);
    this.emit(BookshelfManageEffect.showMessage('迁移完成'));
    return true;
  }

  /**
   * 上游 addPreviewItemToShelf（:982，逻辑一致）：未入架的候选书入架 ——
   * 去 notShelf 位、order=0 时取 min(order)-1、insert 书行 + 整本目录覆盖写。
   * 断言：books 表 +1 行且 group/order 与写入参数一致（golden case 覆盖）。
   */
  async addPreviewItemToShelf(oldBookUrl: string): Promise<boolean> {
    const item: BatchChangeSourcePreviewItem | undefined = this.state.batchChangePreviewItems.find(
      (entry: BatchChangeSourcePreviewItem) => entry.oldBook.bookUrl === oldBookUrl);
    if (item === undefined) {
      return false;
    }
    const candidate: BatchChangeSourceCandidate | null = item.selectedCandidate;
    if (candidate === null) {
      return false;
    }
    try {
      const chapters: BookChapter[] | null = await ChangeSourceWorkflow.useCase.loadCandidateChapters(
        candidate.source, candidate.book);
      if (chapters === null) {
        throw new Error('获取目录失败');
      }
      removeType(candidate.book, BookType.notShelf);
      if (candidate.book.order === 0) {
        candidate.book.order = (await AppModule.books.getMinOrder()) - 1;
      }
      await AppModule.books.insert(candidate.book);
      await AppModule.books.insertChapters(candidate.book.bookUrl, chapters);
    } catch (err) {
      Logger.error('addPreviewItemToShelf failed: ' + (err as Error).message);
      this.emit(BookshelfManageEffect.showMessage('添加书籍失败\n' + (err as Error).message));
      return false;
    }
    this.emit(BookshelfManageEffect.showMessage('已添加到书架'));
    return true;
  }

  /**
   * 上游 migrateAllPreviewItems（:1028，逻辑一致）：逐项迁移，进度写 changeSourceProgress；
   * 单项无候选或缺目录按上游 return@forEachIndexed 跳过（不中断队列）。
   */
  async migrateAllPreviewItems(): Promise<number> {
    const items: BatchChangeSourcePreviewItem[] = this.state.batchChangePreviewItems.filter(
      (entry: BatchChangeSourcePreviewItem) => entry.canMigrate);
    if (items.length === 0) {
      return 0;
    }
    this.state.isChangingSource = true;
    this.state.changeSourceProgress = '0 / ' + items.length.toString();
    let migrated: number = 0;
    try {
      for (let index: number = 0; index < items.length; index++) {
        const item: BatchChangeSourcePreviewItem = items[index];
        this.state.changeSourceProgress = (index + 1).toString() + ' / ' + items.length.toString()
          + '  ' + item.oldBook.name;
        const candidate: BatchChangeSourceCandidate | null = item.selectedCandidate;
        if (candidate === null) {
          continue;
        }
        const chapters: BookChapter[] | null = await ChangeSourceWorkflow.useCase.loadCandidateChapters(
          candidate.source, candidate.book);
        if (chapters === null) {
          continue;
        }
        const oldBook: Book | null = await AppModule.books.getBook(item.oldBook.bookUrl);
        await ChangeSourceWorkflow.changeTo(oldBook !== null ? oldBook : item.oldBook,
          candidate.book, chapters, this.state.batchChangeOptions);
        migrated++;
      }
    } finally {
      this.cacheCounts.clear();
      this.state.batchChangePreviewItems = [];
      this.state.isChangingSource = false;
      this.state.changeSourceProgress = '';
      this.state.cacheVersion = this.state.cacheVersion + 1;
    }
    this.emit(BookshelfManageEffect.showMessage('批量迁移完成'));
    return migrated;
  }

  /** 上游 addAllPreviewItemsToShelf（:1069，逻辑一致）：逐项入架，进度写 changeSourceProgress */
  async addAllPreviewItemsToShelf(): Promise<number> {
    const items: BatchChangeSourcePreviewItem[] = this.state.batchChangePreviewItems.filter(
      (entry: BatchChangeSourcePreviewItem) => entry.canMigrate);
    if (items.length === 0) {
      return 0;
    }
    this.state.isChangingSource = true;
    this.state.changeSourceProgress = '0 / ' + items.length.toString();
    let added: number = 0;
    try {
      for (let index: number = 0; index < items.length; index++) {
        const item: BatchChangeSourcePreviewItem = items[index];
        this.state.changeSourceProgress = (index + 1).toString() + ' / ' + items.length.toString()
          + '  ' + item.oldBook.name;
        const candidate: BatchChangeSourceCandidate | null = item.selectedCandidate;
        if (candidate === null) {
          continue;
        }
        const chapters: BookChapter[] | null = await ChangeSourceWorkflow.useCase.loadCandidateChapters(
          candidate.source, candidate.book);
        if (chapters === null) {
          continue;
        }
        removeType(candidate.book, BookType.notShelf);
        if (candidate.book.order === 0) {
          candidate.book.order = (await AppModule.books.getMinOrder()) - 1;
        }
        await AppModule.books.insert(candidate.book);
        await AppModule.books.insertChapters(candidate.book.bookUrl, chapters);
        added++;
      }
    } finally {
      this.state.batchChangePreviewItems = [];
      this.state.isChangingSource = false;
      this.state.changeSourceProgress = '';
      this.state.cacheVersion = this.state.cacheVersion + 1;
    }
    this.emit(BookshelfManageEffect.showMessage('批量添加完成'));
    return added;
  }

  // ---------------- 导出执行（issue #155；上游 ExportBookService.exportBookUpdateFlow 的等价面） ----------------

  /** 导出执行服务（AppModule 装配；缓存在 AppModule.init 注入 tempRoot） */
  private exportService(): BookExportService {
    return AppModule.bookExportService;
  }

  /**
   * 导出计划（上游 startExport 的 exportTypeFor + getExportFileName 两步；失败抛给调用方 toast）。
   * 返回 null = 该书在计划阶段判不可导（已 toast），不中断其余书。
   */
  private planExportOrNull(book: Book, settings: BookExportSettings): BookExportPlan | null {
    try {
      return this.exportService().planExport(book, settings);
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.warn('BookshelfManageController.exportBooks plan failed: ' + message);
      this.emit(BookshelfManageEffect.showMessage(book.name + '：' + message));
      return null;
    }
  }

  /**
   * 上游 startExport（BookshelfManageScreen.kt:1789）：格式判定 + 启动导出。本端等价承载：
   * 逐本「DocumentViewPicker.save 选位 → 组装 → fileIo 写入」，返回成功本数供页面 toast。
   * 用户在 picker 取消（uris 空）不计失败，与上游「选完目录才导」的用户取消语义一致。
   */
  async exportBooks(books: Book[], settings: BookExportSettings, onProgress: (done: number, total: number, name: string) => void): Promise<number> {
    const context: common.UIAbilityContext = AppModule.context;
    const service: BookExportService = this.exportService();
    const rules: ReplaceRule[] = await AppModule.replaceRules.getAll();
    let succeeded: number = 0;
    let done: number = 0;
    for (const book of books) {
      done = done + 1;
      onProgress(done, books.length, book.name);
      const plan: BookExportPlan | null = this.planExportOrNull(book, settings);
      if (plan === null) {
        continue;
      }
      try {
        const options = new picker.DocumentSaveOptions();
        options.newFileNames = [plan.fileName];
        options.fileSuffixChoices = [plan.suffix];
        const uris: string[] = await new picker.DocumentViewPicker(context).save(options);
        if (uris.length === 0) {
          continue;
        }
        const bytes: Uint8Array = plan.format === 'epub'
          ? await service.assembleEpub(book, settings, rules)
          : await service.assembleTxt(book, settings, rules);
        const file = fileIo.openSync(uris[0],
          fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
        try {
          // issue #168: 大文件同步写盘在主线程触发 THREAD_BLOCK_3S，改走异步 write（@ohos.file.fs d.ts:3557 Promise 重载）
          await fileIo.write(file.fd, bytes.buffer as ArrayBuffer, { length: bytes.byteLength });
        } finally {
          fileIo.closeSync(file);
        }
        succeeded = succeeded + 1;
        this.emitBookChanged(book.bookUrl);
      } catch (err) {
        const message: string = (err as Error).message;
        Logger.error('BookshelfManageController.exportBooks failed: ' + book.bookUrl + ' ' + message);
        this.emit(BookshelfManageEffect.showMessage(book.name + ' 导出失败：' + message));
      }
    }
    return succeeded;
  }

}
