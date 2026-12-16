import { AppModule } from '../../../di/AppModule';
import { ReadRecordRepository } from '../../../data/repository/ReadRecordRepository';
import { ReadRecordTimelineDay } from '../../../data/entities/readRecord/ReadRecordTimelineDay';
import { SearchBook as SearchBookEntity } from '../../../data/entities/SearchBook';
import { RelatedBooks } from '../../../model/webBook/RelatedBooks';
import { WebBook } from '../../../model/webBook/WebBook';
import { ThemeSettings } from '../../../help/config/settings/ThemeSettings';
import { ImportArchiveService } from '../../../service/localBook/import/ImportArchive';
import { AppPattern, FileDoc } from '../../../service/localBook/import/Models';
import { matchesRegex } from '../../../service/localBook/import/Utils';
import { SourceCallBack } from '../../../model/SourceCallBack';
import { MainNavigator } from '../../../ui/main/MainNavigator';
import { AppDatabase } from '../../../data/AppDatabase';
import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookGroup } from '../../../data/entities/BookGroup';
import { BookSource } from '../../../data/entities/BookSource';
import { BookType } from '../../../constant/BookType';
import { BookHelp } from '../../../help/book/BookHelp';
import { Logger } from '../../../utils/AppLog';
import { AppEventBus, SourceChangedEvent } from '../../../utils/AppEventBus';
import { BookInfo, SearchBook, SourceScheduler } from '../../../service/source/schedule/SourceScheduler';
import { LocalBookSource, LocalSourceKind } from '../../../model/localBook/LocalBookSource';
import { BookshelfConflict, ConflictBookSummary } from '../../../domain/usecase/AddToBookshelfUseCase';
import { FindBookshelfConflictUseCase } from '../../../domain/usecase/FindBookshelfConflictUseCase';
import type { ShelfSummaryPort } from '../../../domain/usecase/FindBookshelfConflictUseCase';
import { ShelfBookSummary } from '../../../data/entities/ShelfBookSummary';
import { ClearBookCacheUseCase } from '../../../domain/usecase/ClearBookCacheUseCase';
import { LocalBook } from '../../../model/localBook/LocalBook';
import { ImportPlatform } from '../../../service/localBook/import/ImportPlatform';
import { bookshelfMinOrder, ChangeSourceCandidate, ChangeSourceUseCase, resolveBookshelfConflictUseCase } from './ChangeSourceUseCase';
import { BookMatchKey } from '../../../domain/model/BookMatchKey';
import { ChangeSourceWorkflow } from './ChangeSourcePorts';
import { ChangeBookSourceResult } from '../../../domain/usecase/ChangeBookSourceUseCase';
import {
  BookInfoBookUi,
  BookInfoDialog,
  BookInfoDialogKind,
  BookInfoEffect,
  BookInfoEffectKind,
  BookInfoIntent,
  BookInfoIntentKind,
  BookInfoMenuAction,
  BookInfoSheet,
  BookInfoSheetKind,
  BookInfoSourceUi,
  ArchiveEntriesState,
  BookInfoUiState,
  RelatedBooksUi,
  VariableEditorUiState
} from './BookInfoContract';
import { ChangeSourceMigrationOptions } from '../../../domain/model/ChangeSourceMigrationOptions';

/** ShelfSummaryPort 的产品装配：BookDao.getShelfBookSummaries（BookDao.ets:150，实现在 BookDaoImpl.ets:821）。 */
class BookDaoShelfSummaryPort implements ShelfSummaryPort {
  async getShelfBookSummaries(): Promise<ShelfBookSummary[]> {
    return AppModule.book.getShelfBookSummaries();
  }
}

/**
 * 书籍详情页 ViewModel。上游：ui/book/info/BookInfoViewModel.kt（2163 行）
 *
 * 结构照抄上游：
 *   - initData(bookUrl, name, author, origin, coverPath)：装载书籍 / 目录 / 分组 / 书源
 *   - onIntent(intent)：唯一入口，按 kind 分派
 *   - effect 队列替代 MutableSharedFlow：宿主每次动作后 drainEffects() 取走并执行
 *
 * 上游依赖里，鸿蒙侧**没有**的注入项与它们的替代处理：
 *   RemoteBookRepository / WebDav（上传、远程同步）、ReadRecordRepository（阅读记录）、
 *   BookKnowledgeGateway（AI 角色/知识/事件）、PrivateAccessGateway（私密内容）、
 *   ChangeBookSourceUseCase 的事务语义，
 *   对应的菜单项与入口一律走 SHOW_MESSAGE「未移植」提示，不做静默失败。
 *
 * 数据层直接调用 AppModule（等价上游的网关注入）：books / chapters / bookGroups / bookSources /
 * parserOf。这是本移植既有约定（ui/main/routes 里同样如此）。
 */
export class BookInfoViewModel {
  private state: BookInfoUiState = new BookInfoUiState();
  private effects: BookInfoEffect[] = [];
  private currentBook: Book | null = null;
  private chapterList: BookChapter[] = [];
  private groups: BookGroup[] = [];
  private sources: BookSource[] = [];
  private bookSource: BookSource | null = null;
  /** 书是否真在书架里（上游 inBookshelf；临时书 = 从搜索结果进来、还没入架） */
  private inBookshelf: boolean = false;
  /** 本地书源文件读不到（备份恢复后只有书籍行）。真值只由 LocalBookSource 给出 */
  private localFileMissing: boolean = false;
  /** 上游 findBookshelfConflictUseCase（构造注入；本端经 ShelfSummaryPort 接 BookDaoImpl.getShelfBookSummaries） */
  private readonly findBookshelfConflictUseCase: FindBookshelfConflictUseCase;
  /** 上游 clearBookCacheUseCase（构造注入；本端网关 BookCacheCleanupRepository，见 BookCacheManageScreen.ets:89 同源装配） */
  private readonly clearBookCacheUseCase: ClearBookCacheUseCase;
  /** 上游 readRecordRepository（构造注入 :111；本端 AppModule.readRecordRepository 进程内单实例） */
  private readonly readRecordRepository: ReadRecordRepository;
  /** 上游 currentReadRecordTotalTime :284 */
  private currentReadRecordTotalTime: number = 0;
  /** 上游 currentReadRecordTimelineDays :285 */
  private currentReadRecordTimelineDays: ReadRecordTimelineDay[] = [];
  /** 上游 observingReadRecordKey :286（name|||author|||bookUrl 身份键） */
  private observingReadRecordKey: string | null = null;
  /** 上游 readRecordObserveJob :314（协程 Job 的回调面替代） */
  private readRecordObserveActive: boolean = false;
  /** 上游 currentRelatedBooks :278 */
  private currentRelatedBooks: RelatedBooksUi[] = [];
  /** 上游 relatedBooksLoadJob :315（350ms 延迟装载的取消句柄） */
  private relatedBooksTimer: number = -1;
  /** 上游 AUTHOR_OTHER_WORKS_KEY :2134 */
  private static readonly AUTHOR_OTHER_WORKS_KEY: string = 'author-other-works';
  /** 上游 AppPattern.authorRegex（常量 AppPattern.kt:36） */
  private static readonly AUTHOR_REGEX: RegExp = new RegExp('^\\s*作\\s*者[:：\\s]+|\\s+著');
  /** 带载荷 Sheet（VARIABLE / ARCHIVE_ENTRIES）的暂存：state.sheet 只存 kind 数字 */
  private pendingSheet: BookInfoSheet | null = null;
  /** 上游 pendingShelfBook :290：冲突待处理的那本内存书，resolveShelfConflict 的书与目录来源 */
  private pendingShelfBook: Book | null = null;
  /** 上游 shelfDuplicates :298 与身份记忆 :306（BookMatchKey.of(name/author) 二元组），身份没变不重查 */
  private shelfDuplicates: ConflictBookSummary[] = [];
  private shelfDuplicateIdentity: string | null = null;

  /** 「本地文件缺失」的统一文案：详情页提示与点击拦截共用一句，避免两处措辞漂移 */
  private static readonly LOCAL_FILE_MISSING_HINT: string = '本地文件缺失，请重新导入该书';

  constructor() {
    this.findBookshelfConflictUseCase = new FindBookshelfConflictUseCase(new BookDaoShelfSummaryPort());
    this.clearBookCacheUseCase = new ClearBookCacheUseCase(AppModule.bookCacheCleanupRepository);
    this.readRecordRepository = AppModule.readRecordRepository;
  }

  /**
   * 状态变化通知（宿主把一个计数器 +1，驱动 ArkUI 重渲染）。
   *
   * 为什么必须有：详情页把 vm 当普通成员传下去（@Prop 深拷贝会丢类原型），ArkUI 观察不到
   * vm 内部字段，只能靠"宿主计数 + 页面在渲染帧里读一次计数"来广播。onIntent 同步返回后
   * 宿主会自己 +1，但换源面板这类动作要在 await 之后才 setSheet，同步的那一次 +1 已经
   * 过去了；所以状态变更的收口（syncState）必须再通知一次，否则面板永远不出现。
   */
  onChanged: () => void = () => {};

  /** 宿主用：取走累积的副作用 */
  drainEffects(): BookInfoEffect[] {
    const drained: BookInfoEffect[] = this.effects;
    this.effects = [];
    return drained;
  }

  snapshot(): BookInfoUiState {
    return this.state;
  }

  /** 目录底栏数据出参（feat/toc-sheet-integrate）：chapterList 不进 UiState，宿主经本方法取展示序 */
  chapterListSnapshot(): BookChapter[] {
    return this.chapterList;
  }

  /** 目录底栏 onRefresh（在架书）：重读 chapters 表（重分章后的数据面回读；未入架书走 REFRESH_BOOK 链） */
  async reloadChapterList(): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    this.chapterList = await AppModule.chapters.getChapterList(book.bookUrl);
  }

  /** 屏层读带载荷 Sheet（VARIABLE）的编辑器内容；kind 仍以 snapshot().sheet 为准 */
  pendingSheetSnapshot(): BookInfoSheet | null {
    return this.pendingSheet;
  }

  groupsSnapshot(): BookGroup[] {
    return this.groups;
  }

  sourcesSnapshot(): BookSource[] {
    return this.sources;
  }

  currentBookSnapshot(): Book | null {
    return this.currentBook;
  }

  private emit(effect: BookInfoEffect): void {
    this.effects.push(effect);
  }

  /**
   * 集成接线（agent-4）：打开书籍知识页。上游 BookInfoEffect.OpenKnowledgeList
   * （BookInfoRouteScreen.kt:210-212 → onOpenKnowledgeList(bookUrl)）。
   */
  private openKnowledge(): void {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.OPEN_KNOWLEDGE);
    effect.bookUrl = book.bookUrl;
    this.emit(effect);
  }

  /** 上游 openShelfConflictBook / openShelfDuplicate 共用（:1430-1442）：先收 Sheet 再发导航。 */
  private emitBookInfoNavigation(summary: ConflictBookSummary | null): void {
    if (summary === null) {
      return;
    }
    this.dismissSheet();
    const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.NAVIGATE_TO_BOOK_INFO);
    effect.navName = summary.name;
    effect.navAuthor = summary.author;
    effect.navOrigin = summary.origin;
    effect.navCoverPath = summary.displayCover ?? "";
    this.emit(effect);
  }

  /** 上游 addToBookshelf :941-944 的 BookshelfConflict 投影（详情页内存对象拼装，不另立类）。 */
  private buildConflict(book: Book): BookshelfConflict {
    return new BookshelfConflict(
      new ConflictBookSummary(book.bookUrl, book.name, book.author, book.coverUrl, book.customCoverUrl, book.origin,
        book.originName.trim().length > 0 ? book.originName : book.origin, book.totalChapterNum, book.latestChapterTitle),
      this.shelfDuplicates);
  }

  private message(text: string): void {
    this.emit(BookInfoEffect.message(text));
  }

  private notPorted(what: string, upstream: string): void {
    this.message(what + ' 未移植（上游：' + upstream + '）');
  }

  // ------------------------------------------------------------------ 初始化

  /**
   * 上游 initData(bookUrl, name, author, origin, coverPath)：
   * 已在书架 → 从库里读；不在书架（来自搜索结果）→ 用入参拼一本临时书，type 打 notShelf 标记。
   */
  async initData(
    bookUrl: string,
    name: string = '',
    author: string = '',
    origin: string = '',
    coverPath: string = '',
  ): Promise<void> {
    let loaded: Book | null = null;
    try {
      loaded = await AppModule.books.getBook(bookUrl);
    } catch (err) {
      Logger.error('BookInfo initData: getBook failed: ' + (err as Error).message);
    }
    if (loaded !== null) {
      this.currentBook = loaded;
      this.inBookshelf = true;
    } else {
      const transient: Book = new Book();
      transient.bookUrl = bookUrl;
      transient.name = name.length > 0 ? name : bookUrl;
      transient.author = author;
      transient.origin = origin.length > 0 ? origin : BookType.localTag;
      transient.intro = null;
      transient.type = transient.type | BookType.notShelf;
      this.currentBook = transient;
      this.inBookshelf = false;
    }
    // 上游 loadBook（:330-334）：换书时先清旧副本的阅读记录观察与关联书籍，再喂 UI，
    // 否则旧 key 的时长/时间线会闪现在新书详情上。
    this.clearReadRecordObserve();
    this.cancelRelatedBooksLoad();
    // 先把书籍行喂给 UI，再去做目录/书源这些可能慢或失败的活：
    // 否则 loadChapters 一旦挂在解析或抛错，详情页头部（作者/来源/章节数/简介）永远停在
    // book 为 null 的空壳上——真机症状就是「佚名 · 文本」「章节 —」「来源 —」「暂无简介」。
    this.syncState();
    await this.loadGroups();
    await this.loadBookSource();
    this.syncState();
    this.observeReadRecordIfNeeded(this.currentBook);
    this.scheduleRelatedBooksLoad(this.currentBook);
    try {
      await this.loadChapters();
    } catch (err) {
      // 目录解析失败（PDF/EPUB 解析归数据线）不该把详情页一起打死：标记失败并保留已读到的基本信息
      Logger.error('BookInfo loadChapters failed: ' + (err as Error).message);
      this.state.tocLoadFailed = true;
      this.state.isTocLoading = false;
    }
    this.syncState();
    // 上游 loadBook → refreshMeta 尾（BookInfoViewModel.kt:1250-1251）：装载后按（可能被爬取改写的）身份重算疑似副本
    if (this.currentBook !== null) {
      await this.refreshShelfDuplicates(this.currentBook);
    }
    this.syncState();
  }

  private async loadGroups(): Promise<void> {
    try {
      this.groups = await AppModule.bookGroupRepository.flowAll();
    } catch (err) {
      Logger.error('BookInfo loadGroups failed: ' + (err as Error).message);
      this.groups = [];
    }
  }

  private async loadBookSource(): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null || AppModule.isLocalBook(book)) {
      this.bookSource = null;
      return;
    }
    try {
      this.bookSource = await AppModule.bookSources.getBookSource(book.origin);
    } catch (err) {
      Logger.error('BookInfo loadBookSource failed: ' + (err as Error).message);
      this.bookSource = null;
    }
  }

  /**
   * 上游 upBook：先读库里的目录，空则重建一次。
   *
   * 重建按书分流，顺序照抄上游 upBook → loadChapter：本地书解析源文件
   * （LocalBook.getChapterList），在线书拉书源（WebBook.getChapterList）。
   * 上游只对在线书这一步，本地书是漏项还是有意留空存疑；本端按"库空就重建"统一，
   * 因为备份恢复后的书籍行普遍没有目录，不给本地书重建就永远进不了阅读页。
   */
  private async loadChapters(): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    this.state.isTocLoading = true;
    this.state.tocLoadFailed = false;
    this.localFileMissing = false;
    try {
      this.chapterList = await AppModule.chapters.getChapterList(book.bookUrl);
    } catch (err) {
      Logger.error('BookInfo loadChapters failed: ' + (err as Error).message);
      this.chapterList = [];
    }
    if (this.chapterList.length === 0) {
      if (AppModule.isLocalBook(book)) {
        await this.parseLocalChapters(book, false);
      } else {
        await this.pullTocFromSource(book);
      }
    }
    this.state.isTocLoading = false;
    this.state.hasChapters = this.chapterList.length > 0;
  }

  /**
   * 拉在线目录。
   *
   * 注意与上游的差异：上游 WebBook.getChapterListAwait 只把目录放内存，入架时才落库
   * （VM.saveChapterList）；鸿蒙侧 OnlineBookParser.parseChapters 内部直接写库
   * （见 service/OnlineBookParser.ets 文件头），所以这里拉完目录就已经落库了。
   * 对「还没入架」的临时书，这等于提前写了一版目录 —— 后续入架时同一 bookUrl 的目录
   * 会被覆盖，不会产生重复行，可以接受。
   */
  private async pullTocFromSource(book: Book): Promise<void> {
    try {
      const parser = AppModule.parserOf(book);
      const chapters: BookChapter[] = await parser.parseChapters(book);
      this.chapterList = chapters;
      if (chapters.length > 0) {
        this.state.hasChapters = true;
      }
    } catch (err) {
      Logger.error('BookInfo pull toc failed: ' + (err as Error).message);
      this.state.tocLoadFailed = true;
      this.message('目录加载失败：' + (err as Error).message);
    }
  }

  /** 上游 syncUiState */
  private syncState(): void {
    const book: Book | null = this.currentBook;
    const next: BookInfoUiState = new BookInfoUiState();
    next.inBookshelf = this.inBookshelf;
    next.hasChapters = this.chapterList.length > 0;
    const totalFromRow: number = book === null ? 0 : book.totalChapterNum;
    next.chapterCount = totalFromRow > 0 ? totalFromRow : this.chapterList.length;
    next.tocLoadFailed = this.state.tocLoadFailed;
    next.localFileMissing = this.localFileMissing;
    next.isTocLoading = this.state.isTocLoading;
    next.isBusy = this.state.isBusy;
    next.deleteAlertEnabled = this.state.deleteAlertEnabled;
    next.deleteOriginal = this.state.deleteOriginal;
    next.sheet = this.state.sheet;
    next.dialog = this.state.dialog;
    next.candidateSourceCount = this.sources.length;
    next.shelfConflict = this.state.shelfConflict;
    next.isResolvingShelfConflict = this.state.isResolvingShelfConflict;
    next.shelfDuplicates = this.shelfDuplicates;
    next.readRecordTotalTime = this.currentReadRecordTotalTime;
    next.readRecordTimelineDays = this.currentReadRecordTimelineDays;
    next.relatedBooks = this.currentRelatedBooks;
    if (book !== null) {
      next.book = BookInfoViewModel.toBookUi(book);
      next.introText = BookInfoViewModel.introToText(book.intro);
      next.groupNames = this.groupNamesOf(book.group);
      next.hasCustomGroup = book.group > 0 && next.groupNames !== null;
      next.bookSourceUi = this.sourceUiOf(book);
    }
    this.state = next;
    this.onChanged();
  }

  private static toBookUi(book: Book): BookInfoBookUi {
    const ui: BookInfoBookUi = new BookInfoBookUi();
    ui.bookUrl = book.bookUrl;
    ui.name = book.name;
    ui.author = book.author;
    ui.origin = book.origin;
    ui.originName = book.originName.length > 0 ? book.originName : book.origin;
    ui.coverPath = book.coverPath.length > 0 ? book.coverPath : null;
    ui.group = book.group;
    ui.isLocal = AppModule.isLocalBook(book);
    ui.type = book.type;
    ui.canUpdate = book.canUpdate;
    ui.disableReadRecord = book.disableReadRecord;
    ui.durChapterTitle = book.durChapterTitle;
    ui.latestChapterTitle = book.latestChapterTitle;
    ui.totalChapterNum = book.totalChapterNum;
    ui.durChapterIndex = book.durChapterIndex;
    ui.durChapterPos = book.durChapterPos;
    ui.remark = book.remark;
    ui.intro = book.intro;
    ui.customTag = book.customTag ?? '';
    ui.splitLongChapter = book.getSplitLongChapter();
    return ui;
  }

  private groupNamesOf(groupBits: number): string | null {
    if (groupBits <= 0) {
      return null;
    }
    const names: string[] = [];
    for (const group of this.groups) {
      if ((groupBits & group.groupId) !== 0) {
        names.push(group.groupName);
      }
    }
    return names.length === 0 ? null : names.join(',');
  }

  private sourceUiOf(book: Book): BookInfoSourceUi | null {
    if (this.bookSource === null) {
      return null;
    }
    const ui: BookInfoSourceUi = new BookInfoSourceUi();
    ui.sourceUrl = this.bookSource.bookSourceUrl;
    ui.hasLogin = this.bookSource.loginUrl !== null && this.bookSource.loginUrl.length > 0;
    ui.hasCustomButton = false;
    return ui;
  }

  /** 上游 BookInfoIntro 的纯文本分支：把 HTML 标签去掉（上游对含 JS 的简介走 WebView） */
  private static introToText(intro: string | null): string {
    if (intro === null || intro.length === 0) {
      return '';
    }
    if (intro.indexOf('<') < 0) {
      return intro;
    }
    let text: string = intro;
    text = text.replace(/<br\s*\/?>/gi, '\n');
    text = text.replace(/<\/(p|div)>/gi, '\n');
    text = text.replace(/<[^>]+>/g, '');
    return text.replace(/\n{3,}/g, '\n\n').trim();
  }

  // ------------------------------------------------------------------ 意图分派

  onIntent(intent: BookInfoIntent): void {
    if (intent.kind === BookInfoIntentKind.DISMISS_SHEET) {
      this.dismissSheet();
      return;
    }
    if (intent.kind === BookInfoIntentKind.DISMISS_DIALOG) {
      this.dismissDialog();
      return;
    }
    if (intent.kind === BookInfoIntentKind.OPEN_KNOWLEDGE) {
      this.openKnowledge();
      return;
    }
    if (intent.kind === BookInfoIntentKind.MENU_ACTION) {
      this.handleMenuAction(intent.action);
      return;
    }
    if (intent.kind === BookInfoIntentKind.READ_CLICK) {
      this.onReadClick();
      return;
    }
    if (intent.kind === BookInfoIntentKind.SHELF_CLICK) {
      this.onShelfClick();
      return;
    }
    if (intent.kind === BookInfoIntentKind.TOC_CLICK) {
      this.onTocClick();
      return;
    }
    if (intent.kind === BookInfoIntentKind.COVER_CLICK) {
      this.setSheet(BookInfoSheetKind.COVER_PICKER);
      return;
    }
    if (intent.kind === BookInfoIntentKind.COVER_LONG_CLICK) {
      this.notPorted('封面大图预览', 'BookInfoScreen.kt:202 的 PhotoPreview 弹窗');
      return;
    }
    if (intent.kind === BookInfoIntentKind.GROUP_CLICK) {
      this.setSheet(BookInfoSheetKind.GROUP_PICKER);
      return;
    }
    if (intent.kind === BookInfoIntentKind.CHANGE_SOURCE_CLICK) {
      this.openSourcePicker();
      return;
    }
    if (intent.kind === BookInfoIntentKind.READ_RECORD_CLICK) {
      // 上游 ReadRecordClick -> setSheet(BookInfoSheet.ReadRecord)（:445）；数据由 observeReadRecordIfNeeded 已在状态里
      if (this.currentReadRecordTimelineDays.length === 0 && this.currentReadRecordTotalTime === 0) {
        this.notPorted('阅读记录', 'ReadRecordRepository + BookInfoReadRecordSheet.kt');
        return;
      }
      this.setSheet(BookInfoSheetKind.READ_RECORD);
      this.syncState();
      return;
    }
    if (intent.kind === BookInfoIntentKind.UPDATE_VARIABLE) {
      this.updateVariableDraft(intent.value);
      return;
    }
    if (intent.kind === BookInfoIntentKind.SAVE_VARIABLE) {
      void this.saveVariableDraft();
      return;
    }
    if (intent.kind === BookInfoIntentKind.SELECT_ARCHIVE_ENTRY) {
      void this.importArchiveBook(intent.archiveUri, intent.entryName, intent.openAfterImport);
      return;
    }
    if (intent.kind === BookInfoIntentKind.RELATED_BOOK_CLICK) {
      if (intent.relatedBook === null) {
        return;
      }
      this.dismissSheet();
      const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.NAVIGATE_TO_BOOK_INFO);
      effect.navName = intent.relatedBook.name;
      effect.navAuthor = intent.relatedBook.author;
      effect.navOrigin = intent.relatedBook.origin;
      effect.navCoverPath = intent.relatedBook.coverUrl === null ? '' : intent.relatedBook.coverUrl as string;
      this.emit(effect);
      return;
    }
    if (intent.kind === BookInfoIntentKind.RELATED_BOOKS_MORE) {
      // 上游 onRelatedBooksMore（:1843-1856）：resolvedUrl 空白直接 return
      if (intent.resolvedUrl.trim().length === 0 || this.bookSource === null) {
        return;
      }
      const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.NAVIGATE_TO_EXPLORE_SHOW);
      effect.navTitle = '';
      effect.sourceUrl = this.bookSource.bookSourceUrl;
      effect.navExploreUrl = intent.resolvedUrl;
      this.emit(effect);
      return;
    }
    if (intent.kind === BookInfoIntentKind.REMARK_CLICK) {
      this.showRemarkDialog();
      return;
    }
    if (intent.kind === BookInfoIntentKind.UPDATE_REMARK) {
      this.saveRemark(intent.remark);
      return;
    }
    if (intent.kind === BookInfoIntentKind.SELECT_GROUP) {
      this.updateGroup(intent.groupId);
      return;
    }
    if (intent.kind === BookInfoIntentKind.SELECT_COVER) {
      this.updateCover(intent.coverUrl);
      return;
    }
    if (intent.kind === BookInfoIntentKind.SHELF_DELETE_CONFIRM) {
      this.deleteBook(intent.deleteOriginal);
      return;
    }
    if (intent.kind === BookInfoIntentKind.DISMISS_SHELF_CONFLICT) {
      this.pendingShelfBook = null;
      this.state.shelfConflict = null;
      this.syncState();
      return;
    }
    if (intent.kind === BookInfoIntentKind.OPEN_SHELF_CONFLICT_BOOK) {
      // 上游 :500-506：先收冲突态再导航，详情页之间会复用同一份冲突状态
      this.pendingShelfBook = null;
      this.state.shelfConflict = null;
      this.syncState();
      this.emitBookInfoNavigation(intent.summary);
      return;
    }

    if (intent.kind === BookInfoIntentKind.REPLACE_WITH_SOURCE) {
      this.replaceWithSource(intent);
      return;
    }
    if (intent.kind === BookInfoIntentKind.ADD_SOURCE_AS_NEW_BOOK) {
      this.addSourceAsNewBook(intent);
      return;
    }
    if (intent.kind === BookInfoIntentKind.REFRESH_BOOK) {
      this.refreshBook();
      return;
    }
    if (intent.kind === BookInfoIntentKind.AUTHOR_CLICK) {
      this.notPorted('作者点击（书源 callBackJs）', 'BookInfoViewModel.kt:1634 onAuthorClick');
      return;
    }
    if (intent.kind === BookInfoIntentKind.BOOK_NAME_CLICK) {
      this.notPorted('书名点击（书源 callBackJs）', 'BookInfoViewModel.kt:1646 onBookNameClick');
      return;
    }
    if (intent.kind === BookInfoIntentKind.ORIGIN_CLICK) {
      this.notPorted('书源点击（书源 callBackJs）', 'BookInfoViewModel.kt onOriginClick');
      return;
    }
    if (intent.kind === BookInfoIntentKind.OPEN_SHELF_DUPLICATE) {
      this.emitBookInfoNavigation(intent.summary);
      return;
    }
    if (intent.kind === BookInfoIntentKind.COEXIST_WITH_SHELF_CONFLICT) {
      this.resolveShelfConflict(intent.existingBookUrl, intent.options, true).catch((err: Error) => {
        Logger.error('BookInfo resolveShelfConflict failed: ' + err.message);
      });
      return;
    }
    if (intent.kind === BookInfoIntentKind.MIGRATE_SHELF_CONFLICT) {
      this.resolveShelfConflict(intent.existingBookUrl, intent.options, false).catch((err: Error) => {
        Logger.error('BookInfo resolveShelfConflict failed: ' + err.message);
      });
      return;
    }
  }

  /**
   * 打开一个 Sheet。
   *
   * 注意 SHELF_DELETE 的冲突态前置（上游 onShelfClick :1412-1419 与 shelfDuplicates 语义 :975-982）：
   * 本书未入架且 shelfDuplicates 非空 → 立即置 shelfConflict（等价上游 addToBookshelf 命中冲突的后果），
   * 因此这时打开删除 Sheet 就等于点「加入书架」——先摊冲突 Sheet，让用户选共存或迁移。
   * 本书已入架且 shelfDuplicates 非空 → 正常摊删除 Sheet，副本列表由 state.shelfDuplicates 供（视图接线归 #112 §4）。
   */
  private setSheet(kind: BookInfoSheetKind): void {
    if (kind === BookInfoSheetKind.SHELF_DELETE) {
      const book: Book | null = this.currentBook;
      if (book !== null && !this.inBookshelf && this.shelfDuplicates.length > 0) {
        this.pendingShelfBook = book;
        this.state.shelfConflict = this.buildConflict(book);
        this.state.isResolvingShelfConflict = false;
        this.syncState();
        return;
      }
    }
    this.state.sheet = kind;
  }

  private dismissSheet(): void {
    this.state.sheet = BookInfoSheetKind.NONE;
  }

  private dismissDialog(): void {
    this.state.dialog = BookInfoDialogKind.NONE;
  }

  // ------------------------------------------------------------------ 点击动作

  /** 上游 onReadClick：直接进阅读页（网页书文件的 WebFiles 面板未移植） */
  private onReadClick(): void {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    // 源文件缺失时进阅读页只会得到空正文（chapters 也没有）：在入口拦住并说清原因
    if (this.localFileMissing) {
      this.message(BookInfoViewModel.LOCAL_FILE_MISSING_HINT);
      return;
    }
    const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.OPEN_READER);
    effect.bookUrl = book.bookUrl;
    effect.inBookshelf = this.inBookshelf;
    effect.chapterChanged = false;
    this.emit(effect);
  }

  /**
   * 上游 onShelfClick：已入架 → 删除 Sheet（关掉「删除前提醒」则直接删）；
   * 未入架 → 加入书架。
   */
  private onShelfClick(): void {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    if (this.inBookshelf) {
      if (this.state.deleteAlertEnabled) {
        this.setSheet(BookInfoSheetKind.SHELF_DELETE);
      } else {
        this.deleteBook(this.state.deleteOriginal);
      }
      return;
    }
    // 上游 :1425-1427 else addToBookshelf()；shelfDuplicates 判定与 FindBookshelfConflictUseCase 同一用例，
    // 因此未入架且有疑似副本时，add 的第一步就会命中冲突 → 这里先落冲突态（addToBookshelf 内同样兜底）。
    if (this.shelfDuplicates.length > 0) {
      this.pendingShelfBook = book;
      this.state.shelfConflict = this.buildConflict(book);
      this.state.isResolvingShelfConflict = false;
      this.syncState();
      return;
    }
    this.addToBookshelf();
  }

  /**
   * 上游 onTocClick：目录为空不给进；未入架时先入架再开目录。
   * 2026-12-13 集成波：目录入口统一为 ui/common/TocSheet 底栏，OPEN_TOC effect 不再路由目录页，
   * 改由宿主（BookInfoDetailHost）就地拉起底栏（数据 = chapterList）。
   */
  private onTocClick(): void {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    if (this.localFileMissing) {
      this.message(BookInfoViewModel.LOCAL_FILE_MISSING_HINT);
      return;
    }
    if (this.chapterList.length === 0) {
      this.message('目录为空，暂时不能打开');
      return;
    }
    if (!this.inBookshelf) {
      this.addToBookshelf(() => {
        const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.OPEN_TOC);
        effect.bookUrl = book.bookUrl;
        this.emit(effect);
      });
      return;
    }
    const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.OPEN_TOC);
    effect.bookUrl = book.bookUrl;
    this.emit(effect);
  }

  /**
   * 上游 addToBookshelf（BookInfoViewModel.kt:926-963）：入架前先查重（同名同作者在架允许共存），
   * 命中冲突不落库，把 BookshelfConflict 交给 Sheet 让用户选共存还是迁移。
   */
  private async addToBookshelf(after?: () => void): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    if (this.inBookshelf) {
      this.message('已经在书架里了');
      return;
    }
    this.state.isBusy = true;
    try {
      const conflict: BookshelfConflict | null = await this.findBookshelfConflictUseCase.execute(book);
      if (conflict !== null) {
        // 上游 :944-954：命中冲突 → 记 pendingShelfBook + 置 shelfConflict，不 insert
        this.pendingShelfBook = book;
        this.state.shelfConflict = conflict;
        this.state.isResolvingShelfConflict = false;
        return;
      }
      const shelfBook: Book = await this.prepareBookForShelf(book);
      await AppModule.books.insert(shelfBook);
      if (this.chapterList.length > 0) {
        await AppModule.chapters.insert(shelfBook.bookUrl, this.chapterList);
      }
      this.currentBook = shelfBook;
      this.inBookshelf = true;
      this.callBackAddBookShelf(shelfBook);
      MainNavigator.requestShelfRefresh(); // #279：详情页加书成功点即时广播书架重载
      this.message('已加入书架');
      this.invalidateShelfDuplicates();
      await this.refreshShelfDuplicates(shelfBook);
      if (after !== undefined) {
        after();
      }
    } catch (err) {
      Logger.error('BookInfo addToBookshelf failed: ' + (err as Error).message);
      this.message('加入书架失败');
    } finally {
      this.state.isBusy = false;
      this.syncState();
    }
  }

  /** 上游 delBook（BookInfoViewModel.kt:1104-1116）：本地书先删原件（deleteOriginal=true 连源文件），再删行+目录。 */
  private async deleteBook(deleteOriginal: boolean): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    this.state.deleteOriginal = deleteOriginal;
    this.state.isBusy = true;
    try {
      this.inBookshelf = false;
      this.invalidateShelfDuplicates();
      if (Book.isLocal(book)) {
        const platform: ImportPlatform = new ImportPlatform(AppModule.context, AppDatabase.getStore());
        const localBook: LocalBook = platform.createLocalBook();
        localBook.deleteBook(book, deleteOriginal);
      }
      await AppModule.books.delete(book.bookUrl);
      await AppModule.chapters.delByBook(book.bookUrl);
      this.message('已从书架删除');
      this.emit(BookInfoEffect.of(BookInfoEffectKind.FINISH));
    } catch (err) {
      Logger.error('BookInfo deleteBook failed: ' + (err as Error).message);
      this.message('删除失败');
    } finally {
      this.state.isBusy = false;
      this.dismissSheet();
      this.syncState();
    }
  }

  // ------------------------------------------------------------------ 书架冲突

  /** 上游 prepareBookForShelf（:966-971）：去 notShelf 标记 + 排序值落到书架最前。 */
  private async prepareBookForShelf(book: Book): Promise<Book> {
    const shelfBook: Book = Book.copyOf(book);
    if ((shelfBook.type & BookType.notShelf) !== 0) {
      shelfBook.type = shelfBook.type & ~BookType.notShelf;
    }
    if (shelfBook.order === 0) {
      shelfBook.order = (await bookshelfMinOrder()) - 1;
    }
    shelfBook.addTime = shelfBook.addTime > 0 ? shelfBook.addTime : Date.now();
    shelfBook.lastCheckTime = Date.now();
    return shelfBook;
  }

  /** 上游 SourceCallBack.callBackBook(ADD_BOOK_SHELF, bookSource, book)（:949）。 */
  private callBackAddBookShelf(book: Book): void {
    try {
      SourceCallBack.callBackBook(SourceCallBack.ADD_BOOK_SHELF, this.bookSource, book, null);
    } catch (err) {
      Logger.error('BookInfo callBackBook failed: ' + (err as Error).message);
    }
  }

  /**
   * 上游 resolveShelfConflict（BookInfoViewModel.kt:1024-1070）：共存/迁移后清冲突态并按结果同步详情页。
   * 目录优先用详情页已加载的，避免再发一次请求；失败文案与上游 :1063-1069 对应（目录失败单独一句）。
   */
  private async resolveShelfConflict(existingBookUrl: string,
    options: ChangeSourceMigrationOptions | null, coexist: boolean): Promise<void> {
    const book: Book | null = this.pendingShelfBook;
    if (book === null || options === null) {
      return;
    }
    const chapters: BookChapter[] | null = this.chapterList.length > 0 ? this.chapterList : null;
    this.state.isResolvingShelfConflict = true;
    this.syncState();
    try {
      const resolved: Book = coexist
        ? await resolveBookshelfConflictUseCase().coexist(existingBookUrl, book, options, chapters)
        : await resolveBookshelfConflictUseCase().migrate(existingBookUrl, book, options, chapters);
      this.callBackAddBookShelf(resolved);
      MainNavigator.requestShelfRefresh(); // #279：冲突解决入架（共存/迁移）成功点即时广播书架重载
      if (chapters !== null) {
        this.chapterList = chapters;
      }
      this.pendingShelfBook = null;
      this.state.shelfConflict = null;
      this.state.isResolvingShelfConflict = false;
      this.currentBook = resolved;
      this.inBookshelf = true;
      this.invalidateShelfDuplicates();
      await this.refreshShelfDuplicates(resolved);
      this.message(coexist ? '已作为另一本加入书架' : '已迁移到新的书源');
    } catch (err) {
      const error: Error = err as Error;
      Logger.error('BookInfo resolveShelfConflict failed: ' + error.message);
      this.pendingShelfBook = null;
      this.state.shelfConflict = null;
      this.state.isResolvingShelfConflict = false;
      this.message(error.name === 'BookTocUnavailableException'
        ? '获取目录失败，已取消迁移，请重试'
        : '处理失败，请重试');
    } finally {
      this.syncState();
    }
  }

  /**
   * 上游 refreshShelfDuplicates（:994-1003）：按 BookMatchKey 重算疑似副本；身份没变不重查。
   * 判定复用入架查重的同一个用例（FindBookshelfConflictUseCase，按 bookUrl 排除自身）。
   */
  private async refreshShelfDuplicates(book: Book): Promise<void> {
    const identity: string = BookMatchKey.of(book.name) + '|' + BookMatchKey.of(book.author);
    if (identity === this.shelfDuplicateIdentity) {
      return;
    }
    this.shelfDuplicateIdentity = identity;
    try {
      const conflict: BookshelfConflict | null = await this.findBookshelfConflictUseCase.execute(book);
      const copies: ConflictBookSummary[] = conflict === null ? [] : conflict.candidates;
      if (identity === this.shelfDuplicateIdentity) {
        this.shelfDuplicates = copies;
        this.syncState();
      }
    } catch (err) {
      Logger.error('BookInfo refreshShelfDuplicates failed: ' + (err as Error).message);
    }
  }

  /** 上游 invalidateShelfDuplicates（:1012-1014）：书架内容被本页动作改动后，之前的统计结论作废。 */
  private invalidateShelfDuplicates(): void {
    this.shelfDuplicateIdentity = null;
    this.shelfDuplicates = [];
  }

  /** 上游 openShelfDuplicate（:1430-1441）：先收起 Sheet 再导航到另一副本的详情页。 */
  private openShelfDuplicate(summary: ConflictBookSummary): void {
    this.emitBookInfoNavigation(summary);
  }

  /** 上游 updateGroup：改分组；未入架且选了自定义分组则顺带入架 */
  private async updateGroup(groupId: number): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    this.dismissSheet();
    book.group = groupId;
    this.syncState();
    if (this.inBookshelf) {
      try {
        await AppModule.books.update(book);
        this.message('已更新分组');
      } catch (err) {
        Logger.error('BookInfo updateGroup failed: ' + (err as Error).message);
        this.message('分组保存失败');
      }
    } else if (groupId > 0) {
      await this.addToBookshelf();
    }
  }

  /** 上游 updateCover：写自定义封面；已入架才落库 */
  private async updateCover(coverUrl: string): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    book.customCoverUrl = coverUrl.length > 0 ? coverUrl : null;
    this.syncState();
    if (this.inBookshelf) {
      try {
        await AppModule.books.update(book);
      } catch (err) {
        Logger.error('BookInfo updateCover failed: ' + (err as Error).message);
        this.message('封面保存失败');
      }
    }
  }

  private showRemarkDialog(): void {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    this.state.dialog = BookInfoDialogKind.EDIT_REMARK;
    // 备注初值直接读 state.book.remark（上游是 EditRemark(remark) 载荷，这里等价）
    const ui: BookInfoBookUi | null = this.state.book;
    if (ui !== null) {
      ui.remark = book.remark;
    }
  }

  /** 上游 saveRemark */
  private async saveRemark(remark: string): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    this.dismissDialog();
    book.remark = remark.trim().length === 0 ? null : remark.trim();
    this.syncState();
    if (this.inBookshelf) {
      try {
        await AppModule.books.update(book);
        this.message('已保存');
      } catch (err) {
        Logger.error('BookInfo saveRemark failed: ' + (err as Error).message);
        this.message('保存失败');
      }
    }
  }

  // ------------------------------------------------------------------ 菜单

  /** 上游 handleMenuAction */
  private async handleMenuAction(action: number): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    if (action === BookInfoMenuAction.EDIT) {
      const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.OPEN_BOOK_INFO_EDIT);
      effect.bookUrl = book.bookUrl;
      this.emit(effect);
      return;
    }
    if (action === BookInfoMenuAction.REFRESH) {
      await this.refreshBook();
      return;
    }
    if (action === BookInfoMenuAction.SHARE) {
      // 上游经 SourceCallBack 走「分享」回调；鸿蒙侧没有分享 Intent 收口，先复制书目信息
      const shared: string = book.name + ' · ' + book.author + '\n' + book.bookUrl;
      const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.COPY_TEXT);
      effect.text = shared;
      this.emit(effect);
      this.message('书目信息已复制（分享面板未移植）');
      return;
    }
    if (action === BookInfoMenuAction.COPY_BOOK_URL) {
      const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.COPY_TEXT);
      effect.text = book.bookUrl;
      this.emit(effect);
      return;
    }
    if (action === BookInfoMenuAction.COPY_TOC_URL) {
      const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.COPY_TEXT);
      effect.text = book.tocUrl;
      this.emit(effect);
      return;
    }
    if (action === BookInfoMenuAction.TOGGLE_CAN_UPDATE) {
      book.canUpdate = !book.canUpdate;
      this.syncState();
      if (this.inBookshelf) {
        await this.persistBook(book);
      }
      this.message(book.canUpdate ? '已允许更新目录' : '已禁止更新目录');
      return;
    }
    if (action === BookInfoMenuAction.TOGGLE_DELETE_ALERT) {
      this.state.deleteAlertEnabled = !this.state.deleteAlertEnabled;
      this.message(this.state.deleteAlertEnabled ? '删除前会提醒' : '删除前不再提醒');
      return;
    }
    if (action === BookInfoMenuAction.CLEAR_CACHE) {
      try {
        await this.clearBookCacheUseCase.execute(book.bookUrl);
        this.message('成功清理缓存');
      } catch (err) {
        Logger.error('BookInfo clearCache failed: ' + (err as Error).message);
        this.message('清理缓存出错\n' + (err as Error).message);
      }
      return;
    }
    if (action === BookInfoMenuAction.LOGIN) {
      if (this.bookSource === null) {
        this.message('本地书没有书源可登录');
        return;
      }
      const effect: BookInfoEffect = BookInfoEffect.of(BookInfoEffectKind.OPEN_SOURCE_LOGIN);
      effect.sourceUrl = this.bookSource.bookSourceUrl;
      this.emit(effect);
      return;
    }
    if (action === BookInfoMenuAction.READ_RECORD) {
      // 上游 MenuAction.ReadRecord -> setSheet(BookInfoSheet.ReadRecord)（:1590）
      if (this.currentReadRecordTimelineDays.length === 0 && this.currentReadRecordTotalTime === 0) {
        this.notPorted('阅读记录', 'ReadRecordRepository + BookInfoReadRecordSheet.kt');
        return;
      }
      this.setSheet(BookInfoSheetKind.READ_RECORD);
      this.syncState();
      return;
    }
    if (action === BookInfoMenuAction.TOGGLE_READ_RECORD_DISABLED) {
      book.disableReadRecord = !book.disableReadRecord;
      this.syncState();
      if (this.inBookshelf) {
        await this.persistBook(book);
      }
      this.message(book.disableReadRecord ? '已关闭阅读记录' : '已开启阅读记录');
      return;
    }
    if (action === BookInfoMenuAction.TOGGLE_SPLIT_LONG_CHAPTER) {
      // 上游 toggleSplitLongChapter（BookInfoViewModel.kt:691-700）：仅本地+文本位；翻 config 后重载目录（canReName=false）
      if (!Book.isLocal(book) || (book.type & BookType.text) === 0) {
        return;
      }
      book.setSplitLongChapter(!book.getSplitLongChapter());
      this.state.isTocLoading = true;
      this.syncState();
      await this.parseLocalChapters(book, false);
      this.state.isTocLoading = false;
      this.syncState();
      if (!book.getSplitLongChapter()) {
        this.message('正文长度过长时，加载正文可能会花费更多时间');
      }
      return;
    }
    if (action === BookInfoMenuAction.TOP) {
      // 上游 topBook()：把 order 顶到最前，让书架按自定义顺序把它排第一
      let minOrder: number = 0;
      for (const group of this.groups) {
        if (group.order < minOrder) {
          minOrder = group.order;
        }
      }
      book.order = minOrder - 1;
      this.syncState();
      if (this.inBookshelf) {
        await this.persistBook(book);
        this.message('已置顶');
      } else {
        this.message('未加入书架，无法置顶');
      }
      return;
    }
    if (action === BookInfoMenuAction.CUSTOM_BUTTON) {
      this.notPorted('书源自定义按钮', 'SourceCallBack.CLICK_CUSTOM_BUTTON');
      return;
    }
    if (action === BookInfoMenuAction.UPLOAD) {
      this.notPorted('上传到 WebDAV', 'RemoteBookRepository');
      return;
    }
    if (action === BookInfoMenuAction.SYNC_REMOTE) {
      this.notPorted('从 WebDAV 同步', 'RemoteBookRepository');
      return;
    }
    if (action === BookInfoMenuAction.SET_SOURCE_VARIABLE) {
      // 上游 handleMenuAction -> requestSourceVariableSheet（:707）
      this.requestSourceVariableSheet();
      return;
    }
    if (action === BookInfoMenuAction.SET_BOOK_VARIABLE) {
      // 上游 handleMenuAction -> requestBookVariableSheet（:727）
      this.requestBookVariableSheet();
      return;
    }
    if (action === BookInfoMenuAction.SHOW_LOG) {
      this.notPorted('应用日志', 'constant/AppLog + AppLogSheet');
      return;
    }
    if (action === BookInfoMenuAction.TOGGLE_PRIVATE) {
      this.notPorted('私密标记', 'PrivateAccessGateway');
      return;
    }
  }

  // ------------------------------------------------------------------ 阅读记录（A1，上游 :1750-1786）

  /**
   * 上游 observeReadRecordIfNeeded(book)（:1750-1777）：按副本维度观察总时长与按天时间线。
   * 上游用 Flow combine + collectLatest；本端仓库是 Promise 面，取数后直接写状态。
   * 身份键 name|||author|||bookUrl 与上游逐字一致：同一本书重复调用不重复取数。
   */
  private observeReadRecordIfNeeded(book: Book | null): void {
    if (book === null) {
      this.clearReadRecordObserve();
      return;
    }
    // 阅读统计按书籍副本统计：书架允许同名作者作品共存，不能让一个副本继承另一个副本的时长。
    const key: string = book.name + '|||' + book.author + '|||' + book.bookUrl;
    if (this.observingReadRecordKey === key && this.readRecordObserveActive) {
      return;
    }
    this.observingReadRecordKey = key;
    this.readRecordObserveActive = true;
    const repo: ReadRecordRepository = this.readRecordRepository;
    Promise.all([
      repo.getBookCopyReadTime(book.bookUrl, book.name, book.author),
      repo.getBookCopyTimelineDays(book.bookUrl, book.name, book.author),
    ]).then((result: [number, ReadRecordTimelineDay[]]) => {
      if (this.observingReadRecordKey !== key) {
        return; // 观察已被换书打断（上游 collectLatest 的取消语义）
      }
      this.currentReadRecordTotalTime = result[0];
      this.currentReadRecordTimelineDays = result[1];
      this.syncState();
    }).catch((err: Error) => {
      Logger.error('BookInfo observeReadRecord failed: ' + err.message);
      this.readRecordObserveActive = false;
    });
  }

  /** 上游 clearReadRecordObserve（:1779-1785）：取消观察并清零。 */
  private clearReadRecordObserve(): void {
    this.readRecordObserveActive = false;
    this.observingReadRecordKey = null;
    this.currentReadRecordTotalTime = 0;
    this.currentReadRecordTimelineDays = [];
  }

  // ------------------------------------------------------------------ 作者其它作品（A10，上游 :1990-2080）

  /** 上游 scheduleRelatedBooksLoad（:1990-1996）：350ms 防抖后装载，换书时取消旧任务。 */
  private scheduleRelatedBooksLoad(book: Book | null): void {
    if (book === null) {
      return;
    }
    this.cancelRelatedBooksLoad();
    const bookUrl: string = book.bookUrl;
    this.relatedBooksTimer = setTimeout((): void => {
      this.relatedBooksTimer = -1;
      void this.loadAuthorOtherWorks(bookUrl);
    }, 350);
  }

  /** 上游 relatedBooksLoadJob?.cancel() 的定时器面替代。 */
  private cancelRelatedBooksLoad(): void {
    if (this.relatedBooksTimer !== -1) {
      clearTimeout(this.relatedBooksTimer);
      this.relatedBooksTimer = -1;
    }
    this.currentRelatedBooks = [];
  }

  private isCurrentBook(bookUrl: string): boolean {
    const book: Book | null = this.currentBook;
    return book !== null && book.bookUrl === bookUrl;
  }

  /** 上游 normalizeAuthorName（:2053-2055）：AppPattern.authorRegex 去前缀后 trim。 */
  private normalizeAuthorName(author: string): string {
    return author.replace(BookInfoViewModel.AUTHOR_REGEX, '').trim();
  }

  /**
   * 关联书籍的作者搜索兜底（上游 loadAuthorOtherWorks :2057-2079）：
   * 用当前书源以作者名搜索第一页，保留归一化后作者一致、排除当前书的结果。
   * 失败时静默为空，不影响页面其他内容。
   */
  private async loadAuthorOtherWorks(bookUrl: string): Promise<void> {
    const book: Book | null = this.currentBook;
    const source: BookSource | null = this.bookSource;
    if (!this.isCurrentBook(bookUrl) || book === null || source === null) {
      return;
    }
    try {
      const theme: ThemeSettings = await AppModule.themeSettingsRepository.currentSettings();
      const author: string = this.normalizeAuthorName(book.author);
      if (author.length === 0) {
        return;
      }
      let filtered: SearchBookEntity[] = [];
      if (theme.bookInfoAuthorSearchFallback
        && (source.ruleBookInfo === null || source.ruleBookInfo.relatedBooks === null
          || source.ruleBookInfo.relatedBooks.trim().length === 0)) {
        const books: SearchBookEntity[] = await WebBook.searchBookAwait(source, author, 1,
          (_name: string, itemAuthor: string, _kind: string | null): boolean =>
            this.normalizeAuthorName(itemAuthor) === author);
        const currentName: string = book.name.trim();
        const seen: Set<string> = new Set<string>();
        for (const item of books) {
          // 上游 .map { it.apply { releaseHtmlData() } }：本端 SearchBook 无该字段，语义保持（缓存字段本端未搬）
          if (item.bookUrl === book.bookUrl || item.name.trim() === currentName) {
            continue;
          }
          // 上游 distinctBy { bookUrl.ifBlank { name-author-origin } }
          const dedupeKey: string = item.bookUrl.length > 0
            ? item.bookUrl
            : item.name + '-' + item.author + '-' + item.origin;
          if (seen.has(dedupeKey)) {
            continue;
          }
          seen.add(dedupeKey);
          filtered.push(item);
        }
      }
      if (!this.isCurrentBook(bookUrl)) {
        return;
      }
      const result: RelatedBooksUi[] = [];
      if (filtered.length > 0) {
        const ui: RelatedBooksUi = new RelatedBooksUi();
        ui.key = BookInfoViewModel.AUTHOR_OTHER_WORKS_KEY;
        ui.title = '作者其它作品';
        ui.url = '';
        ui.resolvedUrl = '';
        ui.books = filtered;
        result.push(ui);
      }
      this.currentRelatedBooks = result;
      this.syncState();
    } catch (err) {
      Logger.error('BookInfo loadAuthorOtherWorks failed: ' + (err as Error).message);
      if (this.isCurrentBook(bookUrl)) {
        this.currentRelatedBooks = [];
        this.syncState();
      }
    }
  }

  // ------------------------------------------------------------------ 压缩包条目导入（A6，上游 :1465-1530/:1668-1748）

  /**
   * 上游 handleWebFileSelection 的压缩包分支（:1499-1530）：
   * entries==1 直接导入，>1 摊 ARCHIVE_ENTRIES Sheet（载荷含 uri/entries/openAfterImport）。
   * 仅 WebFile.isSupportDecompress 路径——由 UI 传 archiveUri 进来（picker 归 UI）。
   */
  async importArchive(uri: string, openAfterImport: boolean): Promise<void> {
    const platform: ImportPlatform = new ImportPlatform(AppModule.context, AppDatabase.getStore());
    try {
      const fileDoc: FileDoc = FileDoc.fromUri(uri, false);
      const archiveService: ImportArchiveService = new ImportArchiveService(AppModule.context.cacheDir + '/import-archive');
      await archiveService.prepare(fileDoc);
      const names: string[] = archiveService.getArchiveFilesName(fileDoc,
        (name: string): boolean => matchesRegex(AppPattern.bookFileRegex, name));
      if (names.length === 1) {
        await this.importArchiveBook(uri, names[0], openAfterImport);
      } else {
        const state: ArchiveEntriesState = new ArchiveEntriesState();
        state.archiveUri = uri;
        state.entries = names;
        state.openAfterImport = openAfterImport;
        const sheet: BookInfoSheet = new BookInfoSheet();
        sheet.kind = BookInfoSheetKind.ARCHIVE_ENTRIES;
        sheet.archive = state;
        this.showSheetObject(sheet);
        this.syncState();
      }
    } catch (err) {
      this.message('getArchiveEntriesName Error:\n' + (err as Error).message);
    }
  }

  /** 上游 importArchiveBook（:1681-1701）：解压条目 → importArchiveFile → changeToLocalBook 等价。 */
  async importArchiveBook(archiveFileUri: string, archiveEntryName: string, openAfterImport: boolean): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    try {
      const platform: ImportPlatform = new ImportPlatform(AppModule.context, AppDatabase.getStore());
      const localBook: LocalBook = platform.createLocalBook();
      const suffix: string = archiveEntryName.substring(archiveEntryName.lastIndexOf('.') + 1);
      const imported: Book[] = localBook.importArchiveFile(archiveFileUri,
        book.name + ' 作者：' + book.getRealAuthor() + '.' + suffix,
        (name: string): boolean => name.includes(archiveEntryName));
      const first: Book | null = imported.length > 0 ? imported[0] : null;
      if (first === null) {
        this.message('importArchiveBook Error:\nCannot find supported files in archive');
        return;
      }
      this.changeToLocalBook(first);
      if (openAfterImport) {
        this.onReadClick();
      }
    } catch (err) {
      this.message('importArchiveBook Error:\n' + (err as Error).message);
    }
  }

  /** 上游 changeToLocalBook（:1738-1748）：mergeBook + inBookshelf/isTocLoading/loadChapter。 */
  private changeToLocalBook(localBook: Book): Book {
    const current: Book | null = this.currentBook;
    if (current !== null) {
      const platform: ImportPlatform = new ImportPlatform(AppModule.context, AppDatabase.getStore());
      const merged: Book = platform.createLocalBook().mergeBook(localBook, current);
      this.currentBook = merged;
    } else {
      this.currentBook = localBook;
    }
    this.inBookshelf = true;
    this.state.isTocLoading = true;
    this.syncState();
    void this.loadChapters().then((): void => {
      this.state.isTocLoading = false;
      this.syncState();
    });
    return this.currentBook as Book;
  }

  /** Sheet 载荷形态的内部入口（setSheet 只收 kind；带载荷的走这里）。 */
  private showSheetObject(sheet: BookInfoSheet): void {
    this.state.sheet = sheet.kind;
    this.pendingSheet = sheet;
  }

  // ------------------------------------------------------------------ 变量编辑（A2，上游 :707-773）

  /** 上游 requestSourceVariableSheet（:707-726）：书源不存在 → showMessage。 */
  private requestSourceVariableSheet(): void {
    const source: BookSource | null = this.bookSource;
    if (source === null) {
      this.message('书源不存在');
      return;
    }
    const editor: VariableEditorUiState = new VariableEditorUiState();
    editor.title = '设置源变量';
    editor.key = source.getKey();
    editor.value = source.getVariable();
    editor.comment = source.getDisplayVariableComment('源变量可在js中通过source.getVariable()获取');
    const sheet: BookInfoSheet = new BookInfoSheet();
    sheet.kind = BookInfoSheetKind.VARIABLE;
    sheet.editor = editor;
    this.showSheetObject(sheet);
    this.syncState();
  }

  /** 上游 requestBookVariableSheet（:727-748）：draft 初值 = book.getCustomVariable()。 */
  private requestBookVariableSheet(): void {
    const source: BookSource | null = this.bookSource;
    const book: Book | null = this.currentBook;
    if (source === null || book === null) {
      this.message('书源不存在');
      return;
    }
    const editor: VariableEditorUiState = new VariableEditorUiState();
    editor.title = '设置书籍变量';
    editor.key = book.bookUrl;
    editor.value = book.getCustomVariable();
    editor.comment = source.getDisplayVariableComment('书籍变量可在js中通过book.getVariable("custom")获取');
    const sheet: BookInfoSheet = new BookInfoSheet();
    sheet.kind = BookInfoSheetKind.VARIABLE;
    sheet.editor = editor;
    this.showSheetObject(sheet);
    this.syncState();
  }

  /** 上游 setVariable（:750-760）：按 key 分流——源 key 走 setVariable，书 key 走 putCustomVariable + 在架落库。 */
  private async setVariable(key: string, variable: string | null): Promise<void> {
    const source: BookSource | null = this.bookSource;
    const book: Book | null = this.currentBook;
    if (source !== null && source.getKey() === key) {
      source.setVariable(variable);
      return;
    }
    if (book !== null && book.bookUrl === key) {
      book.putCustomVariable(variable);
      if (this.inBookshelf) {
        await this.persistBook(book);
      }
    }
  }

  /** 上游 updateVariableDraft（:762-769）：draft 更新写回 pendingSheet.editor.value。 */
  private updateVariableDraft(value: string): void {
    const pending: BookInfoSheet | null = this.pendingSheet;
    if (pending === null || pending.kind !== BookInfoSheetKind.VARIABLE || pending.editor === null) {
      return;
    }
    pending.editor.value = value;
  }

  /** 上游 saveVariableDraft（:771-774）：按 editor.key 保存后关 Sheet。 */
  private async saveVariableDraft(): Promise<void> {
    const pending: BookInfoSheet | null = this.pendingSheet;
    if (pending === null || pending.kind !== BookInfoSheetKind.VARIABLE || pending.editor === null) {
      return;
    }
    const editor: VariableEditorUiState = pending.editor;
    await this.setVariable(editor.key, editor.value);
    this.dismissSheet();
    this.syncState();
  }

  private async persistBook(book: Book): Promise<void> {
    try {
      await AppModule.books.update(book);
    } catch (err) {
      Logger.error('BookInfo persistBook failed: ' + (err as Error).message);
      this.message('保存失败');
    }
  }

  // ------------------------------------------------------------------ 刷新

  /**
   * 上游 refreshCurrentBook + loadBookInfo：重新解析详情（书名/作者/简介/分类/封面/最新章节），
   * 再重拉目录。本地书只重解析目录。
   */
  async refreshBook(): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    if (AppModule.isLocalBook(book)) {
      await this.reparseLocalToc(book);
      return;
    }
    this.state.isBusy = true;
    this.state.isTocLoading = true;
    this.syncState();
    const scheduler: SourceScheduler = new SourceScheduler();
    try {
      const source: BookSource | null = this.bookSource;
      if (source === null) {
        this.message('找不到对应的书源，无法刷新');
        return;
      }
      const probe: SearchBook = new SearchBook();
      probe.bookUrl = book.bookUrl;
      probe.name = book.name;
      probe.author = book.author;
      probe.origin = source.bookSourceUrl;
      probe.originName = source.bookSourceName;
      const info: BookInfo = await scheduler.bookInfo(source, probe);
      if (info.name.length > 0) {
        book.name = info.name;
      }
      if (info.author.length > 0) {
        book.author = info.author;
      }
      if (info.intro.length > 0) {
        book.intro = info.intro;
        book.listIntro = info.intro;
      }
      if (info.kind.length > 0) {
        book.kind = info.kind;
      }
      if (info.coverUrl.length > 0) {
        book.coverUrl = info.coverUrl;
      }
      if (info.wordCount.length > 0) {
        book.wordCount = info.wordCount;
      }
      if (info.lastChapter.length > 0) {
        book.latestChapterTitle = info.lastChapter;
      }
      if (info.tocUrl.length > 0) {
        book.tocUrl = info.tocUrl;
      }
      book.lastCheckTime = Date.now();
      if (this.inBookshelf) {
        await AppModule.books.update(book);
      }
      const chapters: BookChapter[] = await scheduler.toc(source, info);
      this.chapterList = chapters;
      book.totalChapterNum = chapters.length;
      if (chapters.length > 0) {
        book.latestChapterTitle = chapters[chapters.length - 1].title;
        if (book.durChapterIndex >= chapters.length) {
          book.durChapterIndex = 0;
          book.durChapterTitle = chapters[0].title;
        }
      }
      if (this.inBookshelf) {
        await AppModule.chapters.insert(book.bookUrl, chapters);
        await AppModule.books.update(book);
      }
      this.message('已刷新：' + chapters.length.toString() + ' 章');
    } catch (err) {
      Logger.error('BookInfo refreshBook failed: ' + (err as Error).message);
      this.message('刷新失败：' + (err as Error).message);
    } finally {
      this.state.isBusy = false;
      this.state.isTocLoading = false;
      // 拉目录失败时目录卡必须显式呈现失败（不能恒空壳）：无章节 = tocLoadFailed
      this.state.tocLoadFailed = this.chapterList.length === 0;
      this.syncState();
    }
  }

  /** 本地书刷新：重解析分章（用户主动点「刷新目录」，要给 toast 反馈） */
  private async reparseLocalToc(book: Book): Promise<void> {
    this.state.isTocLoading = true;
    this.syncState();
    await this.parseLocalChapters(book, true);
  }

  /**
   * 本地书目录解析（上游 upBook → loadChapter 的本地分支：LocalBook.getChapterList + 落库）。
   *
   * 数据源是 filesDir/books 下的书籍文件，不是书源。所以先问文件在不在：
   *   - 读不到 → 不解析、不伪造目录，把 localFileMissing 置真（备份恢复后的常态）；
   *   - 在 → 解析并落库（chapters + 书籍行的 totalChapterNum / latestChapterTitle）。
   *
   * notify=false 用于打开详情页时的自动补解析（上游同样静默，失败只置 tocLoadFailed）；
   * notify=true 用于用户主动刷新，给 toast。
   */
  private async parseLocalChapters(book: Book, notify: boolean): Promise<void> {
    if (LocalBookSource.kindOf(book) === LocalSourceKind.MISSING) {
      this.localFileMissing = true;
      this.chapterList = [];
      this.state.hasChapters = false;
      this.state.tocLoadFailed = true;
      if (notify) {
        this.message(BookInfoViewModel.LOCAL_FILE_MISSING_HINT);
      }
      return;
    }
    this.localFileMissing = false;
    if (notify) {
      this.state.isTocLoading = true;
      this.syncState();
    }
    try {
      const parser = AppModule.parserOf(book);
      const chapters: BookChapter[] = await parser.parseChapters(book);
      if (chapters.length === 0) {
        this.state.tocLoadFailed = true;
        if (notify) {
          this.message('没有解析出章节');
        }
        return;
      }
      await AppModule.chapters.insert(book.bookUrl, chapters);
      this.chapterList = chapters;
      this.state.hasChapters = true;
      book.totalChapterNum = chapters.length;
      book.latestChapterTitle = chapters[chapters.length - 1].title;
      if (this.inBookshelf) {
        await AppModule.books.update(book);
      }
      if (notify) {
        this.message('已重新解析 ' + chapters.length.toString() + ' 章');
      }
    } catch (err) {
      Logger.error('BookInfo parseLocalChapters failed: ' + (err as Error).message);
      this.chapterList = [];
      this.state.hasChapters = false;
      this.state.tocLoadFailed = true;
      if (notify) {
        this.message('重新解析失败');
      }
    } finally {
      if (notify) {
        this.state.isTocLoading = false;
        this.syncState();
      }
    }
  }

  // ------------------------------------------------------------------ 换源

  /** 上游 ChangeSourceClick：打开换源面板前先拉一份启用中的书源列表 */
  private async openSourcePicker(): Promise<void> {
    const book: Book | null = this.currentBook;
    if (book === null) {
      return;
    }
    if (AppModule.isLocalBook(book)) {
      this.message('本地书不能换源');
      return;
    }
    try {
      const all: BookSource[] = await AppModule.bookSources.getAllEnabled();
      const usable: BookSource[] = [];
      for (const source of all) {
        if (source.bookSourceUrl !== book.origin) {
          usable.push(source);
        }
      }
      this.sources = usable;
    } catch (err) {
      Logger.error('BookInfo openSourcePicker failed: ' + (err as Error).message);
      this.sources = [];
    }
    this.state.candidateSourceCount = this.sources.length;
    this.setSheet(BookInfoSheetKind.SOURCE_PICKER);
    this.syncState();
  }

  /** 换源面板里按关键字在单个书源里搜（面板自己展示结果，选中后回填 intent） */
  async searchInSource(sourceUrl: string, keyword: string): Promise<SearchBook[]> {
    let source: BookSource | null = null;
    for (const item of this.sources) {
      if (item.bookSourceUrl === sourceUrl) {
        source = item;
        break;
      }
    }
    if (source === null) {
      return [];
    }
    const scheduler: SourceScheduler = new SourceScheduler();
    try {
      return await scheduler.search(source, keyword, 1);
    } catch (err) {
      Logger.warn('BookInfo searchInSource failed: ' + (err as Error).message);
      return [];
    }
  }

  /**
   * 上游 ReplaceWithSource → changeTo：
   * 目标源解析详情与目录 → 迁移选项 → 落库（旧书删、新书插）。已入架才落库，否则只做内存迁移。
   */
  private async replaceWithSource(intent: BookInfoIntent): Promise<void> {
    const oldBook: Book | null = this.currentBook;
    if (oldBook === null) {
      return;
    }
    this.dismissSheet();
    this.state.isBusy = true;
    this.syncState();
    try {
      const source: BookSource | null = this.findSource(intent.sourceUrl);
      if (source === null) {
        this.message('书源不存在');
        return;
      }
      const probe: SearchBook = BookInfoViewModel.searchBookOf(intent);
      const scheduler: SourceScheduler = new SourceScheduler();
      const info: BookInfo = await scheduler.bookInfo(source, probe);
      const chapters: BookChapter[] = await scheduler.toc(source, info);
      if (chapters.length === 0) {
        this.message('目标书源没有解析出目录，换源取消');
        return;
      }
      const newBook: Book = ChangeSourceUseCase.buildBook(source, probe, info);
      const options: ChangeSourceMigrationOptions =
        intent.options === null ? new ChangeSourceMigrationOptions() : intent.options;
      if (this.inBookshelf) {
        // 改调 domain 用例（ui/book/info/ChangeSourcePorts.ets 的装配点）：单本与批量换源从此同一条实现，
        // 拿到真事务（AppDatabase.withTransaction）与阅读会话改挂；返回值不再丢弃。
        const result: ChangeBookSourceResult =
          await ChangeSourceWorkflow.changeTo(oldBook, newBook, chapters, options);
        this.currentBook = newBook;
        this.chapterList = chapters;
        this.inBookshelf = true;
        await this.loadBookSource();
        let doneMessage: string = '已换源：' + source.bookSourceName;
        if (result.warnings.length > 0) {
          // 降级项不是「成功」的一部分：逐项显示，避免用户以为阅读器已跟着换源刷新
          // （格式同书架批量换源，见 ui/book/manage/BookshelfManageController.ets:251-252）
          doneMessage += '（降级 ' + result.warnings.length.toString() + ' 项：' + result.warnings[0] + '）';
        }
        this.message(doneMessage);
      } else {
        await ChangeSourceWorkflow.applyMigration(oldBook, newBook, chapters, options);
        this.currentBook = newBook;
        this.chapterList = chapters;
        await this.loadBookSource();
        this.message('已切换到新书源（尚未入架）');
      }
      // 上游 changeTo 的 onSuccess 末尾 postEvent(EventBus.SOURCE_CHANGED, book.bookUrl)：
      // 已入架与仅内存迁移两条路径都投递，payload 是新书 URL（订阅端见 utils/AppEventBus.ets）
      // 上游 changeTo onSuccess（BookInfoViewModel.kt:1227-1228）：换源会改写书名/作者，旧的副本统计已不对应这本书
      this.invalidateShelfDuplicates();
      await this.refreshShelfDuplicates(newBook);
      AppEventBus.post(new SourceChangedEvent(newBook.bookUrl));
    } catch (err) {
      Logger.error('BookInfo replaceWithSource failed: ' + (err as Error).message);
      this.message('换源失败：' + (err as Error).message);
    } finally {
      this.state.isBusy = false;
      this.syncState();
    }
  }

  /** 上游 AddSourceAsNewBook：把目标源的解析结果当新书加入书架 */
  private async addSourceAsNewBook(intent: BookInfoIntent): Promise<void> {
    this.dismissSheet();
    this.state.isBusy = true;
    this.syncState();
    try {
      const source: BookSource | null = this.findSource(intent.sourceUrl);
      if (source === null) {
        this.message('书源不存在');
        return;
      }
      const probe: SearchBook = BookInfoViewModel.searchBookOf(intent);
      const scheduler: SourceScheduler = new SourceScheduler();
      const info: BookInfo = await scheduler.bookInfo(source, probe);
      const chapters: BookChapter[] = await scheduler.toc(source, info);
      const newBook: Book = ChangeSourceUseCase.buildBook(source, probe, info);
      newBook.totalChapterNum = chapters.length;
      if (chapters.length > 0) {
        newBook.latestChapterTitle = chapters[chapters.length - 1].title;
      }
      const existing: Book | null = await AppModule.books.getBook(newBook.bookUrl);
      if (existing !== null) {
        this.message('这个书源的书已经在书架里了');
        return;
      }
      await AppModule.books.insert(newBook);
      if (chapters.length > 0) {
        await AppModule.chapters.insert(newBook.bookUrl, chapters);
      }
      MainNavigator.requestShelfRefresh(); // #279：换源加新书成功点即时广播书架重载
      this.message('已作为新书加入书架');
    } catch (err) {
      Logger.error('BookInfo addSourceAsNewBook failed: ' + (err as Error).message);
      this.message('加入书架失败：' + (err as Error).message);
    } finally {
      this.state.isBusy = false;
      this.syncState();
    }
  }

  private findSource(sourceUrl: string): BookSource | null {
    for (const item of this.sources) {
      if (item.bookSourceUrl === sourceUrl) {
        return item;
      }
    }
    return null;
  }

  private static searchBookOf(intent: BookInfoIntent): SearchBook {
    const probe: SearchBook = new SearchBook();
    probe.bookUrl = intent.searchBookUrl;
    probe.name = intent.searchBookName;
    probe.author = intent.searchBookAuthor;
    probe.kind = intent.searchBookKind;
    probe.intro = intent.searchBookIntro;
    probe.coverUrl = intent.searchBookCover;
    probe.lastChapter = intent.searchBookLastChapter;
    probe.wordCount = intent.searchBookWordCount;
    probe.origin = intent.sourceUrl;
    return probe;
  }
}
