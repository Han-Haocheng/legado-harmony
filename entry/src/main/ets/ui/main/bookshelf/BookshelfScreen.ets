import { ReadTheme } from '../../../common/Constants';
import { WidgetColors } from '../../widget/WidgetTheme';
import { EmptyMessage } from '../../widget/components/EmptyMessage';
import { AppText, AppTextStyle } from '../../widget/components/AppText';
import { AppTabRow } from '../../widget/components/AppTabRow';
import { TagGroupRule } from '../../../data/entities/TagGroupRule';
import { BookshelfGridItem, BookshelfListItem } from './BookItem';
import { BookUiItem, BookshelfGroupUi } from './BookshelfModels';
import {
  BookshelfEffect, BookshelfEffectKind, BookshelfIntent, BookshelfIntentKind, BookshelfUiState
} from './BookshelfContract';
import {
  BookshelfViewModel, SHELF_ORDER_ASC, SHELF_ORDER_DESC, SHELF_SORT_ADDED, SHELF_SORT_AUTHOR,
  SHELF_SORT_DOUBLE, SHELF_SORT_LATEST, SHELF_SORT_MANUAL, SHELF_SORT_NAME, SHELF_SORT_TIME,
  shelfSortLabel
} from './BookshelfViewModel';
import { ListDataSource } from '../routes/ListDataSource';
import { HosFontPx, HosFontScale, HosRadius, HosType } from '../../theme/HosTokens';
import { AppTheme as KitTheme } from '@arkui-kit/md3';

/**
 * 书架页。上游：ui/main/bookshelf/BookshelfScreen.kt（1,889 行）
 *
 * 施工依据：docs/ui-spec-bookshelf.md **A 部分（骨架规格）** + docs/ui-hds-guidelines.md §9。
 * 视觉走**鸿蒙原生**（系统组件默认样式 + 本工程既有主题入口 WidgetColors），
 * **不复刻**上游 Material3 / Miuix / Mochi 三套皮肤（用户 2026-12-01 口径）。
 *
 * 结构（对齐上游 AppScaffold 骨架，A1）：
 *   Navigation.title(CustomBuilder)  顶栏：常态=分组名标题 / 编辑态=左侧 ✕ + 标题 + 「已选X本 · 共Y本」
 *   Navigation.menus(CustomBuilder)  顶栏右侧：常态=搜索 + ⋮（2 个）；编辑态=批量操作整组（5~6 个）
 *   内容区第一行 = 顶栏 bottomContent：搜索框（仅搜索态）在上、分组条在下
 *   分组条 = AppTabRow（上游同源组件，左对齐纯文字、可横滑、**不带数量**）
 *   内容区 = Swiper（上游 HorizontalPager）+ Refresh + Grid/List + LazyForEach（稳定 key = bookUrl）
 *   编辑态浮层 = 内容区顶部居中的浮动摘要卡（已选N本 · 共M本 + 分组名胶囊）
 *
 * 交互（A8）：
 *   点击书卡 = 进阅读器（按书类型由宿主分派，onOpenBook）；长按书卡 = 书籍详情页（onOpenInfo）
 *   搜索图标：点击 = 全局搜索页；长按 = 展开/收起内联筛选条（A2）
 *   ⋮ 菜单 = 「选择模式」等入口（A7）
 *
 * 尺寸来源（逐条可查）：
 *   网格间距 8×8、左右留白 8  → 上游 BookshelfScreen.kt:1785 / :1789-1790（用户任务书第 7 条）
 *   封面 5:7、书名居中 2 行    → 上游 BookItem.kt:286 / :139-150
 *   触控热区 40vp、图标 24vp    → docs/ui-hds-guidelines.md §2.3 / §2.4（SDK sysResource.js 实测）
 *
 * 颜色：一律走 this.colors()（= WidgetColors.of(readTheme)）。WidgetTheme 自 2026-12-01 起是
 *   ui/theme/HosTokens 的适配层：8 个语义角色全部委托 sys.color.*（同一资源 id 在 dark 分区被覆盖，
 *   所以系统切深色时组件自动跟随），护眼档 EYE 作为显式例外保留常量。
 *   本文件**不写任何 hex 字面量**（自检：grep -cE '#[0-9A-Fa-f]{6,8}' → 0），也不直接写 $r('sys.color.*')，
 *   语义名集中在 HosTokens 一处，改名只动一处。
 *
 * 数据口径全部走数据面：
 *   分组过滤/搜索 → data/repository/BookshelfQuery.ets；排序 → data/repository/BookshelfRepository.ets
 * 页面只做渲染与事件分发。
 */

/** 底部弹层：0 无 / 1 排序 / 2 新建分组 / 3 移到分组 */
const SHEET_NONE: number = 0;
const SHEET_SORT: number = 1;
const SHEET_GROUP: number = 2;
const SHEET_MOVE: number = 3;
/** 标签分组规则编辑面（本端最小实现；上游是独立的 ui/tagGroupRule/ 页） */
const SHEET_RULES: number = 4;

/** 编辑态批量操作（顶栏图标分派用；不把回调塞进 @Builder 参数） */
const EDIT_SELECT_ALL: number = 0;
const EDIT_INVERT: number = 1;
const EDIT_DOWNLOAD: number = 2;
const EDIT_MOVE: number = 3;
const EDIT_PRIVATE: number = 4;
const EDIT_DELETE: number = 5;

/** 触控热区：docs/ui-hds-guidelines.md §2.3「必须 40vp × 40vp，推荐 48vp」 */
const TOUCH: number = 40;
/** 顶栏图标：§2.4 ohos_id_navigation_bar_menu_icon_size = 24vp */
const ICON: number = 24;
/** 书架网格密度：上游 BookshelfScreen.kt:1785（左右 8dp）、:1789-1790（行/列间距 8dp） */
const GRID_GAP: number = 8;
const GRID_PAD: number = 8;
/**
 * 标题区左内边距。Navigation 的自定义 title builder **不带**任何左侧 inset，
 * 贴边时文字会被导航栏内容区裁掉左半（2026-12-01 设备截图实测）。
 * 取 HDS 页面边距 20vp（docs/ui-hds-guidelines.md §2.1）。
 */
const TITLE_PAD_LEFT: number = 20;
/** 分组条左内边距：让第一个标签的**文字**左边缘与标题对齐（标签自身还有 12vp 文字内边距） */
const STRIP_PAD_LEFT: number = TITLE_PAD_LEFT - 12;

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
  /** 内联筛选条（上游 isSearch；搜索图标长按展开） */
  @State searchOpen: boolean = false;
  /** 当前分组在分组条里的下标（0 = 全部） */
  @State groupIndex: number = 0;
  @State refreshing: boolean = false;
  @State sheetMode: number = SHEET_NONE;
  @State groupDraft: string = '';
  /** 标签分组规则（本端最小编辑面：规则列表 + 两个输入框） */
  @State rules: TagGroupRule[] = [];
  @State ruleDraftPattern: string = '';
  @State ruleDraftGroupName: string = '';
  /** 「选已有分组」下拉的候选（groupId > 0 的自定义分组名） */
  @State groupNames: string[] = [];
  @State moveTargetUrls: string[] = [];
  /** 网格列数（按宽度断点：<400 → 3，<600 → 4，否则 5） */
  @State columnCount: number = 3;
  @StorageLink('shelfSortCode') sortCode: number = SHELF_SORT_TIME;
  @StorageLink('shelfSortOrder') sortOrder: number = SHELF_ORDER_DESC;
  @StorageLink('shelfLayout') shelfLayout: number = 0;
  /** 其它页面（导入页、详情页、备份恢复）要求书架重读库的信号，MainNavigator.requestShelfRefresh 递增 */
  @StorageProp('shelfRefreshTick') @Watch('onShelfRefreshTick') refreshTick: number = 0;

  /** 点击书卡 → 进阅读器（宿主按 bookType 分派到阅读页 / 漫画页 / 朗读页） */
  onOpenBook: (bookUrl: string, bookType: number) => void = () => {};
  /** 长按书卡 → 书籍详情页（上游 BookshelfScreen.kt:1871-1883） */
  onOpenInfo: (bookUrl: string) => void = () => {};
  onOpenShelfSearch: () => void = () => {};
  /** 全局搜索页（上游搜索图标点击的默认去向） */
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
    };
    this.viewModel.onEffect = (effect: BookshelfEffect): void => {
      this.handleEffect(effect);
    };
    this.state.sort = this.sortCode;
    this.state.sortAscending = this.sortOrder === SHELF_ORDER_ASC;
    this.state.gridMode = this.shelfLayout === 0;
    this.viewModel.load();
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
  }

  private handleEffect(effect: BookshelfEffect): void {
    if (effect.kind === BookshelfEffectKind.SHOW_TOAST) {
      this.getUIContext().getPromptAction().showToast({ message: effect.message, duration: 1800 });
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

  // ---------------------------------------------------------------- 分组

  /** 可见分组 id（0 = 全部）：分组条与分页共用同一份顺序 */
  private visibleGroupIds(): number[] {
    const ids: number[] = [0];
    for (const group of this.state.groups) {
      if (group.visible) {
        ids.push(group.groupId);
      }
    }
    return ids;
  }

  /** 分组条标签：只有分组名，不带数量（上游 BookshelfScreen.kt:794-796） */
  private groupTitles(): string[] {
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

  /** 分组名胶囊的下拉菜单（上游 BookshelfScreen.kt:823-914 的分组菜单） */
  private groupMenuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    for (const group of this.state.groups) {
      if (!group.visible) {
        continue;
      }
      const gid: number = group.groupId;
      const item: MenuElement = {
        value: group.groupName,
        action: () => {
          this.selectGroupById(gid);
        }
      };
      items.push(item);
    }
    return items;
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

  /** 点击书卡：编辑态切换选中；否则直接进阅读器（上游 BookshelfScreen.kt:1862-1868） */
  private onTap(item: BookUiItem): void {
    if (this.state.editMode) {
      this.dispatch(BookshelfIntent.toggleBookSelection(item.bookUrl));
      return;
    }
    this.onOpenBook(item.bookUrl, item.type);
  }

  /** 长按书卡：编辑态切换选中；否则进详情页（上游 BookshelfScreen.kt:1871-1883） */
  private onLongPress(item: BookUiItem): void {
    if (this.state.editMode) {
      this.dispatch(BookshelfIntent.toggleBookSelection(item.bookUrl));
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

  /** 搜索图标长按：展开/收起内联筛选条（上游 BookshelfScreen.kt:570-583） */
  private toggleInlineSearch(): void {
    this.searchOpen = !this.searchOpen;
    const intent: BookshelfIntent = BookshelfIntent.of(BookshelfIntentKind.SET_SEARCH_MODE);
    intent.searchMode = this.searchOpen;
    this.dispatch(intent);
  }

  /** 编辑态批量操作分派（图标 onClick 只传编号，避免把回调塞进 @Builder 参数） */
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

  // ------------------------------------------------------------ 标签分组规则（最小编辑面）
  /** 打开「新建分组」sheet 前先取规则数：「应用标签分组规则」按规则数置灰，不让空规则静默成功 */
  private async openGroupSheet(): Promise<void> {
    await this.reloadRules();
    this.sheetMode = SHEET_GROUP;
  }

  private async openRulesSheet(): Promise<void> {
    await this.reloadRules();
    this.groupNames = await this.viewModel.bookGroupNames();
    this.sheetMode = SHEET_RULES;
  }

  /** 「选已有分组」菜单项：点一条把分组名填进输入框（输入框仍可手打新组名） */
  private groupNameMenuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    if (this.groupNames.length === 0) {
      items.push({ value: '（还没有自定义分组，可直接输入新组名）', action: () => {} });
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
      this.getUIContext().getPromptAction().showToast({ message: '分组名称不能为空', duration: 1500 });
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

  // ---------------------------------------------------------------- 顶栏

  /**
   * 顶栏标题。常态：分组名（上游 uiState.title）；编辑态：左侧 ✕ + 「书架」+「已选X本 · 共Y本」
   * （上游 BookshelfScreen.kt:1355-1370、BookshelfViewModel.kt:942-947）。
   */
  @Builder
  titleBar() {
    if (this.state.editMode) {
      Row({ space: KitTheme.spacing.xs }) {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          SymbolGlyph($r('sys.symbol.xmark'))
            .fontSize(ICON)
            .fontColor([this.colors().text])
        }
        .width(TOUCH)
        .height(TOUCH)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(TOUCH / 2)
        .accessibilityText('退出选择模式')
        .onClick(() => {
          this.dispatch(BookshelfIntent.of(BookshelfIntentKind.EXIT_EDIT_MODE));
        })

        Column({ space: KitTheme.spacing.xs }) {
          Text('书架')
            .fontSize(HosFontScale.px(17))
            .fontWeight(FontWeight.Medium)
            .fontColor(this.colors().text)
            .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
          Text('已选' + this.state.selectedBookUrls.length.toString() + '本 · 共'
            + this.state.books.length.toString() + '本')
            .fontSize(HosFontScale.px(11))
            .fontColor(this.colors().subText)
        }
        .alignItems(HorizontalAlign.Start)
      }
      .alignItems(VerticalAlign.Center)
      .padding({ left: TITLE_PAD_LEFT, right: 8 })
    } else {
      Column({ space: KitTheme.spacing.xs }) {
        Text(this.currentGroupName())
          .fontSize(HosType.title4)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.state.searchKey.length > 0) {
          Text('筛选：' + this.state.searchKey)
            .fontSize(HosFontScale.px(11))
            .fontColor(this.colors().subText)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .padding({ left: TITLE_PAD_LEFT, right: 8 })
    }
  }

  /** 顶栏右侧动作区：常态 2 个（搜索 + ⋮），编辑态整组批量操作（上游 BookshelfScreen.kt:611-682、1372-1381） */
  @Builder
  actionBar() {
    Row() {
      if (this.state.editMode) {
        this.editAction($r('sys.symbol.checkmark_square'), '全选', EDIT_SELECT_ALL)
        this.editAction($r('sys.symbol.arrow_left_arrow_right'), '反选', EDIT_INVERT)
        this.editAction($r('sys.symbol.arrow_down_to_line'), '下载', EDIT_DOWNLOAD)
        this.editAction($r('sys.symbol.folder_badge_plus'), '移入分组', EDIT_MOVE)
        if (this.state.privateEnabled) {
          this.editAction($r('sys.symbol.lock'), '标记为私密', EDIT_PRIVATE)
        }
        this.editAction($r('sys.symbol.trash'), '删除选中', EDIT_DELETE)
      } else {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(ICON)
            .fontColor([this.colors().text])
        }
        .width(TOUCH)
        .height(TOUCH)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(TOUCH / 2)
        .accessibilityText('搜索书架，长按展开筛选')
        .onClick(() => {
          // 上游默认：点击 = 进全局搜索页（BookshelfScreen.kt:1373-1379）
          this.onOpenGlobalSearch();
        })
        .gesture(LongPressGesture().onAction(() => {
          // 上游：长按 = 展开内联筛选条（BookshelfScreen.kt:570-583）
          this.toggleInlineSearch();
        }))

        Button({ type: ButtonType.Normal, stateEffect: false }) {
          SymbolGlyph($r('sys.symbol.ellipsis_circle'))
            .fontSize(ICON)
            .fontColor([this.colors().text])
        }
        .width(TOUCH)
        .height(TOUCH)
        .padding(0)
        .backgroundColor(Color.Transparent)
        .borderRadius(TOUCH / 2)
        .accessibilityText('更多菜单')
        .bindMenu([
          {
            value: '选择模式',
            action: () => {
              this.dispatch(BookshelfIntent.of(BookshelfIntentKind.TOGGLE_EDIT_MODE));
            }
          },
          {
            value: '搜索书架',
            action: () => {
              this.onOpenShelfSearch();
            }
          },
          {
            value: '导入本地书籍',
            action: () => {
              this.onOpenImportBooks();
            }
          },
          {
            value: '导入远程书籍（WebDAV）',
            action: () => {
              this.onOpenImportRemoteBooks();
            }
          },
          {
            value: '新建分组',
            action: () => {
              this.openGroupSheet();
            }
          },
          {
            value: '排序方式',
            action: () => {
              this.sheetMode = SHEET_SORT;
            }
          },
          {
            value: '切换布局',
            action: () => {
              this.toggleLayout();
            }
          },
          {
            value: '书架管理',
            action: () => {
              this.onOpenBookshelfManage(this.state.currentGroupId === 0 ? -1 : this.state.currentGroupId);
            }
          },
          {
            value: '备份与恢复',
            action: () => {
              this.onOpenBackup();
            }
          },
          {
            value: '替换净化',
            action: () => {
              this.onOpenReplaceRules();
            }
          },
          {
            value: 'TXT 分章规则',
            action: () => {
              this.onOpenTxtTocRule();
            }
          },
          {
            value: '搜书',
            action: () => {
              this.onOpenSourceSearch();
            }
          },
          {
            value: '书源管理',
            action: () => {
              this.onOpenSourceManage();
            }
          },
          {
            value: 'Web 服务',
            action: () => {
              this.onOpenWebServiceTab();
            }
          }
        ])
      }
    }
    .padding({ right: 4 })
  }

  /** 编辑态单个批量操作图标（Button 承载 = 天然可聚焦，docs/ui-baseline §5.5） */
  @Builder
  editAction(icon: Resource, label: string, action: number) {
    Button({ type: ButtonType.Normal, stateEffect: false }) {
      SymbolGlyph(icon)
        .fontSize(ICON)
        .fontColor([action === EDIT_DELETE ? this.colors().danger : this.colors().text])
    }
    .width(TOUCH)
    .height(TOUCH)
    .padding(0)
    .backgroundColor(Color.Transparent)
    .borderRadius(TOUCH / 2)
    .accessibilityText(label)
    .onClick(() => {
      this.runEditAction(action);
    })
  }

  // ---------------------------------------------------------------- 顶栏下沿

  /** 内联筛选条（上游 bottomContent 4a：搜索框在分组条之上） */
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

  /** 分组条（上游 bottomContent 4b）：左对齐纯文字、可横滑、不带数量 */
  @Builder
  groupStrip() {
    // 上游：分组条只受「分组样式」控制（BookshelfScreen.kt:785），本端没有该设置项（恒为「标签」），
    // 所以只要页面在就显示，只有一个「全部」时也显示（与上游一致）。
    Row() {
      AppTabRow({
        titles: this.groupTitles(),
        selectedIndex: this.groupIndex,
        scrollable: true,
        onSelect: (index: number) => {
          this.selectGroupIndex(index);
        }
      })
    }
    .width('100%')
    .padding({ left: STRIP_PAD_LEFT, right: 8 })
  }

  private selectGroupIndex(index: number): void {
    if (index === this.groupIndex) {
      return;
    }
    this.groupIndex = index;
    this.swiperController.changeIndex(index, true);
    this.applyGroupIndex(index);
  }

  // ---------------------------------------------------------------- 内容区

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

  /** 编辑态浮动摘要卡（上游 BookshelfScreen.kt:1199-1306）：顶部居中，叠在内容区之上 */
  @Builder
  selectionSummary() {
    Row({ space: KitTheme.spacing.xs }) {
      Button({ type: ButtonType.Normal, stateEffect: false }) {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(HosFontPx.body1)
          .fontColor([this.colors().subText])
      }
      .width(28)
      .height(28)
      .padding(0)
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

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Text(this.currentGroupName())
          .fontSize(HosFontScale.px(11))
          .fontColor(this.colors().subText)
          .padding({ left: 8, right: 8, top: 2, bottom: 2 })
      }
      .padding(0)
      // 分组胶囊里的 11fp 文字在 1.6× 下约 17.6fp，加内边距后 24 装不下 → 最小高度
      .constraintSize({ minHeight: 24 })
      .backgroundColor(this.colors().surfaceLow)
      .borderRadius(KitTheme.radius.md)
      .accessibilityText('切换分组')
      .bindMenu(this.groupMenuItems())
    }
    .padding({ left: 6, right: 6, top: 4, bottom: 4 })
    .margin({ top: 6 })
    .borderRadius(HosRadius.card)
    .backgroundColor(this.colors().surface)
    .border({ width: 1, color: this.colors().outline })
    .alignItems(VerticalAlign.Center)
  }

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
        }
      })
    }
  }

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
        }
      })
    }
  }

  @Builder
  gridContent(gid: number) {
    Grid() {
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
    List() {
      LazyForEach(this.sourceFor(gid), (obj: Object) => {
        this.listCell(obj as BookUiItem)
      }, (obj: Object) => (obj as BookUiItem).bookUrl)
    }
    .width('100%')
    .layoutWeight(1)
    .divider({ strokeWidth: 0.5, color: this.colors().outline })
    .scrollBar(BarState.Off)
  }

  @Builder
  bookArea(gid: number) {
    Refresh({ refreshing: $$this.refreshing }) {
      if (this.sourceFor(gid).totalCount() === 0) {
        if (this.state.searchKey.length > 0) {
          EmptyMessage({
            text: '没有书籍，尝试全局搜索',
            detail: '',
            actionText: '全局搜索',
            onAction: () => {
              this.onOpenGlobalSearch();
            }
          })
        } else {
          EmptyMessage({
            text: '书架还空着，先去搜索书籍或从发现里添加吧！',
            detail: '',
            actionText: '',
            onAction: () => {
            }
          })
        }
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
    Column({ space: KitTheme.spacing.xs }) {
      AppText({ text: '排序方式', style: AppTextStyle.TITLE_SMALL })
      ForEach(SHELF_SORT_OPTIONS, (code: number) => {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Row() {
            AppText({ text: shelfSortLabel(code), style: AppTextStyle.BODY_MEDIUM })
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
        .padding(0)
        .backgroundColor(Color.Transparent)
        .accessibilityText('排序 ' + shelfSortLabel(code))
        .onClick(() => {
          this.applySort(code);
        })
      }, (code: number) => 'sort_' + code.toString())

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Row() {
          AppText({ text: '升序', style: AppTextStyle.BODY_MEDIUM })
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
      .padding(0)
      .backgroundColor(Color.Transparent)
      .accessibilityText('升序')
      .onClick(() => {
        this.applySortOrder(SHELF_ORDER_ASC);
      })

      Button({ type: ButtonType.Normal, stateEffect: false }) {
        Row() {
          AppText({ text: '降序', style: AppTextStyle.BODY_MEDIUM })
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
      .padding(0)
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
    Column({ space: KitTheme.spacing.md }) {
      AppText({ text: '新建分组', style: AppTextStyle.TITLE_SMALL })
      TextInput({ placeholder: '分组名称', text: this.groupDraft })
        .constraintSize({ minHeight: 44 })
        .onChange((value: string) => {
          this.groupDraft = value;
        })
      Row({ space: KitTheme.spacing.md }) {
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
      // 上游挂在分组管理 sheet 的「+」菜单里（GroupManageSheet.kt:172-183 的 tag_group_sync 项），
      // 本端复用现有的新建分组 sheet，不新造 group-manage 覆盖层。
      // 文案差异：上游 string tag_group_sync 是「同步标签分组」，这里按派工要求写「应用标签分组规则」。
      Button({ type: ButtonType.Normal, stateEffect: this.rules.length > 0 }) {
        Row() {
          AppText({ text: '应用标签分组规则', style: AppTextStyle.BODY_MEDIUM })
          Blank()
          AppText({ text: this.rules.length.toString() + ' 条规则', style: AppTextStyle.LABEL_SMALL })
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
      }
      .width('100%')
      .padding(0)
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
          text: '没有标签规则可应用——规则为空时点它不会改动任何分组。先「管理标签规则」加一条。',
          style: AppTextStyle.BODY_SMALL
        })
      }
      // 最小规则编辑面入口（上游是独立的 ui/tagGroupRule/ 页；这里只做：列表 / 新增 / 删除）
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        Row() {
          AppText({ text: '管理标签规则', style: AppTextStyle.BODY_MEDIUM })
        }
        .width('100%')
        .padding({ top: 12, bottom: 12 })
      }
      .width('100%')
      .padding(0)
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
    Column({ space: KitTheme.spacing.xs }) {
      AppText({ text: '移动到分组', style: AppTextStyle.TITLE_SMALL })
      ForEach(this.state.groups, (group: BookshelfGroupUi) => {
        Button({ type: ButtonType.Normal, stateEffect: false }) {
          Row() {
            AppText({ text: group.groupName, style: AppTextStyle.BODY_MEDIUM })
          }
          .width('100%')
          .padding({ top: 12, bottom: 12 })
        }
        .width('100%')
        .padding(0)
        .backgroundColor(Color.Transparent)
        .accessibilityText('移动到分组 ' + group.groupName)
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
    Column({ space: KitTheme.spacing.sm }) {
      AppText({ text: '标签分组规则', style: AppTextStyle.TITLE_SMALL })
      AppText({
        text: '用正则匹配书的标签（书源标签 kind、或自定义标签），命中就加进同名分组；只加不减，手工分组保留。',
        style: AppTextStyle.BODY_SMALL
      })
      Row({ space: KitTheme.spacing.sm }) {
        TextInput({ placeholder: '标签正则，如 科幻|玄幻', text: this.ruleDraftPattern })
          .layoutWeight(1)
          .constraintSize({ minHeight: 44 })
          .onChange((value: string) => {
            this.ruleDraftPattern = value;
          })
      }
      .width('100%')

      // 分组名：可直接输入新名，也可从已有分组里选（上游 pin 2e2c63c 的 TagGroupRuleEditSheet:123-131 只有输入框，
      // 本端加这个下拉是为了少造空组：手打错字会被 applyTagGroupRules 的 getByName→新建 变成一个空组）
      Row({ space: KitTheme.spacing.sm }) {
        TextInput({ placeholder: '分组名（可直接输入新名）', text: this.ruleDraftGroupName })
          .layoutWeight(1)
          .constraintSize({ minHeight: 44 })
          .onChange((value: string) => {
            this.ruleDraftGroupName = value;
          })
        Button('已有分组')
          .height(44)
          .backgroundColor(this.colors().surfaceLow)
          .fontColor(this.colors().text)
          .accessibilityText('从已有分组里选')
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
        AppText({ text: '还没有规则。没有规则时「应用标签分组规则」不会改动任何分组。', style: AppTextStyle.BODY_SMALL })
      } else {
        List({ space: KitTheme.spacing.xs }) {
          ForEach(this.rules, (rule: TagGroupRule) => {
            ListItem() {
              this.ruleRow(rule)
            }
          }, (rule: TagGroupRule) => 'tag_rule_' + rule.id.toString())
        }
        .width('100%')
        .height(Math.min(56 * this.rules.length, 220))
      }

      Row({ space: KitTheme.spacing.md }) {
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
  sheetContent() {
    if (this.sheetMode === SHEET_SORT) {
      this.sortSheet()
    } else if (this.sheetMode === SHEET_GROUP) {
      this.groupSheet()
    } else if (this.sheetMode === SHEET_MOVE) {
      this.moveSheet()
    } else if (this.sheetMode === SHEET_RULES) {
      this.rulesSheet()
    }
  }

  @Builder
  ruleRow(rule: TagGroupRule) {
    Row({ space: KitTheme.spacing.sm }) {
      Column({ space: KitTheme.spacing.xs }) {
        AppText({ text: rule.pattern, style: AppTextStyle.BODY_MEDIUM })
        AppText({ text: '→ ' + rule.groupName, style: AppTextStyle.LABEL_MEDIUM })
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
    Navigation() {
      Column() {
        if (this.searchOpen) {
          this.searchRow()
        }
        this.groupStrip()
        Stack({ alignContent: Alignment.Top }) {
          this.pager()
          if (this.state.editMode) {
            this.selectionSummary()
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
    }
    .title(this.titleBar)
    .titleMode(NavigationTitleMode.Mini)
    .hideBackButton(true)
    .hideToolBar(true)
    .menus(this.actionBar)
    .mode(NavigationMode.Stack)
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