import { ReadTheme } from '../../../common/Constants';
import { uiObserver } from '@kit.ArkUI';
import { AppModule } from '../../../di/AppModule';
import { BookSource } from '../../../data/entities/BookSource';
import { BookSourceType } from '../../../constant/BookSourceType';
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import type { ConfigValue } from '../../../help/config/ConfigPrefs';
import { BookSourceGroup } from '../../../data/repository/BookSourceRepository';
import { MainNavigator } from '../MainNavigator';
import { ShellScroller } from '../FloatingTabBar';
import { BookSourceEditParam, ExploreShowParam, ROUTE_BOOK_SOURCE_EDIT, ROUTE_EXPLORE_SHOW, ROUTE_SEARCH, ROUTE_SOURCE_LOGIN, SearchParam, SourceLoginParam } from '../MainNavKey';
import { Logger } from '../../../utils/AppLog';
import { ListDataSource } from '../routes/ListDataSource';
import { HosColors, HosRadius, HosType, HosSpacing, HosSizes } from '../../theme/HosTokens';
import { ShellFeedback } from '../../shell/ShellFeedback';
import { ShellMenuController } from '../../shell/ShellMenuController';
import { BookSourceImportSheet } from './BookSourceImportSheet';
import { AppToast } from '../../common';
import { AppCheckbox } from '../../widget/components/AppCheckbox';
import { SearchScope } from '../../book/search/SearchScope';

/**
 * 发现页签屏（issue #172 UI 重设计 W2 批 B 规格 v1 §4.6；2026-12-13 用户复测反馈重写，issue #183）。
 *
 * 布局（2026-12-13 二次重写：搜索入口上收顶栏，主体回归纯列表）：
 *   - SideBarContainer（Embed，API 8+ 标准容器）：侧栏 = 源分组列表（全部 / 各分组 / 未分组），
 *     主体 = 当前分组下的书源列表。显式 showSideBar(true)：官方 Embed 规则「设置了 showSideBar
 *     时以其为准」，防手机窄窗（容器宽 < minContentWidth + minSideBarWidth 默认值）时侧栏被自动隐藏。
 *   - 搜索入口 = 顶栏（2026-12-13 用户复测反馈①：搜索框不得在主体顶部）。本屏只注册菜单键
 *     'open_explore_search'（ShellMenuController.FIND_MENU_KEYS 单源），图标/文案/点击接由
 *     pages/Index.ets 顶栏渲染：sys.symbol.magnifyingglass（与书架搜索图标同一官方符号），
 *     点击 ShellMenuController.invokeFind → 路由 push 全局搜索二级页 ROUTE_SEARCH
 *     （GlobalSearchScreen 聚焦发现域）。HDS 口径（ux-design search-0000001956852741 §如何使用_7）：
 *     「搜索栏通常放置在窗口顶部，与标题栏合一，可展开搜索框或折叠为搜索图标」——入口取
 *     折叠图标形态（与书架页签一致），目标页为标准二级页（NavDestination 默认转场）。
 *   - 源卡片（2026-12-14 issue #267 三修订；#281 增补元信息行）：主行=书源名，名字下补一行
 *     「可用/停用」+「书源类型」（bookSourceType 既有字段读库；停用源以文字标出）；
 *     右侧 ⋮ 操作锚 SymbolGlyph(sys.symbol.ellipsis_circle)
 *     （Index.ets:133 书架顶栏同语义三点菜单先例）：受控 bindMenu(isShow, MenuElement[])，
 *     七项=置顶/编辑/搜索/登录/启停/刷新/删除（#281-2 启停=setEnabled 既有实现复用），
 *     登录项按源含登录URL条件显隐；置顶=DAO @Transaction moveToTop（customOrder=minOrder-1，
 *     任务公式 updateCustomOrder(source, minOrder-1) 的既有唯一实现，ExploreRepository 同款调用），
 *     成功后 loadAll() 重读库刷新列表（issue #280；上游 Room Flow 数据变更自动重发的可见效果等价）；
 *     刷新=clearExploreKindsCache；删除走确认弹窗（arkui showAlertDialog，原书源管理页同款
 *     形态——该页本体已随 #281-3 移除）；搜索=searchEntryDomain+scopeRaw 进全局搜索发现域
 *     （GlobalSearchScreen.ets:160-162 先例，无词带范围分支由本 PR 在其 aboutToAppear 补齐）。
 *   - 批量模式（issue #282）：入口 = 顶栏 ⋮「批量管理」或长按源卡片（长按并选中触发行）。
 *     功能行 = ✕ 退出 / 计数（已选X · 共Y）/ 全选 / 反选 / 启用 / 停用 / 删除，对齐书架 #262
 *     定稿（官方符号 + 40vp 热区 + 无障碍文本；计数上收壳层标题 shellTabTitle）；
 *     勾选态 = AppCheckbox（书架 BookItem editMode 同款形态）；批量动作复用既有
 *     deleteMany / setEnabledBatch；残留防护 = onVisibleAreaChange（切页签）+
 *     UIObserver navDestinationUpdate（进二级页 ON_HIDDEN）双通道重置（书架同款）；
 *     点分组切换清空已选（可见集已变）。
 *   - 书源导入（issue #296）：顶栏 ⋮「导入书源」→ 四路径弹层（网址/剪贴板/扫码/本地文件），
 *     复用 service/BookSourceImport 唯一解析/写入链，成功后 requestSourcesRefresh 重读本屏。
 *   - 选中分组持久化（2026-12-13 用户令，issue #183）：点选即存 AppConfigStore settings 单存储
 *     （键 explore_selected_group，与书架 shelfLayout/shelfSort 同一存储），冷启在 loadAll 恢复；
 *     持久化值失效（分组被删 / 无分组）回落默认「全部」并清键，不摆假选中。
 *
 * 数据面零改动（不新增表、不新增查询）：来源列表 = AppModule.bookSources.getAll()（#281-1
 * 改全量口径：含停用源，配合「可用/停用」列与启停操作；启用序仍为 custom_order asc，
 * getAll/getAllEnabled 同序）；分组名清单 = AppModule.bookSources.allGroups()；
 * 分组成员判定 = BookSource.hasGroup(group)（1:1 面，上游 BookSource.getGroupSet 语义）；
 * 「全部 / 未分组」为侧栏伪分组，未分组 = 分组串为 null/空白，计数由本屏用同一条列表现算，
 * 与主体列表（全量源）口径一致。
 * 可用来源进 ROUTE_EXPLORE_SHOW，不可用来源弹规则说明（不摆假内容）。
 *
 * 令牌：HosTokens 过渡层（用户裁决 4，W1 口径）；侧栏宽度用百分比（'30%'）+
 * HosSizes 值位（最小 120 / 最大 240），HDS 组件样式用内置默认。
 */

/** 说明弹层（不可进书单的来源）。上游 ExploreScreen 的 ModalBottomSheet 等价物。 */
const SHEET_NONE: number = 0;
const SHEET_RULE: number = 1;
/** 导入书源弹层（#296）：网址/剪贴板/扫码/本地文件四路径，上游 BookSourceScreen ⋮ 三导入项等价物 */
const SHEET_IMPORT: number = 2;

/** 侧栏伪分组键：'' = 全部；'__ungrouped__' = 未分组；其余 = allGroups() 返回的分组名 */
const GROUP_KEY_ALL: string = '';
const GROUP_KEY_UNGROUPED: string = '__ungrouped__';

/** 选中分组的持久化键（AppConfigStore settings 单存储；值 = 侧栏 GroupRow.key，'' = 全部） */
const KEY_SELECTED_GROUP: string = 'explore_selected_group';

class ExploreSource {
  url: string = '';
  name: string = '';
  group: string = '';
  hasExploreRule: boolean = false;
  exploreEnabled: boolean = false;
  exploreUrl: string = '';
  /** 是否可用（#281-1）：source.enabled，停用源在列表里以「停用」标出 */
  enabled: boolean = false;
  /** 书源类型文案（#281-1）：bookSourceType 既有字段 → 文本/音频/图片/文件/视频 */
  typeText: string = '';

  /** 上游 BookSourceType 常量 → 中文文案；未知值落「未知」不摆假 */
  static typeLabel(type: number | null | undefined): string {
    if (type === null || type === undefined || type === BookSourceType.default) {
      return '文本';
    }
    if (type === BookSourceType.audio) {
      return '音频';
    }
    if (type === BookSourceType.image) {
      return '图片';
    }
    if (type === BookSourceType.file) {
      return '文件';
    }
    if (type === BookSourceType.video) {
      return '视频';
    }
    return '未知';
  }

  static of(source: BookSource): ExploreSource {
    const item: ExploreSource = new ExploreSource();
    item.url = source.bookSourceUrl;
    item.name = source.bookSourceName.length > 0 ? source.bookSourceName : source.bookSourceUrl;
    const group: string | null | undefined = source.bookSourceGroup;
    item.group = group === null || group === undefined ? '' : group;
    const exploreUrl: string | null | undefined = source.exploreUrl;
    item.exploreUrl = exploreUrl === null || exploreUrl === undefined ? '' : exploreUrl;
    item.hasExploreRule = item.exploreUrl.trim().length > 0;
    item.exploreEnabled = source.enabledExplore === true;
    item.enabled = source.enabled === true;
    item.typeText = ExploreSource.typeLabel(source.bookSourceType);
    return item;
  }
}

/** 侧栏分组行：伪分组（全部/未分组）与 allGroups() 的分组名统一成一种行模型 */
class GroupRow {
  key: string = '';
  label: string = '';
  count: number = 0;
}

@Component
export struct FindScreen {
  @StorageProp('readTheme') theme: number = ReadTheme.LIGHT;
  /** 备份恢复写入书源后要求本屏重读库的信号（MainNavigator.requestSourcesRefresh 递增，issue #190） */
  @StorageProp('sourcesRefreshTick') @Watch('onSourcesRefreshTick') refreshTick: number = 0;
  @State loading: boolean = true;
  @State loadError: string = '';
  @State selectedKey: string = GROUP_KEY_ALL;
  @State groupRows: GroupRow[] = [];
  @State total: number = 0;
  @State disabledCount: number = 0;
  @State withRule: number = 0;
  @State shown: number = 0;
  @State sheetMode: number = SHEET_NONE;
  @State sheetSource: ExploreSource | null = null;
  /** ⋮ 菜单当前锚定的源 url（'' = 无打开菜单；受控 bindMenu 条件位，同屏只开一个菜单） */
  @State menuTargetUrl: string = '';
  /** 批量模式（#282）：true = 功能行 + 勾选态生效；进入 = 顶栏 ⋮「批量管理」或长按源卡片 */
  @State batchMode: boolean = false;
  /** 批量已选 url 集（重赋新数组触发重渲染；本屏所有可见行都可选） */
  @State selectedUrls: string[] = [];
  /** NavDestination 状态监听（书架同款）：进二级页 ON_HIDDEN 时重置批量态（残留防护②） */
  private navDestCallback: ((info: uiObserver.NavDestinationInfo) => void) | undefined = undefined;
  /** 当前分组可见行（批量全选/反选/启停/删除的动作面；applyGroup 刷新，非响应式字段） */
  private visibleRows: ExploreSource[] = [];

  private all: ExploreSource[] = [];
  private rawByUrl: Map<string, BookSource> = new Map<string, BookSource>();
  private source: ListDataSource = new ListDataSource([]);
  /** 侧栏滚动控制器：恢复持久化分组时 scrollToIndex 定位（官方 List 滚动形态，BookTocScreen 同款） */
  private groupScroller: Scroller = new Scroller();
  /** 恢复定位的目标行下标：分组行渲染完成后由 setTimeout 消费（数据刚换，直接滚按旧下标） */
  private pendingGroupScrollIndex: number = -1;

  aboutToAppear(): void {
    this.loadAll();
    ShellMenuController.setFindHandler((menuKey: string): void => {
      this.runMenuKey(menuKey);
    });
    // 残留防护②（书架 BookshelfScreen 同款）：进二级页主页目的地 ON_HIDDEN → 批量态归零
    this.navDestCallback = (info: uiObserver.NavDestinationInfo): void => {
      if (info.state === uiObserver.NavDestinationState.ON_HIDDEN && this.batchMode) {
        this.exitBatchMode();
      }
    };
    this.getUIContext().getUIObserver().on('navDestinationUpdate', this.navDestCallback);
  }

  aboutToDisappear(): void {
    ShellMenuController.clearFindHandler();
    if (this.navDestCallback !== undefined) {
      this.getUIContext().getUIObserver().off('navDestinationUpdate', this.navDestCallback);
      this.navDestCallback = undefined;
    }
  }

  /** 备份恢复/书源导入后重读库（等价上游 FlowEventBus 书源刷新事件，issue #190） */
  onSourcesRefreshTick(propName: string): void {
    // 数据集可能整体变化：先清批量已选（防残留）再重读
    this.clearSelection();
    this.loadAll();
  }

  private textColor(): ResourceColor {
    return HosColors.textPrimary;
  }

  private subColor(): ResourceColor {
    return HosColors.textSecondary;
  }

  private async loadAll(): Promise<void> {
    try {
      const sources: BookSource[] = await AppModule.bookSources.getAll();
      const items: ExploreSource[] = [];
      this.rawByUrl = new Map<string, BookSource>();
      let withRule: number = 0;
      let disabled: number = 0;
      for (const raw of sources) {
        const item: ExploreSource = ExploreSource.of(raw);
        if (item.hasExploreRule) {
          withRule = withRule + 1;
        }
        if (!item.enabled) {
          disabled = disabled + 1;
        }
        items.push(item);
        this.rawByUrl.set(item.url, raw);
      }
      // 显示序 = 读库序（issue #280，替换原名称 localeCompare 重排）：getAll/getAllEnabled 同按
      // custom_order ASC 返回（BookSourceRepositoryImpl.ets），与上游 BookSourceDao.kt:23/79 及
      // 发现屏取数链 flowExplore/flowGroupExplore 的 order by customOrder asc 同款；
      // #281-1 起本屏读全量（含停用源），置顶（customOrder=minOrder-1）后读库首位即列表首位。
      this.all = items;
      this.total = items.length;
      this.disabledCount = disabled;
      this.withRule = withRule;
      this.groupRows = await this.buildGroupRows();
      this.loadError = '';
      this.restoreSelectedGroup();
      this.applyGroup(this.selectedKey);
      this.scheduleGroupScroll();
      // B1 复测支撑（issue #183）：hilog 过滤 FindScreen.load——ok 行 = 读库成功（total=0 即导入未成功/无启用源），failed 行 = 读库异常；selectedKey = 持久化恢复后的选中分组（写→读回环读数）
      Logger.info('FindScreen.load ok: total=' + this.total.toString() + ' withRule=' + withRule.toString()
        + ' shown=' + this.shown.toString() + ' selectedKey=' + this.selectedKey);
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('FindScreen.load failed: ' + message);
      this.loadError = '读取书源失败：' + message;
    } finally {
      this.loading = false;
    }
  }

  /**
   * 冷启恢复选中分组：读 settings 单存储（与写入同文件），对 groupRows 校验存在性；
   * 失效（分组被删 / 键损坏）回落默认「全部」并清键，不摆假选中。
   */
  private restoreSelectedGroup(): void {
    let saved: string = '';
    if (AppConfigStore.initialized) {
      const raw: ConfigValue | undefined = AppConfigStore.preferences.get(KEY_SELECTED_GROUP);
      saved = typeof raw === 'string' ? raw : '';
    }
    let exists: boolean = false;
    for (const row of this.groupRows) {
      if (row.key === saved) {
        exists = true;
        break;
      }
    }
    if (exists) {
      this.selectedKey = saved;
    } else {
      if (saved.length > 0 && AppConfigStore.initialized) {
        Logger.warn('FindScreen.restoreSelectedGroup stale, fallback to ALL: ' + saved);
        AppConfigStore.remove(KEY_SELECTED_GROUP);
      }
      this.selectedKey = GROUP_KEY_ALL;
    }
    // 写→读回环读数（issue #183）：stored=存值 restored=读值（=恢复选中项） rows=校验用的分组行数
    Logger.info('FindScreen.groupRestore: stored=' + saved + ' restored=' + this.selectedKey
      + ' rows=' + this.groupRows.length.toString());
  }

  /** 恢复选中后把侧栏滚动定位到该行（官方 scrollToIndex；行渲染完再滚，等价 BookTocScreen 延迟一帧） */
  private scheduleGroupScroll(): void {
    let index: number = -1;
    for (let i: number = 0; i < this.groupRows.length; i++) {
      if (this.groupRows[i].key === this.selectedKey) {
        index = i;
        break;
      }
    }
    this.pendingGroupScrollIndex = index;
    if (index >= 0) {
      setTimeout(() => {
        this.applyPendingGroupScroll();
      }, 0);
    }
  }

  private applyPendingGroupScroll(): void {
    const target: number = this.pendingGroupScrollIndex;
    this.pendingGroupScrollIndex = -1;
    if (target >= 0 && target < this.groupRows.length) {
      this.groupScroller.scrollToIndex(target);
    }
  }

  /**
   * 侧栏分组行：全部 + allGroups() 的分组名（全量源计数现算，#281-1）+ 未分组（有才显示）。
   * 分组名清单来自 book_sources.book_source_group 列的派生投影（allGroups），计数用本屏
   * 已加载的全量源列表现算，保证与主体列表口径一致（allGroups.count 也是全量口径）。
   */
  private async buildGroupRows(): Promise<GroupRow[]> {
    const rows: GroupRow[] = [];
    const allRow: GroupRow = new GroupRow();
    allRow.key = GROUP_KEY_ALL;
    allRow.label = '全部';
    allRow.count = this.total;
    rows.push(allRow);
    const groups: BookSourceGroup[] = await AppModule.bookSources.allGroups();
    let ungrouped: number = 0;
    const groupCounts: Map<string, number> = new Map<string, number>();
    for (const item of this.all) {
      if (item.group.trim().length === 0) {
        ungrouped = ungrouped + 1;
        continue;
      }
      const raw: BookSource | undefined = this.rawByUrl.get(item.url);
      if (raw === undefined) {
        continue;
      }
      for (const group of groups) {
        if (raw.hasGroup(group.groupName)) {
          const current: number | undefined = groupCounts.get(group.groupName);
          groupCounts.set(group.groupName, current === undefined ? 1 : current + 1);
        }
      }
    }
    for (const group of groups) {
      const row: GroupRow = new GroupRow();
      row.key = group.groupName;
      row.label = group.groupName;
      const count: number | undefined = groupCounts.get(group.groupName);
      row.count = count === undefined ? 0 : count;
      rows.push(row);
    }
    if (ungrouped > 0) {
      const row: GroupRow = new GroupRow();
      row.key = GROUP_KEY_UNGROUPED;
      row.label = '未分组';
      row.count = ungrouped;
      rows.push(row);
    }
    return rows;
  }

  /**
   * 点侧栏分组 → 主体过滤 + 点选即存（用户令 2026-12-13：写入不做延迟批量）。
   * 分组成员判定走 BookSource.hasGroup（与 allGroups 同源语义）。
   */
  private applyGroup(key: string): void {
    this.selectedKey = key;
    if (AppConfigStore.initialized) {
      AppConfigStore.putString(KEY_SELECTED_GROUP, key);
    }
    const rows: ExploreSource[] = [];
    for (const item of this.all) {
      if (key === GROUP_KEY_ALL) {
        rows.push(item);
      } else if (key === GROUP_KEY_UNGROUPED) {
        if (item.group.trim().length === 0) {
          rows.push(item);
        }
      } else {
        const raw: BookSource | undefined = this.rawByUrl.get(item.url);
        if (raw !== undefined && raw.hasGroup(key)) {
          rows.push(item);
        }
      }
    }
    this.visibleRows = rows;
    this.clearSelection();
    this.shown = rows.length;
    this.source.reset(rows as Object[]);
  }

  /** 点来源：可用来源进书单（上游 ExploreScreen 行为）；不可用来源弹规则说明。 */
  private openShow(item: ExploreSource): void {
    if (!item.hasExploreRule || !item.exploreEnabled) {
      this.sheetSource = item;
      this.sheetMode = SHEET_RULE;
      return;
    }
    const param: ExploreShowParam = new ExploreShowParam();
    param.bookSourceUrl = item.url;
    MainNavigator.navigateToRoute(ROUTE_EXPLORE_SHOW, param);
  }

  private explainUnavailable(): void {
    this.sheetMode = SHEET_NONE;
    ShellFeedback.show(this.getUIContext(),
      '这个来源进不了书单：没配发现规则（exploreUrl 为空），或「发现」开关已关闭');
  }

  /** 标题栏菜单键 → 页内动作（菜单内容见 ShellMenuController.FIND_MENU_KEYS） */
  runMenuKey(menuKey: string): void {
    if (menuKey === 'open_explore_search') {
      this.openSearchPage();
      return;
    }
    if (menuKey === 'open_explore_batch') {
      // 批量模式入口（#282）：原「书源管理」入口位，页面本体已随 #281 移除
      this.enterBatchMode('');
    }
    if (menuKey === 'open_explore_import_source') {
      // 书源导入入口（#296）：上游导入挂在书源列表页 ⋮ 下拉（BookSourceScreen.kt:533-553），
      // 管理页移除后发现页承接书源域职责，四路径弹层见 BookSourceImportSheet
      this.sheetMode = SHEET_IMPORT;
    }
  }

  /** 卡片 ⋮ 菜单项：置顶/编辑/搜索/登录/刷新/删除；登录项按源含登录URL条件显隐（issue #267） */
  private cardMenuItems(item: ExploreSource): MenuElement[] {
    const items: MenuElement[] = [];
    items.push({
      value: '置顶',
      action: (): void => {
        this.pinSource(item);
      }
    });
    items.push({
      value: '编辑',
      action: (): void => {
        this.editSource(item);
      }
    });
    items.push({
      value: '搜索',
      action: (): void => {
        this.searchInSource(item);
      }
    });
    const raw: BookSource | undefined = this.rawByUrl.get(item.url);
    if (raw !== undefined && raw.loginUrl !== null && raw.loginUrl.length > 0) {
      items.push({
        value: '登录',
        action: (): void => {
          this.loginSource(item);
        }
      });
    }
    items.push({
      value: item.enabled ? '停用' : '启用',
      action: (): void => {
        this.toggleSource(item);
      }
    });
    items.push({
      value: '刷新',
      action: (): void => {
        this.refreshSource(item);
      }
    });
    items.push({
      value: '删除',
      action: (): void => {
        this.confirmDeleteSource(item);
      }
    });
    return items;
  }

  /** 置顶：DAO @Transaction moveToTop（上游 upOrder(minOrder-1) 语义；任务公式 updateCustomOrder(source,
   * minOrder-1) 的既有唯一实现，与 ExploreRepository.ets:157-159 同款调用）；成功后 loadAll() 重读
   * 刷新列表（deleteSource 同款重读模式；上游 Room Flow 自动重发的等价可见效果，issue #280） */
  private async pinSource(item: ExploreSource): Promise<void> {
    try {
      await AppModule.bookSourceDao.moveToTop(item.url);
      await this.loadAll();
      AppToast.show('已置顶');
    } catch (err) {
      Logger.error('FindScreen.pinSource failed: ' + (err as Error).message);
    }
  }

  /** 编辑：既有书源编辑路由（AudioPlayScreen.ets:116-118 / ReaderView.ets:460-462 同款入参） */
  private editSource(item: ExploreSource): void {
    const param: BookSourceEditParam = new BookSourceEditParam();
    param.sourceUrl = item.url;
    MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_EDIT, param);
  }

  /** 搜索：进全局搜索页，域=发现，范围=该源（上游 MainRouteSearch(key, scopeRaw) 的无词带范围入口；
   * scopeRaw 编码复用 SearchScope.fromSource，不手拼 name::url 格式） */
  private searchInSource(item: ExploreSource): void {
    AppStorage.setOrCreate<number>('searchEntryDomain', 1);
    const param: SearchParam = new SearchParam();
    param.key = '';
    param.scopeRaw = SearchScope.fromSource(item.name, item.url).raw();
    MainNavigator.navigateToRoute(ROUTE_SEARCH, param);
  }

  /** 登录：既有源登录路由 ROUTE_SOURCE_LOGIN（上游 ui/login/SourceLoginActivity；本端目的地为
   * UnimplementedRouteScreen 占位页，AudioPlayScreen.ets:127 先例同款口径，不摆假登录页） */
  private loginSource(item: ExploreSource): void {
    const param: SourceLoginParam = new SourceLoginParam();
    param.sourceUrl = item.url;
    MainNavigator.navigateToRoute(ROUTE_SOURCE_LOGIN, param);
  }

  /** 启停（#281-2）：BookSourceRepository.setEnabled 既有实现复用；停用后源留在列表标「停用」 */
  private async toggleSource(item: ExploreSource): Promise<void> {
    try {
      await AppModule.bookSources.setEnabled(item.url, !item.enabled);
      AppToast.show(item.enabled ? '已停用' : '已启用');
      await this.loadAll();
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('FindScreen.toggleSource failed: ' + message);
      AppToast.show('启停失败：' + message);
    }
  }

  /** 刷新：清该书源发现分类缓存（BookSource.clearExploreKindsCache），下次进书单按需重新解析 */
  private refreshSource(item: ExploreSource): void {
    const raw: BookSource | undefined = this.rawByUrl.get(item.url);
    if (raw === undefined) {
      return;
    }
    raw.clearExploreKindsCache();
    AppToast.show('已清除发现缓存');
  }

  // ---------- 批量模式（#282，书架 #262 定稿同构） ----------

  /** 进入批量模式：firstUrl 非空 = 长按进入并选中该行；'' = 顶栏 ⋮ 进入不预选 */
  private enterBatchMode(firstUrl: string): void {
    this.batchMode = true;
    if (firstUrl.length > 0 && !this.isSelected(firstUrl)) {
      this.selectedUrls = [firstUrl];
    }
    this.publishBatchShellState();
  }

  /** 退出批量模式并清空已选；壳层标题/菜单键恢复常态（发现 + FIND_MENU_KEYS） */
  private exitBatchMode(): void {
    this.batchMode = false;
    this.clearSelection();
    AppStorage.setOrCreate<string>('shellTabTitle', '发现');
    AppStorage.setOrCreate<string[]>('shellMenuKeys', ShellMenuController.FIND_MENU_KEYS);
  }

  private clearSelection(): void {
    this.selectedUrls = [];
  }

  private isSelected(url: string): boolean {
    return this.selectedUrls.indexOf(url) >= 0;
  }

  /** 批量态点行 = 切换选中；常态点行 = 进书单（openShow 口径不变，见 sourceCard） */
  private toggleSelect(url: string): void {
    const next: string[] = this.selectedUrls.slice();
    const index: number = next.indexOf(url);
    if (index >= 0) {
      next.splice(index, 1);
    } else {
      next.push(url);
    }
    this.selectedUrls = next;
    this.publishBatchShellState();
  }

  private selectAllVisible(): void {
    const next: string[] = [];
    for (const row of this.visibleRows) {
      next.push(row.url);
    }
    this.selectedUrls = next;
    this.publishBatchShellState();
  }

  /** 反选：可见范围内反转（书架 invertVisibleSelection 同口径） */
  private invertSelection(): void {
    const next: string[] = [];
    for (const row of this.visibleRows) {
      if (this.selectedUrls.indexOf(row.url) < 0) {
        next.push(row.url);
      }
    }
    this.selectedUrls = next;
    this.publishBatchShellState();
  }

  /** 批量态壳层：标题 = 计数、菜单键清空（书架 publishShellState 批量分支同款形态） */
  private publishBatchShellState(): void {
    AppStorage.setOrCreate<string>('shellTabTitle',
      '已选' + this.selectedUrls.length.toString() + '个 · 共' + this.visibleRows.length.toString() + '个');
    AppStorage.setOrCreate<string[]>('shellMenuKeys', []);
  }

  /** 批量删除：确认弹窗 → deleteMany（既有实现）→ 重读库；全清后随退出批量（书架定稿口径） */
  private confirmBatchDelete(): void {
    if (this.selectedUrls.length === 0) {
      AppToast.show('先勾选要删除的书源');
      return;
    }
    const params: AlertDialogParamWithButtons = {
      title: '批量删除书源',
      message: '确定删除选中的 ' + this.selectedUrls.length.toString() + ' 个书源吗？',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        fontColor: HosColors.warning,
        action: (): void => {
          this.batchDelete();
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async batchDelete(): Promise<void> {
    try {
      const urls: string[] = this.selectedUrls.slice();
      await AppModule.bookSources.deleteMany(urls);
      AppToast.show('已删除 ' + urls.length.toString() + ' 个书源');
      this.clearSelection();
      await this.loadAll();
      if (this.batchMode && this.selectedUrls.length === 0) {
        this.exitBatchMode();
      }
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('FindScreen.batchDelete failed: ' + message);
      AppToast.show('删除失败：' + message);
    }
  }

  /** 批量启停：setEnabledBatch 既有实现复用；动作后重读库刷新「可用/停用」列 */
  private async batchSetEnabled(enabled: boolean): Promise<void> {
    if (this.selectedUrls.length === 0) {
      AppToast.show(enabled ? '先勾选要启用的书源' : '先勾选要停用的书源');
      return;
    }
    try {
      const urls: string[] = this.selectedUrls.slice();
      await AppModule.bookSources.setEnabledBatch(urls, enabled);
      AppToast.show((enabled ? '已启用 ' : '已停用 ') + urls.length.toString() + ' 个书源');
      this.clearSelection();
      await this.loadAll();
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('FindScreen.batchSetEnabled failed: ' + message);
      AppToast.show('批量启停失败：' + message);
    }
  }

  /** 删除确认：arkui showAlertDialog（书架批量删除同款形态；原管理页同款已被 #281 移除） */
  private confirmDeleteSource(item: ExploreSource): void {
    const params: AlertDialogParamWithButtons = {
      title: '删除书源',
      message: '确定删除书源「' + item.name + '」吗？',
      autoCancel: true,
      primaryButton: { value: '取消', action: () => {} },
      secondaryButton: {
        value: '删除',
        fontColor: HosColors.warning,
        action: (): void => {
          this.deleteSource(item);
        }
      }
    };
    this.getUIContext().showAlertDialog(params);
  }

  private async deleteSource(item: ExploreSource): Promise<void> {
    try {
      await AppModule.bookSources.deleteMany([item.url]);
      AppToast.show('已删除');
      await this.loadAll();
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('FindScreen.deleteSource failed: ' + message);
      AppToast.show('删除失败：' + message);
    }
  }

  @Builder
  groupRow(item: GroupRow) {
    ListItem() {
      Row() {
        Text(item.label)
          .fontSize(item.key === this.selectedKey ? HosType.subtitle2 : HosType.body2)
          .fontWeight(item.key === this.selectedKey ? FontWeight.Bold : FontWeight.Normal)
          .fontColor(item.key === this.selectedKey ? HosColors.emphasize : this.textColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .layoutWeight(1)
        Text(item.count.toString())
          .fontSize(HosType.caption)
          .fontColor(this.subColor())
      }
      .width('100%')
      .constraintSize({ minHeight: HosSizes.touchTarget })
      .padding({ left: HosSpacing.lg, right: HosSpacing.md, top: HosSpacing.sm, bottom: HosSpacing.sm })
      .onClick(() => {
        this.applyGroup(item.key);
      })
    }
  }

  /**
   * 批量功能行（#282，书架 editActionRow 同位：build 主体首行）。
   * ✕ 退出 / 计数 / 全选 / 反选 / 启用 / 停用 / 删除；官方符号 + 40vp 热区 + 无障碍文本。
   */
  @Builder
  batchActionRow() {
    Row({ space: HosSpacing.xs }) {
      this.batchActionButton($r('sys.symbol.xmark'), '退出选择模式', this.subColor(), (): void => {
        this.exitBatchMode();
      })
      Text('已选' + this.selectedUrls.length.toString() + ' · 共' + this.visibleRows.length.toString())
        .fontSize(HosType.body3)
        .fontColor(this.textColor())
      Blank()
      this.batchActionButton($r('sys.symbol.checkmark_circle'), '全选', this.textColor(), (): void => {
        this.selectAllVisible();
      })
      this.batchActionButton($r('sys.symbol.swap'), '反选', this.textColor(), (): void => {
        this.invertSelection();
      })
      this.batchActionButton($r('sys.symbol.checkmark'), '启用选中源', this.textColor(), (): void => {
        this.batchSetEnabled(true);
      })
      this.batchActionButton($r('sys.symbol.xmark'), '停用选中源', this.textColor(), (): void => {
        this.batchSetEnabled(false);
      })
      this.batchActionButton($r('sys.symbol.trash'), '删除选中源',
        this.selectedUrls.length > 0 ? HosColors.warning : this.subColor(), (): void => {
          this.confirmBatchDelete();
        })
    }
    .width('100%')
    .padding({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs, bottom: HosSpacing.xs })
    .alignItems(VerticalAlign.Center)
  }

  /** 批量功能行单个动作钮（书架 editActionButton 同款：官方符号 + 40vp 热区 + 无障碍文本） */
  @Builder
  batchActionButton(symbol: Resource, label: string, color: ResourceColor, action: () => void) {
    Button({ type: ButtonType.Normal, stateEffect: true }) {
      SymbolGlyph(symbol)
        .fontSize(HosSizes.icon)
        .fontColor([color])
    }
    .width(40)
    .height(40)
    .padding(HosSpacing.none)
    .backgroundColor(Color.Transparent)
    .borderRadius(HosRadius.smallButton)
    .accessibilityText(label)
    .onClick(() => {
      action();
    })
  }

  /**
   * 源卡片（#267 三修订后 + #281 元信息行；#282 批量勾选态）：名主行 + 可用/停用与类型副行
   * + 右侧 ⋮ 操作锚（批量态保留锚可开单源菜单）；批量态前置 AppCheckbox（BookItem 同款）。
   * 点主行 = 进发现书单（openShow 口径不变）；
   * 点 ⋮ = 受控 bindMenu 六项操作。整行即卡片（HosRadius.card + HosColors.surface），点行与点 ⋮
   * 各自独立消费点击（ArkUI 子组件 onClick 不冒泡，SwitchRow 行卡+开关双击点同款前提）。
   */
  @Builder
  sourceCard(item: Object) {
    ListItem() {
      Row() {
        if (this.batchMode) {
          // 勾选态（书架 BookItem editMode 同款形态：AppCheckbox 前置列）
          AppCheckbox({
            checked: this.isSelected((item as ExploreSource).url),
            onCheckedChange: (value: boolean) => {
              this.toggleSelect((item as ExploreSource).url);
            }
          })
        }
        Column() {
          Text((item as ExploreSource).name)
            .fontSize(HosType.subtitle1)
            .fontColor(this.textColor())
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          Row({ space: HosSpacing.md }) {
            Text((item as ExploreSource).enabled ? '可用' : '停用')
              .fontSize(HosType.caption)
              .fontColor(this.subColor())
            Text((item as ExploreSource).typeText)
              .fontSize(HosType.caption)
              .fontColor(this.subColor())
          }
          .margin({ top: HosSpacing.xs })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        SymbolGlyph($r('sys.symbol.ellipsis_circle'))
          .width(HosSizes.touchTarget)
          .height(HosSizes.touchTarget)
          .fontSize(HosSizes.icon)
          .fontColor([this.textColor()])
          .accessibilityText((item as ExploreSource).name + ' 操作菜单')
          .onClick(() => {
            this.menuTargetUrl = (item as ExploreSource).url;
          })
          .bindMenu(this.menuTargetUrl === (item as ExploreSource).url, this.cardMenuItems(item as ExploreSource), {
            onDisappear: (): void => {
              if (this.menuTargetUrl === (item as ExploreSource).url) {
                this.menuTargetUrl = '';
              }
            }
          })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .constraintSize({ minHeight: HosSizes.touchTarget })
      .padding({ left: HosSpacing.lg, right: HosSpacing.md, top: HosSpacing.sm, bottom: HosSpacing.sm })
      .borderRadius(HosRadius.card)
      .backgroundColor(this.batchMode && this.isSelected((item as ExploreSource).url)
        ? HosColors.surfaceContainerLow : HosColors.surface)
      .onClick(() => {
        if (this.batchMode) {
          this.toggleSelect((item as ExploreSource).url);
        } else {
          this.openShow(item as ExploreSource);
        }
      })
      .gesture(LongPressGesture({ repeat: false }).onAction(() => {
        if (!this.batchMode) {
          // 长按 = 进入批量模式并选中该行（书架 P4 同口径，#282）
          this.enterBatchMode((item as ExploreSource).url);
        }
      }))
      .accessibilityText((item as ExploreSource).name +
        (this.batchMode ? (this.isSelected((item as ExploreSource).url) ? '，已选中' : '')
          : '，点按进入发现书单或查看发现规则'))
    }
    .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs })
  }

  @Builder
  emptyState() {
    ListItem() {
      Column() {
        Text(this.total === 0 ? '还没有任何书源' : '这个分组下没有书源')
          .fontSize(HosType.subtitle1)
          .fontColor(this.textColor())
        Text(this.total === 0
          ? '通过备份恢复或书源导入写入书源后，这里会列出每个书源的发现规则'
          : '换个分组试试')
          .fontSize(HosType.body3)
          .fontColor(this.subColor())
          .margin({ top: HosSpacing.sm })
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .padding(HosSpacing.xl)
      .alignItems(HorizontalAlign.Start)
    }
  }

  /**
   * 打开全局搜索二级页（ROUTE_SEARCH L2）：入口聚焦发现域（一次性键，目标页读后即复位）；
   * 加书架 toast+刷新由 ROUTE_SEARCH 宿主 MainNavGraph 的 onBookAdded 回调承担（与旧浮层等价）。
   */
  private openSearchPage(): void {
    AppStorage.setOrCreate<number>('searchEntryDomain', 1);
    MainNavigator.navigateToRoute(ROUTE_SEARCH, new SearchParam());
  }

  build() {
    SideBarContainer(SideBarContainerType.Embed) {
      // 侧栏：源分组列表（全部 / 分组 / 未分组）
      Column() {
        List({ scroller: this.groupScroller }) {
          ForEach(this.groupRows, (item: GroupRow) => {
            this.groupRow(item)
          }, (item: GroupRow) => item.key)
        }
        .width('100%')
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')

      // 主体：当前分组下的源列表（搜索入口已上收顶栏，主体不再放搜索框）
      Column() {
        if (this.batchMode) {
          // 批量功能行（#282，书架 editActionRow 同位）
          this.batchActionRow()
        }
        if (this.loading) {
          Column() {
            LoadingProgress()
              .width(HosSizes.icon + HosSpacing.lg)
              .height(HosSizes.icon + HosSpacing.lg)
            Text('正在读取书源…')
              .fontSize(HosType.body2)
              .fontColor(this.subColor())
              .margin({ top: HosSpacing.sm })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.loadError.length > 0) {
          Column() {
            Text('书源读不出来')
              .fontSize(HosType.subtitle1)
              .fontColor(this.textColor())
            Text(this.loadError)
              .fontSize(HosType.body3)
              .fontColor(HosColors.warning)
              .margin({ top: HosSpacing.sm })
              .textAlign(TextAlign.Center)
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .padding({ left: HosSpacing.xl, right: HosSpacing.xl })
        } else {
          Text('书源共 ' + this.total.toString() + ' 个（停用 ' + this.disabledCount.toString() + ' 个），'
            + '带发现规则 ' + this.withRule.toString() + ' 个 · 当前显示 ' + this.shown.toString() + ' 个')
            .fontSize(HosType.caption)
            .fontColor(this.subColor())
            .width('100%')
            .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.xs })

          List({ scroller: ShellScroller.scroller }) {
            if (this.shown === 0) {
              this.emptyState()
            } else {
              LazyForEach(this.source, (item: Object) => {
                this.sourceCard(item)
              }, (item: Object) => 's_' + (item as ExploreSource).url)
            }
            ListItem() {
              Column().height(HosSizes.pageContentBottom / 2)
            }
          }
          .layoutWeight(1)
          .width('100%')
          .scrollBar(BarState.Off)
        }
      }
      .onVisibleAreaChange([0, 1], (isVisible: boolean, currentRatio: number): void => {
        // 残留防护①（书架同款）：切页签/被覆盖完全不可见 → 批量态归零
        if (!isVisible && currentRatio <= 0 && this.batchMode) {
          this.exitBatchMode();
        }
      })
      .width('100%')
      .height('100%')
      .backgroundColor(HosColors.background)
    }
    .sideBarWidth('30%')
    .minSideBarWidth(HosSizes.pageContentBottom)
    .maxSideBarWidth(HosSizes.pageContentBottom * 2)
    .showSideBar(true)
    .showControlButton(false)
    .sideBarPosition(SideBarPosition.Start)
    .width('100%')
    .height('100%')
    .bindSheet(this.sheetMode === SHEET_RULE || this.sheetMode === SHEET_IMPORT, this.activeSheet(), {
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.sheetMode = SHEET_NONE;
      }
    })
  }

  /** sheet 内容分发：导入书源弹层（#296）/ 说明弹层（单 bindSheet 单源，两种模式共用） */
  @Builder
  activeSheet() {
    if (this.sheetMode === SHEET_IMPORT) {
      BookSourceImportSheet({
        onImportFinished: (summary: string): void => {
          this.onBookSourceImportFinished(summary);
        }
      })
    } else {
      this.ruleSheet()
    }
  }

  /** 导入成功：关弹层 + 轻反馈 + 广播发现/订阅页签重读库（#190 既有通道） */
  private onBookSourceImportFinished(summary: string): void {
    this.sheetMode = SHEET_NONE;
    ShellFeedback.show(this.getUIContext(), '书源导入：' + summary);
    MainNavigator.requestSourcesRefresh();
  }

  @Builder
  ruleSheet() {
    Column() {
      if (this.sheetSource !== null) {
        Text(this.sheetSource.name)
          .fontSize(HosType.subtitle1)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.textColor())
          .width('100%')
        Text(this.sheetSource.exploreUrl.trim().length > 0
          ? ('发现规则：' + this.sheetSource.exploreUrl)
          : '这个书源没有配置发现规则（exploreUrl 为空）')
          .fontSize(HosType.body3)
          .fontColor(this.subColor())
          .width('100%')
          .margin({ top: HosSpacing.sm })
        Row() {
          Button(this.sheetSource !== null && this.sheetSource.enabled ? '停用此源' : '启用此源')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: HosSizes.smallButton })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(HosColors.textPrimary)
            .onClick(() => {
              this.sheetMode = SHEET_NONE;
              if (this.sheetSource !== null) {
                this.toggleSource(this.sheetSource);
              }
            })
          Button('为什么进不了')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: HosSizes.smallButton })
            .margin({ left: HosSpacing.md })
            .backgroundColor(HosColors.emphasize)
            .fontColor(HosColors.onEmphasize)
            .onClick(() => {
              this.explainUnavailable();
            })
        }
        .margin({ top: HosSpacing.lg })
      }
    }
    .width('100%')
    .padding({ left: HosSpacing.xl, right: HosSpacing.xl, top: HosSpacing.lg, bottom: HosSpacing.xxl })
    .alignItems(HorizontalAlign.Start)
  }
}

/**
 * ===== 预览段（issue #172 用户令：每屏附 @Preview 静态预览入口）=====
 * 产品代码分节线：以下预览不依赖 AppModule 运行时（mock 数据直填），
 * 构建不受影响（@Preview 仅 DevEco 预览器消费）。
 * 口径：@Preview 装饰自定义组件（OpenViking 权威库 ts-universal-component-previewer：
 * title 仅英文数字；width/height px）。预览展示 2026-12-13 二次重写布局（搜索入口在顶栏、
 * 主体无搜索框）；2026-12-14 issue #267：源卡片改「纯名主行 + ⋮ 菜单锚」（去图标/分类行/
 * 状态文本）。
 */
class PreviewFindRowHolder {
  rows: Object[] = FindScreenPreview.rows();
  groups: string[] = ['全部 3', '网络小说 2', '需要登录 1'];
}

class FindScreenPreview {
  static row(name: string, group: string, ok: boolean): ExploreSource {
    const item: ExploreSource = new ExploreSource();
    item.url = 'preview://' + name;
    item.name = name;
    item.group = group;
    item.hasExploreRule = ok;
    item.exploreEnabled = ok;
    item.exploreUrl = ok ? 'https://example.com/explore' : '';
    return item;
  }

  static rows(): Object[] {
    return [
      FindScreenPreview.row('笔趣阁', '网络小说', true),
      FindScreenPreview.row('纵横中文', '网络小说', true),
      FindScreenPreview.row('示例登录源', '需要登录', false)
    ];
  }
}

@Component
struct FindScreenPreviewRow {
  private holder: PreviewFindRowHolder = new PreviewFindRowHolder();

  build() {
    Row() {
      Text((this.holder.rows[0] as ExploreSource).name)
        .fontSize(HosType.subtitle1)
        .fontColor(HosColors.textPrimary)
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.ellipsis_circle'))
        .fontSize(HosSizes.icon)
        .fontColor([HosColors.textSecondary])
    }
    .width('100%')
    .padding(HosSpacing.lg)
  }
}

@Preview({ title: 'FindScreenSidebar', width: 720, height: 1280, deviceType: 'Phone' })
@Component
struct PreviewFindScreen {
  private holder: PreviewFindRowHolder = new PreviewFindRowHolder();

  @Builder
  previewGroupRow(label: string) {
    Row() {
      Text(label)
        .fontSize(HosType.body2)
        .fontColor(HosColors.textPrimary)
        .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: HosSizes.touchTarget })
    .padding({ left: HosSpacing.lg, right: HosSpacing.md, top: HosSpacing.sm, bottom: HosSpacing.sm })
  }

  build() {
    Row() {
      // 侧栏（mock 分组）
      Column() {
        Text('分组')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .padding(HosSpacing.lg)
        ForEach(this.holder.groups, (label: string) => {
          this.previewGroupRow(label)
        }, (label: string) => label)
      }
      .width('30%')
      .height('100%')

      // 主体（mock 源列表；搜索入口在顶栏，主体不放搜索框）
      Column() {
        Text('书源共 3 个（停用 0 个），带发现规则 3 个 · 当前显示 3 个')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .padding(HosSpacing.lg)
        List() {
          ListItem() {
            Row() {
              Text('笔趣阁')
                .fontSize(HosType.subtitle1)
                .fontColor(HosColors.textPrimary)
                .layoutWeight(1)
              SymbolGlyph($r('sys.symbol.ellipsis_circle'))
                .fontSize(HosSizes.icon)
                .fontColor([HosColors.textSecondary])
            }
            .width('100%')
            .padding(HosSpacing.lg)
          }
          ListItem() {
            Row() {
              Text('纵横中文')
                .fontSize(HosType.subtitle1)
                .fontColor(HosColors.textPrimary)
                .layoutWeight(1)
              SymbolGlyph($r('sys.symbol.ellipsis_circle'))
                .fontSize(HosSizes.icon)
                .fontColor([HosColors.textSecondary])
            }
            .width('100%')
            .padding(HosSpacing.lg)
          }
        }
        .width('100%')
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      .layoutWeight(1)
      .height('100%')
      .backgroundColor(HosColors.background)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.background)
  }
}
