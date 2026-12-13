import { ReadTheme } from '../../../common/Constants';
import { WidgetColors } from '../../widget/WidgetTheme';
import { EmptyMessage } from '../../widget/components/EmptyMessage';
import { AppText, AppTextStyle } from '../../widget/components/AppText';
import { TagGroupRule } from '../../../data/entities/TagGroupRule';
import { BookshelfGridItem, BookshelfListItem } from './BookItem';
import { BookUiItem, BookshelfGroupUi } from './BookshelfModels';
import { TagStrip } from './TagStrip';
import { TagSettingsSheet } from './TagSettingsSheet';
import {
  BookshelfEffect, BookshelfEffectKind, BookshelfIntent, BookshelfIntentKind, BookshelfUiState
} from './BookshelfContract';
import {
  BookshelfViewModel, SHELF_ORDER_ASC, SHELF_ORDER_DESC, SHELF_SORT_ADDED, SHELF_SORT_AUTHOR,
  SHELF_SORT_DOUBLE, SHELF_SORT_LATEST, SHELF_SORT_MANUAL, SHELF_SORT_NAME, SHELF_SORT_TIME,
  shelfSortLabel
} from './BookshelfViewModel';
import { ListDataSource } from '../routes/ListDataSource';
import { ShellMenuController } from '../../shell/ShellMenuController';
import { ShellFeedback } from '../../shell/ShellFeedback';
import { MainNavigator } from '../MainNavigator';
import { ShellScroller } from '../FloatingTabBar';
import { ROUTE_BOOK_CACHE_MANAGE, ROUTE_SEARCH, SearchParam } from '../MainNavKey';
import { HosColors, HosFontPx, HosFontScale, HosRadius, HosSpacing, HosType } from '../../theme/HosTokens';

/**
 * 书架页（W2-v2 重构，issue #183 规格书架节）。上游：ui/main/bookshelf/BookshelfScreen.kt（1,889 行）。
 *
 * 施工依据：#183【UI-v2 设计规格 v2】§2.1 + 用户拍板落账（P4=长按批量、详情走角标信息钮）。
 *
 * 结构（IA 总图 书架 tab）：
 *   顶栏[图标型] = 页名 + 搜索图标（点击 ROUTE_SEARCH）+ ⋮ 功能菜单（2026-12-13 复测反馈改回
 *   图标形态；键面 BOOKSHELF_BAR_KEYS 2 键 / BOOKSHELF_MORE_KEYS 4 键，pages/Index.ets 渲染）
 *   第二栏 = TagStrip：标签 chip 行（Scroll）+ 「+」固定行尾（行尾 ⋮ 已上收顶栏）
 *   内容 = Swiper + Refresh + Grid/List；短按=阅读器（openShelfBook 分派不变）/ 长按=批量选择[P4]
 *   详情入口 = 卡片角标信息钮（新落点，规格 §书架）→ onOpenInfo 接线不变
 *   批量模式顶栏 = 「已选X本 · 共Y本」+ 退出；批量操作组 = 浮动摘要卡（HdsActionBar 槽位约定沿 v1）
 *   空态 = EmptyMessage 2 态文案；下拉 = 轻刷新（REFRESH_ALL 重读库）；检查更新/下载入口 =
 *   批量操作组（布局/缓存管理等键已随 2026-12-13 键面瘦身移出 ⋮，dispatch 分支保留供其它屏复用）
 *
 * 替换即删除（本 PR 同批）：旧分组条 AppTabRow 引用与旧长按菜单语义已删——
 *   AppTabRow 本文件 0 引用（旧实现「长按=详情页」由角标信息钮取代）。
 *
 * 数据口径：
 *   标签 = 现有分组（UI 文案改「标签」，DB 字段 groupName/groupId/order 不动；书源/RSS 分组不动）。
 *   分组过滤/搜索 → data/repository/BookshelfQuery.ets；排序 → data/repository/BookshelfRepository.ets。
 *   页面只做渲染与事件分发。
 */

/** 底部弹层：0 无 / 1 排序 / 2 新建标签 / 3 移到标签 / 4 标签规则 / 5 标签设置 */
const SHEET_NONE: number = 0;
const SHEET_SORT: number = 1;
const SHEET_GROUP: number = 2;
const SHEET_MOVE: number = 3;
/** 标签分组规则编辑面（本端最小实现；上游是独立的 ui/tagGroupRule/ 页） */
const SHEET_RULES: number = 4;
/** 标签设置（长按标签：重命名/删除/排序） */
const SHEET_TAG_SETTINGS: number = 5;

/** 编辑态批量操作（浮动摘要卡分派用；不把回调塞进 @Builder 参数） */
const EDIT_SELECT_ALL: number = 0;
const EDIT_INVERT: number = 1;
const EDIT_DOWNLOAD: number = 2;
const EDIT_MOVE: number = 3;
const EDIT_PRIVATE: number = 4;
const EDIT_DELETE: number = 5;

/** 书架网格密度：上游 BookshelfScreen.kt:1785（左右 8dp）、:1789-1790（行/列间距 8dp） */
const GRID_GAP: number = 8;
const GRID_PAD: number = 8;

const SHELF_SORT_OPTIONS: number[] = [
  SHELF_SORT_TIME, SHELF_SORT_LATEST, SHELF_SORT_NAME, SHELF_SORT_MANUAL, SHELF_SORT_DOUBLE,
  SHELF_SORT_AUTHOR, SHELF_SORT_ADDED
];

@Component
export struct BookshelfScreen {
  /** 订阅应用内字号倍数：HosType/WidgetTypography 的 getter 读同一个 AppStorage 键，本字段只负责「值变了让本组件重绘」 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** 打开「导入书籍」（上游 ImportBookScreen：文件列表 + 多选导入） */
  onOpenImportBooks: () => void = () => {};
  /** 打开「导入远程书籍」（上游 RemoteBookScreen） */
  onOpenImportRemoteBooks: () => void = () => {};
  @State state: BookshelfUiState = new BookshelfUiState();
  /** 内联筛选条（上游 isSearch；顶栏搜索图标点击展开，即输即滤当前页） */
  @State searchOpen: boolean = false;
  /** 当前标签（分组）在标签条里的下标（0 = 全部） */
  @State groupIndex: number = 0;
  @State refreshing: boolean = false;
  @State sheetMode: number = SHEET_NONE;
  @State groupDraft: string = '';
  /** 标签分组规则（本端最小编辑面：规则列表 + 两个输入框） */
  @State rules: TagGroupRule[] = [];
  @State ruleDraftPattern: string = '';
  @State ruleDraftGroupName: string = '';
  /** 「选已有标签」下拉的候选（groupId > 0 的自定义标签名） */
  @State groupNames: string[] = [];
  @State moveTargetUrls: string[] = [];
  /** 长按编辑中的标签（下标，-1 = 无）；SHEET_TAG_SETTINGS 的目标 */
  @State editTagIndex: number = -1;
  /** 网格列数（按宽度断点：<400 → 3，<600 → 4，否则 5） */
  @State columnCount: number = 3;
  @StorageLink('shelfSortCode') sortCode: number = SHELF_SORT_TIME;
  @StorageLink('shelfSortOrder') sortOrder: number = SHELF_ORDER_DESC;
  @StorageLink('shelfLayout') shelfLayout: number = 0;
  /** 其它页面（导入页、详情页、备份恢复）要求书架重读库的信号，MainNavigator.requestShelfRefresh 递增 */
  @StorageProp('shelfRefreshTick') @Watch('onShelfRefreshTick') refreshTick: number = 0;

  /** 点击书卡 → 进阅读器（宿主按 bookType 分派到阅读页 / 漫画页 / 朗读页；P4：短按语义不变） */
  onOpenBook: (bookUrl: string, bookType: number) => void = () => {};
  /** 卡片角标信息钮 → 书籍详情页（P4 新落点；旧「长按=详情」已删） */
  onOpenInfo: (bookUrl: string) => void = () => {};
  onOpenShelfSearch: () => void = () => {};
  /** 全局搜索页（内联筛选条提交后的去向，上游搜索框提交语义） */
  onOpenGlobalSearch: () => void = () => {};
  onOpenBookshelfManage: (groupId: number) => void = () => {};
  onOpenBackup: () => void = () => {};
  onOpenReplaceRules: () => void = () => {};
  onOpenTxtTocRule: () => void = () => {};
  onOpenSourceSearch: () => void = () => {};
  onOpenSourceManage: () => void = () => {};
  onOpenWebServiceTab: () => void = () => {};

  private viewModel: BookshelfViewModel = new BookshelfViewModel(this.state);
  /**
   * 每个分组一份 LazyForEach 数据源，reload 后整批重建。
   *
   * **必须是 @State**：重建时整体赋一个新 Map，ArkUI 才会把「空态分支」与「LazyForEach 数据源绑定」
   * 这两处依赖 this.sources 的节点标脏重算。写成普通字段时赋值不产生任何通知，页面会停在首帧
   * （首帧在 load() 的 await 之前渲染，必然是空态）—— 这就是设备上「书架恒显示空态」的根因。
   */
  @State sources: Map<number, ListDataSource> = new Map<number, ListDataSource>();
  /** 分组不存在时的空数据源（避免每次渲染 new 一个，LazyForEach 会当成换源） */
  private emptySource: ListDataSource = new ListDataSource([]);
  private swiperController: SwiperController = new SwiperController();

  aboutToAppear(): void {
    this.viewModel.onChanged = (): void => {
      this.rebuildSources();
      // 必须换成**新的** UiState 实例：@State 赋同一个引用时 ArkUI 先做 === 比较、判定未变化而不刷新，
      // 而 ViewModel 是原地改自己那份 state（两者是同一对象）。这里做一次快照，引用变化才会重渲染。
      this.state = this.snapshotState();
      this.syncGroupIndex();
      this.publishShellState();
    };
    this.viewModel.onEffect = (effect: BookshelfEffect): void => {
      this.handleEffect(effect);
    };
    this.state.sort = this.sortCode;
    this.state.sortAscending = this.sortOrder === SHELF_ORDER_ASC;
    this.state.gridMode = this.shelfLayout === 0;
    this.viewModel.load();
    ShellMenuController.setBookshelfHandler((menuKey: string): void => {
      this.runMenuKey(menuKey);
    });
  }

  aboutToDisappear(): void {
    ShellMenuController.clearBookshelfHandler();
  }

  /** 标题栏/行尾菜单键 → 页内动作（键序见 ShellMenuController.BOOKSHELF_BAR_KEYS / BOOKSHELF_MORE_KEYS） */
  private runMenuKey(menuKey: string): void {
    if (menuKey === 'toggle_edit_mode') {
      this.dispatch(BookshelfIntent.of(BookshelfIntentKind.TOGGLE_EDIT_MODE));
      return;
    }
    if (menuKey === 'open_shelf_search') {
      // 2026-12-13 复测反馈：顶栏搜索图标点击直达全局搜索页（内联筛选条改为内容区长按展开）
      MainNavigator.navigateToRoute(ROUTE_SEARCH, new SearchParam());
      return;
    }
    if (menuKey === 'open_check_updates') {
      this.checkUpdates();
      return;
    }
    if (menuKey === 'open_import_local') {
      this.onOpenImportBooks();
      return;
    }
    if (menuKey === 'open_import_remote') {
      this.onOpenImportRemoteBooks();
      return;
    }
    if (menuKey === 'open_group_sheet') {
      this.openGroupSheet();
      return;
    }
    if (menuKey === 'open_sort_sheet') {
      this.sheetMode = SHEET_SORT;
      return;
    }
    if (menuKey === 'toggle_layout') {
      this.toggleLayout();
      return;
    }
    if (menuKey === 'open_manage') {
      this.onOpenBookshelfManage(this.state.currentGroupId === 0 ? -1 : this.state.currentGroupId);
      return;
    }
    if (menuKey === 'open_backup') {
      this.onOpenBackup();
      return;
    }
    if (menuKey === 'open_replace_rules') {
      this.onOpenReplaceRules();
      return;
    }
    if (menuKey === 'open_txt_toc_rule') {
      this.onOpenTxtTocRule();
      return;
    }
    if (menuKey === 'open_source_search') {
      this.onOpenSourceSearch();
      return;
    }
    if (menuKey === 'open_source_manage') {
      this.onOpenSourceManage();
      return;
    }
    if (menuKey === 'open_web_service') {
      this.onOpenWebServiceTab();
      return;
    }
    if (menuKey === 'open_cache_manage') {
      // issue #200：下载入口 = 缓存管理页直达（上游 ⋮ bookshelf_management → onNavigateToCache
      // 同语义，BookshelfScreen.kt:745-755）；屏内直连 MainNavigator（FindScreen 同款形态）。
      MainNavigator.navigateToRoute(ROUTE_BOOK_CACHE_MANAGE, new Object());
      return;
    }
  }

  /**
   * 把标题/菜单可见性广播给 HdsNavigation.titleBar（pages/Index.ets 构建）。
   * 常态 = 标签名 + 搜索图标 + ⋮ 功能菜单（2026-12-13 复测反馈 2 图标形态）；批量态 = 「已选X本 · 共Y本」+ 无菜单（规格批量模式顶栏）。
   */
  private publishShellState(): void {
    if (this.state.editMode) {
      AppStorage.setOrCreate<string>('shellTabTitle',
        '已选' + this.state.selectedBookUrls.length.toString() + '本 · 共' + this.state.books.length.toString() + '本');
      AppStorage.setOrCreate<string[]>('shellMenuKeys', []);
      return;
    }
    AppStorage.setOrCreate<string>('shellTabTitle', this.currentGroupName());
    AppStorage.setOrCreate<string[]>('shellMenuKeys', ShellMenuController.BOOKSHELF_BAR_KEYS);
  }

  /**
   * 把 ViewModel 的 UiState 拍成一份新实例（浅拷贝全部字段）。
   *
   * 为什么在页面侧做：ViewModel 是上游 BookshelfViewModel.kt 的 1:1 移植，上游靠 StateFlow 每次
   * emit 新对象来驱动重组；ArkTS 侧 ViewModel 原地改字段，页面必须自己换引用，否则 @State 不刷新。
   * 新增 UiState 字段时**必须同步加到这里**，漏了会表现为「某块界面永远停在初值」。
   */
  private snapshotState(): BookshelfUiState {
    const src: BookshelfUiState = this.viewModel.state;
    const next: BookshelfUiState = new BookshelfUiState();
    next.books = src.books;
    next.groups = src.groups;
    next.groupSelector = src.groupSelector;
    next.currentGroupId = src.currentGroupId;
    next.gridMode = src.gridMode;
    next.sort = src.sort;
    next.sortAscending = src.sortAscending;
    next.searchMode = src.searchMode;
    next.searchKey = src.searchKey;
    next.editMode = src.editMode;
    next.selectedBookUrls = src.selectedBookUrls;
    next.refreshing = src.refreshing;
    next.updatingCount = src.updatingCount;
    next.loadedCount = src.loadedCount;
    next.totalCount = src.totalCount;
    next.overlay = src.overlay;
    next.privateUnlocked = src.privateUnlocked;
    next.privateEnabled = src.privateEnabled;
    next.verifyOnOpenBook = src.verifyOnOpenBook;
    return next;
  }

  /** 外部请求重读库（上游 FlowEventBus 的 shelf 刷新事件） */
  onShelfRefreshTick(propName: string): void {
    this.viewModel.load();
    this.viewModel.load();
  }
  private handleEffect(effect: BookshelfEffect): void {
    if (effect.kind === BookshelfEffectKind.SHOW_TOAST) {
      ShellFeedback.show(this.getUIContext(), String(effect.message));
    } else if (effect.kind === BookshelfEffectKind.OPEN_BOOK) {
      this.onOpenBook(effect.bookUrl, this.bookTypeOf(effect.bookUrl));
    }
  }

  private colors(): WidgetColors {
    return WidgetColors.of(this.theme);
  }

  private dispatch(intent: BookshelfIntent): void {
    this.viewModel.onIntent(intent);
  }

  // ---------------------------------------------------------------- 标签（=分组）

  /** 可见分组 id（0 = 全部）：标签条与分页共用同一份顺序 */
  private visibleGroupIds(): number[] {
    const ids: number[] = [0];
    for (const group of this.state.groups) {
      if (group.visible) {
        ids.push(group.groupId);
      }
    }
    return ids;
  }

  /** 标签条标签名：只有标签名，不带数量（index 0 = 「全部」） */
  private tagTitles(): string[] {
    const titles: string[] = ['全部'];
    for (const group of this.state.groups) {
      if (group.visible) {
        titles.push(group.groupName);
      }
    }
    return titles;
  }

  private currentGroupName(): string {
    if (this.state.currentGroupId === 0) {
      return '书架';
    }
    for (const group of this.state.groups) {
      if (group.groupId === this.state.currentGroupId) {
        return group.groupName;
      }
    }
    return '书架';
  }

  private syncGroupIndex(): void {
    const ids: number[] = this.visibleGroupIds();
    let index: number = 0;
    for (let i: number = 0; i < ids.length; i++) {
      if (ids[i] === this.state.currentGroupId) {
        index = i;
        break;
      }
    }
    if (index !== this.groupIndex) {
      this.groupIndex = index;
    }
  }

  private applyGroupIndex(index: number): void {
    const ids: number[] = this.visibleGroupIds();
    let gid: number = 0;
    if (index >= 0 && index < ids.length) {
      gid = ids[index];
    }
    this.dispatch(BookshelfIntent.changeGroup(gid));
  }

  private selectGroupById(groupId: number): void {
    const ids: number[] = this.visibleGroupIds();
    for (let i: number = 0; i < ids.length; i++) {
      if (ids[i] === groupId) {
        this.groupIndex = i;
        this.swiperController.changeIndex(i, true);
        this.applyGroupIndex(i);
        return;
      }
    }
  }

  /** 编辑中标签的实体 id（SHEET_TAG_SETTINGS 的目标；「全部」/越界返回 0 表示不可编辑） */
  private editTagGroupId(): number {
    const ids: number[] = this.visibleGroupIds();
    if (this.editTagIndex <= 0 || this.editTagIndex >= ids.length) {
      return 0;
    }
    return ids[this.editTagIndex];
  }

  // ---------------------------------------------------------------- 数据源

  private rebuildSources(): void {
    const next: Map<number, ListDataSource> = new Map<number, ListDataSource>();
    for (const gid of this.visibleGroupIds()) {
      const items: BookUiItem[] = this.viewModel.booksFor(gid);
      const objs: Object[] = [];
      for (const item of items) {
        objs.push(item);
      }
      next.set(gid, new ListDataSource(objs));
    }
    this.sources = next;
  }

  private sourceFor(gid: number): ListDataSource {
    const source: ListDataSource | undefined = this.sources.get(gid);
    if (source === undefined) {
      return this.emptySource;
    }
    return source;
  }

  private columnsTemplate(): string {
    let template: string = '';
    for (let i: number = 0; i < this.columnCount; i++) {
      template = template + '1fr ';
    }
    return template.trim();
  }

  private onAreaChanged(newWidth: number): void {
    let cols: number = 3;
    if (newWidth >= 600) {
      cols = 5;
    } else if (newWidth >= 400) {
      cols = 4;
    }
    if (cols !== this.columnCount) {
      this.columnCount = cols;
    }
  }

  // ---------------------------------------------------------------- 交互

  /** 点击书卡：批量态切换选中；否则直接进阅读器（P4：短按=阅读器，语义不变） */
  private onTap(item: BookUiItem): void {
    if (this.state.editMode) {
      this.dispatch(BookshelfIntent.toggleBookSelection(item.bookUrl));
      return;
    }
    this.onOpenBook(item.bookUrl, item.type);
  }

  /**
   * 长按书卡（P4 拍板口径）：批量态切换选中；常态**进入批量选择模式**并选中该书。
   * 旧语义「长按=详情页」删除，详情入口改卡片角标信息钮。
   */
  private onLongPress(item: BookUiItem): void {
    if (this.state.editMode) {
      this.dispatch(BookshelfIntent.toggleBookSelection(item.bookUrl));
      return;
    }
    this.dispatch(BookshelfIntent.of(BookshelfIntentKind.TOGGLE_EDIT_MODE));
    this.dispatch(BookshelfIntent.toggleBookSelection(item.bookUrl));
  }

  /** 卡片角标信息钮 → 详情页（P4 新落点；批量态下不响应，先退出批量避免误触） */
  private onInfoTap(item: BookUiItem): void {
    if (this.state.editMode) {
      return;
    }
    this.onOpenInfo(item.bookUrl);
  }

  private bookTypeOf(bookUrl: string): number {
    for (const book of this.state.books) {
      if (book.bookUrl === bookUrl) {
        return book.type;
      }
    }
    return 0;
  }

  /** 内联筛选条开关：内容区长按展开/收起（即输即滤当前页，上游 isSearch；顶栏图标点击走全局搜索） */
  private toggleInlineSearch(): void {
    this.searchOpen = !this.searchOpen;
    const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.SET_SEARCH_MODE);
    intent.searchMode = this.searchOpen;
    this.dispatch(intent);
  }

  /**
   * 检查更新（重动作，#183 规格书架节：下拉只做轻刷新，重动作进 ⋮）。
   * 接线 = 全架书目逐本走上游检查更新链路（BookshelfViewModel.checkUpdateAll）。
   */
  private checkUpdates(): void {
    this.viewModel.checkUpdateAll();
  }

  /** 编辑态批量操作分派（浮动摘要卡 onClick 只传编号，避免把回调塞进 @Builder 参数） */
  private runEditAction(action: number): void {
    const selected: string[] = this.state.selectedBookUrls;
    if (action === EDIT_SELECT_ALL) {
      this.dispatch(BookshelfIntent.of(BookshelfIntentKind.SELECT_ALL_VISIBLE));
      return;
    }
    if (action === EDIT_INVERT) {
      this.dispatch(BookshelfIntent.of(BookshelfIntentKind.INVERT_VISIBLE_SELECTION));
      return;
    }
    if (action === EDIT_DOWNLOAD) {
      if (selected.length === 0) {
        return;
      }
      const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.DOWNLOAD_BOOKS);
      intent.bookUrls = selected;
      intent.allChapters = true;
      this.dispatch(intent);
      return;
    }
    if (action === EDIT_MOVE) {
      if (selected.length === 0) {
        return;
      }
      this.openMoveSheet(selected);
      return;
    }
    if (action === EDIT_PRIVATE) {
      if (selected.length === 0) {
        return;
      }
      const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.SHOW_OVERLAY);
      this.dispatch(intent);
      return;
    }
    if (action === EDIT_DELETE) {
      if (selected.length === 0) {
        return;
      }
      this.confirmDelete(selected);
    }
  }

  private async refresh(): Promise<void> {
    // 下拉 = 轻刷新（规格书架节）：重读库 + 更新在架书最新章节时间，不发网络
    await this.viewModel.onIntent(BookshelfIntent.of(BookshelfIntentKind.REFRESH_ALL));
    this.refreshing = false;
  }

  private applySort(code: number): void {
    this.sortCode = code;
    const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.CHANGE_SORT);
    intent.sort = code;
    this.dispatch(intent);
    this.sheetMode = SHEET_NONE;
  }

  private applySortOrder(order: number): void {
    this.sortOrder = order;
    const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.SET_SORT_ORDER);
    intent.sortOrder = order;
    this.dispatch(intent);
    this.sheetMode = SHEET_NONE;
  }

  private toggleLayout(): void {
    this.shelfLayout = this.shelfLayout === 0 ? 1 : 0;
    this.dispatch(BookshelfIntent.of(BookshelfIntentKind.TOGGLE_LAYOUT));
  }

  private importLocal(): void {
    this.dispatch(BookshelfIntent.of(BookshelfIntentKind.IMPORT_LOCAL_BOOKS));
  }

  // ------------------------------------------------------------ 标签管理（新建 Sheet + 设置 Sheet）

  /** 打开「新建标签」sheet 前先取规则数：「应用标签分组规则」按规则数置灰，不让空规则静默成功 */
  private async openGroupSheet(): Promise<void> {
    await this.reloadRules();
    this.sheetMode = SHEET_GROUP;
  }

  private async openRulesSheet(): Promise<void> {
    await this.reloadRules();
    this.groupNames = await this.viewModel.bookGroupNames();
    this.sheetMode = SHEET_RULES;
  }

  /** 长按标签 → 标签设置 Sheet（单层 bindSheet；「全部」(0) 无长按动作） */
  private openTagSettings(index: number): void {
    if (index <= 0) {
      return;
    }
    this.editTagIndex = index;
    this.sheetMode = SHEET_TAG_SETTINGS;
  }

  /** 标签设置 Sheet 的动作：重命名 */
  private async renameTag(name: string): Promise<void> {
    const gid: number = this.editTagGroupId();
    if (gid === 0) {
      this.sheetMode = SHEET_NONE;
      return;
    }
    await this.viewModel.renameGroup(gid, name);
    this.sheetMode = SHEET_NONE;
    this.editTagIndex = -1;
  }

  /** 标签设置 Sheet 的动作：删除（组内书回「全部」，确认后执行） */
  private deleteTag(): void {
    const gid: number = this.editTagGroupId();
    if (gid === 0) {
      this.sheetMode = SHEET_NONE;
      return;
    }
    const name: string = this.currentGroupName();
    this.getUIContext().showAlertDialog({
      title: '删除标签',
      message: '确定删除标签「' + name + '」吗？组内书籍会回到「全部」。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: this.colors().danger,
        action: () => {
          this.viewModel.deleteGroup(gid);
        }
      }
    });
    this.sheetMode = SHEET_NONE;
    this.editTagIndex = -1;
  }

  /** 标签设置 Sheet 的动作：上移/下移（order 相邻互换） */
  private async moveTag(delta: number): Promise<void> {
    const gid: number = this.editTagGroupId();
    if (gid === 0) {
      this.sheetMode = SHEET_NONE;
      return;
    }
    await this.viewModel.swapGroupOrder(gid, delta);
    this.sheetMode = SHEET_NONE;
    this.editTagIndex = -1;
  }

  /** 「选已有标签」菜单项：点一条把标签名填进输入框（输入框仍可手打新名） */
  private groupNameMenuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    if (this.groupNames.length === 0) {
      items.push({ value: '（还没有自定义标签，可直接输入新名）', action: () => {} });
      return items;
    }
    for (const name of this.groupNames) {
      items.push({
        value: name,
        action: () => {
          this.ruleDraftGroupName = name;
        }
      });
    }
    return items;
  }

  private async reloadRules(): Promise<void> {
    this.rules = await this.viewModel.tagGroupRules();
  }

  private async addRule(): Promise<void> {
    const reason: string | null =
      await this.viewModel.addTagGroupRule(this.ruleDraftPattern, this.ruleDraftGroupName);
    if (reason !== null) {
      this.getUIContext().getPromptAction().showToast({ message: reason, duration: 2000 });
      return;
    }
    this.ruleDraftPattern = '';
    this.ruleDraftGroupName = '';
    await this.reloadRules();
  }

  private async deleteRule(rule: TagGroupRule): Promise<void> {
    await this.viewModel.deleteTagGroupRule(rule);
    await this.reloadRules();
  }

  private createGroup(): void {
    const name: string = this.groupDraft.trim();
    if (name.length === 0) {
      this.getUIContext().getPromptAction().showToast({ message: '标签名不能为空', duration: 1500 });
      return;
    }
    this.groupDraft = '';
    this.sheetMode = SHEET_NONE;
    this.viewModel.createGroup(name);
  }

  private confirmDelete(urls: string[]): void {
    if (urls.length === 0) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: '删除书籍',
      message: '确定删除选中的 ' + urls.length.toString() + ' 本书吗？章节缓存会一并清除。',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: this.colors().danger,
        action: () => {
          const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.DELETE_BOOKS);
          intent.bookUrls = urls;
          this.dispatch(intent);
        }
      }
    });
  }

  private openMoveSheet(urls: string[]): void {
    this.moveTargetUrls = urls;
    this.sheetMode = SHEET_MOVE;
  }


  // ---------------------------------------------------------------- 渲染区

  /** 内联筛选条（上游 bottomContent 4a：搜索框在标签条之上，即输即滤当前页） */
  @Builder
  searchRow() {
    Search({ value: this.state.searchKey, placeholder: '搜索书名或作者' })
      .width('100%')
      // 大字体：搜索框内文字随倍数放大，固定高度会裁，改最小高度
      .constraintSize({ minHeight: 40 })
      .margin({ left: 12, right: 12, top: 4, bottom: 4 })
      .onChange((value: string) => {
        const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.SET_SEARCH_KEY);
        intent.searchKey = value;
        this.dispatch(intent);
      })
      .onSubmit((value: string) => {
        // 上游：搜索框提交后才跳全局搜索（BookshelfScreen.kt:603-607）
        this.onOpenGlobalSearch();
      })
  }

  /** 第二栏标签条（规格：chip 行 + 「+」固定行尾 + 「⋮」更多菜单；编辑态收起） */
  @Builder
  tagStripRow() {
    if (this.state.editMode) {
      // 批量模式：第二栏让位给浮动摘要卡（顶栏按规格只剩批量摘要）
      Blank()
        .height(4)
    } else {
      TagStrip({
        tags: this.tagTitles(),
        selectedIndex: this.groupIndex,
        editTagIndex: this.editTagIndex,
        onSelect: (index: number): void => {
          this.selectGroupById(index === 0 ? 0 : this.visibleGroupIds()[index] ?? 0);
        },
        onLongPress: (index: number): void => {
          this.openTagSettings(index);
        },
        onAddTag: (): void => {
          this.openGroupSheet();
        }
      })
    }
  }

  /** 分页（上游 HorizontalPager：左右滑切分组） */
  @Builder
  pager() {
    Swiper(this.swiperController) {
      ForEach(this.visibleGroupIds(), (gid: number) => {
        Column() {
          this.bookArea(gid)
        }
        .width('100%')
        .height('100%')
      }, (gid: number) => 'shelf_page_' + gid.toString())
    }
    .index(this.groupIndex)
    .loop(false)
    .indicator(false)
    .duration(200)
    .cachedCount(1)
    .width('100%')
    .height('100%')
    .onChange((index: number) => {
      if (index !== this.groupIndex) {
        this.groupIndex = index;
        this.applyGroupIndex(index);
      }
    })
  }

  /** 批量操作行（P4 批量模式：全选/反选/下载/移动/私密/删除 + 退出；取代 v1 顶栏图标位） */
  @Builder
  selectionSummary() {
    Row({ space: HosSpacing.xs }) {
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(HosFontPx.body1)
          .fontColor([this.colors().subText])
      }
      .width(28)
      .height(28)
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .borderRadius(HosRadius.smallButton)
      .accessibilityText('关闭选择模式')
      .onClick(() => {
        this.dispatch(BookshelfIntent.of(BookshelfIntentKind.EXIT_EDIT_MODE));
      })

      Text('已选' + this.state.selectedBookUrls.length.toString() + '本 · 共'
        + this.state.books.length.toString() + '本')
        .fontSize(HosFontScale.px(13))
        .fontColor(this.colors().text)

      Blank()

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Text('全选')
          .fontSize(HosFontScale.px(12))
          .fontColor(this.colors().accent)
      }
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .backgroundColor(Color.Transparent)
      .accessibilityText('全选')
      .onClick(() => {
        this.runEditAction(EDIT_SELECT_ALL);
      })
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Text('反选')
          .fontSize(HosFontScale.px(12))
          .fontColor(this.colors().accent)
      }
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .backgroundColor(Color.Transparent)
      .accessibilityText('反选')
      .onClick(() => {
        this.runEditAction(EDIT_INVERT);
      })
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.arrow_down'))
          .fontSize(HosType.body1)
          .fontColor([this.colors().accent])
      }
      .width(28)
      .height(28)
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .accessibilityText('下载选中书籍')
      .onClick(() => {
        this.runEditAction(EDIT_DOWNLOAD);
      })
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.folder'))
          .fontSize(HosType.body1)
          .fontColor([this.colors().accent])
      }
      .width(28)
      .height(28)
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .accessibilityText('移动到标签')
      .onClick(() => {
        this.runEditAction(EDIT_MOVE);
      })
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.lock'))
          .fontSize(HosType.body1)
          .fontColor([this.colors().accent])
      }
      .width(28)
      .height(28)
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .accessibilityText('设为私密')
      .onClick(() => {
        this.runEditAction(EDIT_PRIVATE);
      })
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.trash'))
          .fontSize(HosType.body1)
          .fontColor([this.colors().danger])
      }
      .width(28)
      .height(28)
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .accessibilityText('删除选中书籍')
      .onClick(() => {
        this.runEditAction(EDIT_DELETE);
      })
    }
    .padding({ left: 6, right: 6, top: 4, bottom: 4 })
    .margin({ top: 6, left: 8, right: 8 })
    .borderRadius(HosRadius.card)
    .backgroundColor(this.colors().surface)
    .border({ width: 1, color: this.colors().outline })
    .alignItems(VerticalAlign.Center)
  }

  /** 网格单元（P4：onInfo 新增角标信息钮落点） */
  @Builder
  gridCell(item: BookUiItem) {
    GridItem() {
      BookshelfGridItem({
        item: item,
        editMode: this.state.editMode,
        selected: this.viewModel.isSelected(item.bookUrl),
        locked: this.viewModel.isLocked(item),
        onTap: (it: BookUiItem): void => {
          this.onTap(it);
        },
        onLongPress: (it: BookUiItem): void => {
          this.onLongPress(it);
        },
        onInfo: (it: BookUiItem): void => {
          this.onInfoTap(it);
        }
      })
    }
  }

  /** 列表单元（P4：onInfo 新增角标信息钮落点） */
  @Builder
  listCell(item: BookUiItem) {
    ListItem() {
      BookshelfListItem({
        item: item,
        editMode: this.state.editMode,
        selected: this.viewModel.isSelected(item.bookUrl),
        locked: this.viewModel.isLocked(item),
        onTap: (it: BookUiItem): void => {
          this.onTap(it);
        },
        onLongPress: (it: BookUiItem): void => {
          this.onLongPress(it);
        },
        onInfo: (it: BookUiItem): void => {
          this.onInfoTap(it);
        }
      })
    }
  }

  @Builder
  gridContent(gid: number) {
    Grid(ShellScroller.scroller) {
      LazyForEach(this.sourceFor(gid), (obj: Object) => {
        this.gridCell(obj as BookUiItem)
      }, (obj: Object) => (obj as BookUiItem).bookUrl)
    }
    .columnsTemplate(this.columnsTemplate())
    .columnsGap(GRID_GAP)
    .rowsGap(GRID_GAP)
    .cachedCount(6)
    .padding({ left: GRID_PAD, right: GRID_PAD, top: GRID_PAD, bottom: 24 })
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .onAreaChange((oldValue: Area, newValue: Area) => {
      this.onAreaChanged(Number(newValue.width));
    })
  }

  @Builder
  listContent(gid: number) {
    List({ scroller: ShellScroller.scroller }) {
      LazyForEach(this.sourceFor(gid), (obj: Object) => {
        this.listCell(obj as BookUiItem)
      }, (obj: Object) => (obj as BookUiItem).bookUrl)
    }
    .width('100%')
    .layoutWeight(1)
    .divider({ strokeWidth: 0.5, color: this.colors().outline })
    .scrollBar(BarState.Off)
  }

  /**
   * 空态（规格：空书架全屏空态 + 添加按钮；有书后无占位）。
   * 两态文案：无筛选词=引导去发现/导入；有筛选词=引导全局搜索。
   */
  @Builder
  emptyArea(gid: number) {
    if (this.state.searchKey.length > 0) {
      EmptyMessage({
        text: '没有找到匹配的书籍，试试全局搜索',
        detail: '',
        actionText: '全局搜索',
        onAction: () => {
          this.onOpenGlobalSearch();
        }
      })
    } else if (this.sourceFor(0).totalCount() === 0) {
      // 整架无书：全屏空态 + 添加按钮（规格 §书架「占位首项取消改空态引导」）
      Column({ space: HosSpacing.md }) {
        EmptyMessage({
          text: '书架还空着，先去发现或搜索添加书籍吧',
          detail: '',
          actionText: '',
          onAction: () => {
          }
        })
        Button('添加书籍')
          .height(40)
          .backgroundColor(HosColors.emphasize)
          .fontColor(HosColors.onEmphasize)
          .accessibilityText('添加书籍')
          .onClick(() => {
            this.runMenuKey('open_import_local');
          })
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
    } else {
      EmptyMessage({
        text: '这个标签下还没有书籍',
        detail: '',
        actionText: '',
        onAction: () => {
        }
      })
    }
  }

  @Builder
  bookArea(gid: number) {
    Refresh({ refreshing: $$this.refreshing }) {
      if (this.sourceFor(gid).totalCount() === 0) {
        this.emptyArea(gid)
      } else if (this.state.gridMode) {
        this.gridContent(gid)
      } else {
        this.listContent(gid)
      }
    }
    .width('100%')
    .height('100%')
    .onRefreshing(() => {
      this.refreshing = true;
      this.refresh();
    })
  }


  // ---------------------------------------------------------------- 弹层

  @Builder
  sortSheet() {
    Column({ space: HosSpacing.xs }) {
      Text('排序方式')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
      ForEach(SHELF_SORT_OPTIONS, (code: number) => {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Row() {
            Text(shelfSortLabel(code))
              .fontSize(HosType.body2)
            Blank()
            if (this.state.sort === code) {
              SymbolGlyph($r('sys.symbol.checkmark'))
                .fontSize(HosFontPx.title4)
                .fontColor([this.colors().accent])
            }
          }
          .width('100%')
          .padding({ top: 12, bottom: 12 })
        }
        .width('100%')
        .padding(HosSpacing.none)
        .backgroundColor(Color.Transparent)
        .accessibilityText('排序 ' + shelfSortLabel(code))
        .onClick(() => {
          this.applySort(code);
        })
      }, (code: number) => 'sort_' + code.toString())

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Row() {
          Text('升序')
            .fontSize(HosType.body2)
          Blank()
          if (this.state.sortAscending) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(HosFontPx.title4)
              .fontColor([this.colors().accent])
          }
        }
        .width('100%')
        .padding({ top: 12, bottom: 4 })
      }
      .width('100%')
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .accessibilityText('升序')
      .onClick(() => {
        this.applySortOrder(SHELF_ORDER_ASC);
      })

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Row() {
          Text('降序')
            .fontSize(HosType.body2)
          Blank()
          if (!this.state.sortAscending) {
            SymbolGlyph($r('sys.symbol.checkmark'))
              .fontSize(HosFontPx.title4)
              .fontColor([this.colors().accent])
          }
        }
        .width('100%')
        .padding({ top: 4, bottom: 12 })
      }
      .width('100%')
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .accessibilityText('降序')
      .onClick(() => {
        this.applySortOrder(SHELF_ORDER_DESC);
      })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  groupSheet() {
    Column({ space: HosSpacing.md }) {
      Text('新建标签')
            .fontSize(HosType.title4)
            .fontWeight(FontWeight.Medium)
      TextInput({ placeholder: '标签名称', text: this.groupDraft })
        .constraintSize({ minHeight: 44 })
        .onChange((value: string) => {
          this.groupDraft = value;
        })
      Row({ space: HosSpacing.md }) {
        Button('取消')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(this.colors().surfaceLow)
          .fontColor(this.colors().text)
          .onClick(() => {
            this.sheetMode = SHEET_NONE;
          })
        Button('保存')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(this.colors().accent)
          .enabled(this.groupDraft.trim().length > 0)
          .onClick(() => {
            this.createGroup();
          })
      }
      .width('100%')

      // 标签分组规则（离线自动归组，无网络、无 AI）：
      // 上游挂在标签管理 sheet 的「+」菜单里（GroupManageSheet.kt:172-183 的 tag_group_sync 项），
      // 本端复用现有的新建标签 sheet，不新造 group-manage 覆盖层。
      // 文案差异：上游 string tag_group_sync 是「同步标签分组」，这里按既有口径写「应用标签分组规则」。
      Button({ type: ButtonType.Normal, stateEffect: this.rules.length > 0 }) {
        Row() {
          Text('应用标签分组规则')
            .fontSize(HosType.body2)
          Blank()
          Text(this.rules.length.toString() + ' 条规则')
            .fontSize(HosType.caption)
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
      }
      .width('100%')
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .enabled(this.rules.length > 0)
      .opacity(this.rules.length > 0 ? 1 : 0.4)
      .accessibilityText('应用标签分组规则')
      .onClick(() => {
        this.viewModel.applyTagGroupRules();
        this.sheetMode = SHEET_NONE;
      })
      if (this.rules.length === 0) {
        AppText({
          text: '没有标签规则可应用——规则为空时点它不会改动任何标签。先「管理标签规则」加一条。',
          style: AppTextStyle.BODY_SMALL
        })
      }
      // 最小规则编辑面入口（上游是独立的 ui/tagGroupRule/ 页；这里只做：列表 / 新增 / 删除）
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Row() {
          Text('管理标签规则')
            .fontSize(HosType.body2)
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
      }
      .width('100%')
      .padding(HosSpacing.none)
      .backgroundColor(Color.Transparent)
      .accessibilityText('管理标签规则')
      .onClick(() => {
        this.openRulesSheet();
      })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  moveSheet() {
    Column({ space: HosSpacing.xs }) {
      Text('移动到标签')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
      ForEach(this.state.groups, (group: BookshelfGroupUi) => {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Row() {
            Text(group.groupName)
              .fontSize(HosType.body2)
          }
          .width('100%')
          .padding({ top: 12, bottom: 12 })
        }
        .width('100%')
        .padding(HosSpacing.none)
        .backgroundColor(Color.Transparent)
        .accessibilityText('移动到标签 ' + group.groupName)
        .onClick(() => {
          const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.MOVE_BOOKS_TO_GROUP);
          intent.bookUrls = this.moveTargetUrls;
          intent.groupId = group.groupId;
          this.dispatch(intent);
          this.sheetMode = SHEET_NONE;
        })
      }, (group: BookshelfGroupUi) => 'move_' + group.groupId.toString())
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 12, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  /**
   * 标签分组规则编辑面（最小实现；上游是 ui/tagGroupRule/ 的整页 + 编辑 sheet）。
   * 只做三件事：列出规则（List/ListItem）、新增（两个 TextInput + Button）、删除。
   * 规则语义见 help/book/BookExtensions.ets 的 applyTagGroupRules：正则命中书的标签 → 加进同名分组，只加不减。
   */
  @Builder
  rulesSheet() {
    Column({ space: HosSpacing.sm }) {
      Text('标签分组规则')
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
      AppText({
        text: '用正则匹配书的标签（书源标签 kind、或自定义标签），命中就加进同名标签；只加不减，手工分组保留。',
        style: AppTextStyle.BODY_SMALL
      })
      Row({ space: HosSpacing.sm }) {
        TextInput({ placeholder: '标签正则，如 科幻|玄幻', text: this.ruleDraftPattern })
          .layoutWeight(1)
          .constraintSize({ minHeight: 44 })
          .onChange((value: string) => {
            this.ruleDraftPattern = value;
          })
      }
      .width('100%')

      // 标签名：可直接输入新名，也可从已有标签里选（上游 pin 2e2c63c 的 TagGroupRuleEditSheet:123-131 只有输入框，
      // 本端加这个下拉是为了少造空组：手打错字会被 applyTagGroupRules 的 getByName→新建 变成一个空组）
      Row({ space: HosSpacing.sm }) {
        TextInput({ placeholder: '标签名（可直接输入新名）', text: this.ruleDraftGroupName })
          .layoutWeight(1)
          .constraintSize({ minHeight: 44 })
          .onChange((value: string) => {
            this.ruleDraftGroupName = value;
          })
        Button('已有标签')
          .height(44)
          .backgroundColor(this.colors().surfaceLow)
          .fontColor(this.colors().text)
          .accessibilityText('从已有标签里选')
          .bindMenu(this.groupNameMenuItems())
      }
      .width('100%')

      Button('添加规则')
        .width('100%')
        .height(44)
        .backgroundColor(this.colors().accent)
        .enabled(this.ruleDraftPattern.trim().length > 0 && this.ruleDraftGroupName.trim().length > 0)
        .onClick(() => {
          this.addRule();
        })

      if (this.rules.length === 0) {
        Text('还没有规则。没有规则时「应用标签分组规则」不会改动任何标签。')
            .fontSize(HosType.caption)
      } else {
        List({ space: HosSpacing.xs }) {
          ForEach(this.rules, (rule: TagGroupRule) => {
            ListItem() {
              this.ruleRow(rule)
            }
          }, (rule: TagGroupRule) => 'tag_rule_' + rule.id.toString())
        }
        .width('100%')
        .height(Math.min(56 * this.rules.length, 220))
      }

      Row({ space: HosSpacing.md }) {
        Button('应用标签分组规则')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(this.colors().accent)
          .enabled(this.rules.length > 0)
          .onClick(() => {
            this.viewModel.applyTagGroupRules();
            this.sheetMode = SHEET_NONE;
          })
        Button('关闭')
          .layoutWeight(1)
          .height(44)
          .backgroundColor(this.colors().surfaceLow)
          .fontColor(this.colors().text)
          .onClick(() => {
            this.sheetMode = SHEET_NONE;
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 16, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  tagSettingsSheet() {
    TagSettingsSheet({
      tagName: this.tagTitles()[this.editTagIndex] ?? '',
      ruleCount: this.rules.length,
      onRename: (name: string): void => {
        this.renameTag(name);
      },
      onDelete: (): void => {
        this.deleteTag();
      },
      onMove: (delta: number): void => {
        this.moveTag(delta);
      },
      onManageRules: (): void => {
        this.openRulesSheet();
      },
      onClose: (): void => {
        this.sheetMode = SHEET_NONE;
        this.editTagIndex = -1;
      }
    })
  }

  @Builder
  sheetContent() {
    if (this.sheetMode === SHEET_SORT) {
      this.sortSheet()
    } else if (this.sheetMode === SHEET_GROUP) {
      this.groupSheet()
    } else if (this.sheetMode === SHEET_MOVE) {
      this.moveSheet()
    } else if (this.sheetMode === SHEET_RULES) {
      this.rulesSheet()
    } else if (this.sheetMode === SHEET_TAG_SETTINGS) {
      this.tagSettingsSheet()
    }
  }

  @Builder
  ruleRow(rule: TagGroupRule) {
    Row({ space: HosSpacing.sm }) {
      Column({ space: HosSpacing.xs }) {
        Text(rule.pattern)
            .fontSize(HosType.body2)
        Text('→ ' + rule.groupName)
              .fontSize(HosType.caption)
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Button('删除')
        .height(36)
        .backgroundColor(this.colors().surfaceLow)
        .fontColor(this.colors().text)
        .accessibilityText('删除规则 ' + rule.pattern)
        .onClick(() => {
          this.deleteRule(rule);
        })
    }
    .width('100%')
    .padding({ top: 6, bottom: 6 })
  }

  build() {
    Column() {
      if (this.searchOpen) {
        this.searchRow()
      }
      this.tagStripRow()
      Stack({ alignContent: Alignment.Top }) {
        this.pager()
      }
      .width('100%')
      .layoutWeight(1)
      // 内容区长按 = 展开/收起内联筛选条（搜索图标的双行为：点击=全局搜索页、长按=即输即滤；
      // 卡片长按=批量模式，子组件手势优先，互不影响）
      .gesture(LongPressGesture().onAction(() => {
        this.toggleInlineSearch();
      }))
      if (this.state.editMode) {
        this.selectionSummary()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
    .bindSheet(this.sheetMode !== SHEET_NONE, this.sheetContent(), {
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.sheetMode = SHEET_NONE;
      }
    })
  }
}

/** 预览：书架页（@Preview 要求，规格 §任务 6；空架两态文案由数据驱动，此处取常态） */
@Preview
@Component
struct BookshelfScreenPreview {
  build() {
    Column() {
      BookshelfScreen({
        onOpenBook: (bookUrl: string, bookType: number): void => {
        },
        onOpenInfo: (bookUrl: string): void => {
        },
        onOpenShelfSearch: (): void => {
        },
        onOpenGlobalSearch: (): void => {
        },
        onOpenBookshelfManage: (groupId: number): void => {
        },
        onOpenBackup: (): void => {
        },
        onOpenReplaceRules: (): void => {
        },
        onOpenTxtTocRule: (): void => {
        },
        onOpenSourceSearch: (): void => {
        },
        onOpenSourceManage: (): void => {
        },
        onOpenWebServiceTab: (): void => {
        },
        onOpenImportBooks: (): void => {
        },
        onOpenImportRemoteBooks: (): void => {
        }
      })
    }
  }
}
