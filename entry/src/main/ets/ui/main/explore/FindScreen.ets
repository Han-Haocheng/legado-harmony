import { HdsListItemCard, PrefixIcon, SuffixText } from '@kit.UIDesignKit';
import { ReadTheme } from '../../../common/Constants';
import { AppModule } from '../../../di/AppModule';
import { BookSource } from '../../../data/entities/BookSource';
import { BookSourceGroup } from '../../../data/repository/BookSourceRepository';
import { MainNavigator } from '../MainNavigator';
import { ShellScroller } from '../FloatingTabBar';
import { BookSourceManageParam, ExploreShowParam, ROUTE_BOOK_SOURCE_MANAGE, ROUTE_EXPLORE_SHOW } from '../MainNavKey';
import { Logger } from '../../../utils/AppLog';
import { ListDataSource } from '../routes/ListDataSource';
import { HosColors, HosRadius, HosType, HosSpacing, HosSizes } from '../../theme/HosTokens';
import { ShellFeedback } from '../../shell/ShellFeedback';
import { ShellMenuController } from '../../shell/ShellMenuController';
import { GlobalSearchScreen, DOMAIN_DISCOVER } from '../search/GlobalSearchScreen';
import { HosIcon } from '../../common/theme/icons/HosIcon';
import { AppIcons } from '../../common/theme/icons/AppIcons';

/**
 * 发现页签屏（issue #172 UI 重设计 W2 批 B 规格 v1 §4.6；2026-12-13 用户复测反馈重写，issue #183）。
 *
 * 布局（2026-12-13 用户令：侧栏分组 + 主体源列表）：
 *   - SideBarContainer（Embed，API 8+ 标准容器，docs/ui-baseline.md §4 组件映射表「侧边栏」位）：
 *     侧栏 = 源分组列表（全部 / 各分组 / 未分组），主体 = 当前分组下的书源列表。
 *     显式 showSideBar(true)：官方 Embed 规则「设置了 showSideBar 时以其为准」，
 *     防手机窄窗（容器宽 < minContentWidth + minSideBarWidth 默认值）时侧栏被自动隐藏。
 *   - 正文区搜索框已删（2026-12-13 用户令：顶栏已有搜索入口，正文不再放搜索框）；
 *     全局搜索入口 = 主体顶部搜索入口行，点击 bindContentCover 浮层打开（聚焦发现域；
 *     2026-12-13 布局指令：三页签搜索入口统一浮层，不再 ROUTE_SEARCH push）。
 *   - 源卡片：HdsListItemCard（prefixItem 图标 + primary=书源名 + secondary=分组 + suffix=发现可用状态）。
 *
 * 数据面零改动（不新增表、不新增查询）：
 *   - 来源列表 = AppModule.bookSources.getAllEnabled()；
 *   - 分组名清单 = AppModule.bookSources.allGroups()（book_sources.book_source_group 列按
 *     [,;，；] 拆分去重的派生投影，拆串语义唯一实现在 BookSourceRepositoryImpl）；
 *   - 分组成员判定 = BookSource.hasGroup(group)（1:1 面，上游 BookSource.getGroupSet 语义）；
 *     「全部 / 未分组」为侧栏伪分组，未分组 = 分组串为 null/空白，计数由本屏用同一条列表现算，
 *     与主体列表（启用源）口径一致。
 *   - 可用来源进 ROUTE_EXPLORE_SHOW，不可用来源弹规则说明（不摆假内容）。
 *
 * 令牌：HosTokens 过渡层（用户裁决 4，W1 口径）；侧栏宽度用百分比（'30%'）+
 * HosSizes 值位（最小 120 / 最大 240），HDS 组件样式用内置默认。
 */

/** 说明弹层（不可进书单的来源）。上游 ExploreScreen 的 ModalBottomSheet 等价物，本屏唯一 sheet。 */
const SHEET_NONE: number = 0;
const SHEET_RULE: number = 1;

/** 侧栏伪分组键：'' = 全部；'__ungrouped__' = 未分组；其余 = allGroups() 返回的分组名 */
const GROUP_KEY_ALL: string = '';
const GROUP_KEY_UNGROUPED: string = '__ungrouped__';

class ExploreSource {
  url: string = '';
  name: string = '';
  group: string = '';
  hasExploreRule: boolean = false;
  exploreEnabled: boolean = false;
  exploreUrl: string = '';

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
  @State withRule: number = 0;
  @State shown: number = 0;
  @State sheetMode: number = SHEET_NONE;
  @State sheetSource: ExploreSource | null = null;

  private all: ExploreSource[] = [];
  private rawByUrl: Map<string, BookSource> = new Map<string, BookSource>();
  private source: ListDataSource = new ListDataSource([]);

  aboutToAppear(): void {
    this.loadAll();
    ShellMenuController.setFindHandler((menuKey: string): void => {
      this.runMenuKey(menuKey);
    });
  }

  aboutToDisappear(): void {
    ShellMenuController.clearFindHandler();
  }

  /** 备份恢复/书源导入后重读库（等价上游 FlowEventBus 书源刷新事件，issue #190） */
  onSourcesRefreshTick(propName: string): void {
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
      const sources: BookSource[] = await AppModule.bookSources.getAllEnabled();
      const items: ExploreSource[] = [];
      this.rawByUrl = new Map<string, BookSource>();
      let withRule: number = 0;
      for (const raw of sources) {
        const item: ExploreSource = ExploreSource.of(raw);
        if (item.hasExploreRule) {
          withRule = withRule + 1;
        }
        items.push(item);
        this.rawByUrl.set(item.url, raw);
      }
      items.sort((a: ExploreSource, b: ExploreSource): number => a.name.localeCompare(b.name));
      this.all = items;
      this.total = items.length;
      this.withRule = withRule;
      this.groupRows = await this.buildGroupRows();
      this.loadError = '';
      this.applyGroup(this.selectedKey);
      // B1 复测支撑（issue #183）：hilog 过滤 FindScreen.load——ok 行 = 读库成功（total=0 即导入未成功/无启用源），failed 行 = 读库异常
      Logger.info('FindScreen.load ok: total=' + this.total.toString() + ' withRule=' + withRule.toString() + ' shown=' + this.shown.toString());
    } catch (err) {
      const message: string = (err as Error).message;
      Logger.error('FindScreen.load failed: ' + message);
      this.loadError = '读取书源失败：' + message;
    } finally {
      this.loading = false;
    }
  }

  /**
   * 侧栏分组行：全部 + allGroups() 的分组名（启用源计数现算）+ 未分组（有才显示）。
   * 分组名清单来自 book_sources.book_source_group 列的派生投影（allGroups），计数用本屏
   * 已加载的启用源列表现算，保证与主体列表口径一致（allGroups.count 是全量口径，含停用源）。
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

  /** 点侧栏分组 → 主体过滤。分组成员判定走 BookSource.hasGroup（与 allGroups 同源语义）。 */
  private applyGroup(key: string): void {
    this.selectedKey = key;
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
    this.shown = rows.length;
    this.source.reset(rows as Object[]);
  }

  private openSourceManage(): void {
    const param: BookSourceManageParam = new BookSourceManageParam();
    MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_MANAGE, param);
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
    if (menuKey === 'open_explore_source_manage') {
      this.openSourceManage();
    }
  }

  /** 源卡片的发现可用状态（suffix 文本） */
  private stateSuffix(item: ExploreSource): string {
    if (item.hasExploreRule) {
      return item.exploreEnabled ? '有发现规则' : '发现已关闭';
    }
    return '无发现规则';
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

  @Builder
  sourceCard(item: Object) {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixIcon({ iconValue: { symbol: $r('sys.symbol.book_pages') } }),
        textItem: {
          primaryText: { text: (item as ExploreSource).name },
          secondaryText: (item as ExploreSource).group.trim().length > 0
            ? { text: (item as ExploreSource).group }
            : { text: '未分组' }
        },
        suffixItem: new SuffixText({
          text: this.stateSuffix(item as ExploreSource)
        }),
        onClick: () => {
          this.openShow(item as ExploreSource);
        },
        accessibilityOptions: {
          accessibilityText: (item as ExploreSource).name + '，点按进入发现书单或查看发现规则'
        }
      })
    }
    .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.xs })
  }

  @Builder
  emptyState() {
    ListItem() {
      Column() {
        Text(this.total === 0 ? '还没有启用任何书源' : '这个分组下没有书源')
          .fontSize(HosType.subtitle1)
          .fontColor(this.textColor())
        Text(this.total === 0
          ? '从顶栏菜单打开书源管理，导入书源后这里会列出每个书源的发现规则'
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

  /** 全局搜索浮层开关（bindContentCover 全屏浮层，ModalTransition.DEFAULT 自下而上转场） */
  @State searchCoverOpen: boolean = false;

  /** 打开全局搜索浮层（发现页签入口聚焦发现域） */
  private openSearchCover(): void {
    this.searchCoverOpen = true;
  }

  /** 全局搜索浮层内容（共享 GlobalSearchScreen 组件；加书架 toast+刷新+收浮层） */
  @Builder
  searchCoverContent() {
    GlobalSearchScreen({
      initialDomain: DOMAIN_DISCOVER,
      onBack: (): void => {
        this.searchCoverOpen = false;
      },
      onBookAdded: (bookName: string): void => {
        ShellFeedback.show(this.getUIContext(), '《' + bookName + '》已加入书架');
        MainNavigator.requestShelfRefresh();
        this.searchCoverOpen = false;
      }
    })
  }

  build() {
    SideBarContainer(SideBarContainerType.Embed) {
      // 侧栏：源分组列表（全部 / 分组 / 未分组）
      Column() {
        List() {
          ForEach(this.groupRows, (item: GroupRow) => {
            this.groupRow(item)
          }, (item: GroupRow) => item.key)
        }
        .width('100%')
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')

      // 主体：当前分组下的源列表
      Column() {
        // 搜索入口行（2026-12-13 布局指令：三页签搜索入口统一改浮层；点击聚焦发现域打开全局搜索）
        Row() {
          HosIcon({ name: AppIcons.SEARCH, label: '搜索' })
          Text('全局搜索 · 书籍 / 书源')
            .fontSize(HosType.body2)
            .fontColor(this.subColor())
            .margin({ left: HosSpacing.sm })
            .layoutWeight(1)
        }
        .width('100%')
        .constraintSize({ minHeight: HosSizes.mediumButton })
        .padding({ left: HosSpacing.md, right: HosSpacing.md })
        .borderRadius(HosRadius.lg)
        .backgroundColor(HosColors.componentNormal)
        .margin({ left: HosSpacing.md, right: HosSpacing.md, top: HosSpacing.sm, bottom: HosSpacing.xs })
        .onClick(() => {
          this.openSearchCover();
        })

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
          Text('已启用书源 ' + this.total.toString() + ' 个，其中带发现规则 ' + this.withRule.toString()
            + ' 个 · 当前显示 ' + this.shown.toString() + ' 个')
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
    .bindSheet(this.sheetMode === SHEET_RULE, this.ruleSheet(), {
      height: SheetSize.MEDIUM,
      dragBar: true,
      onDisappear: () => {
        this.sheetMode = SHEET_NONE;
      }
    })
    .bindContentCover($$this.searchCoverOpen, this.searchCoverContent(), ModalTransition.DEFAULT)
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
          Button('去书源管理')
            .fontSize(HosType.body2)
            .constraintSize({ minHeight: HosSizes.smallButton })
            .backgroundColor(HosColors.componentNormal)
            .fontColor(HosColors.textPrimary)
            .onClick(() => {
              this.sheetMode = SHEET_NONE;
              this.openSourceManage();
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
 * title 仅英文数字；width/height px）。预览展示 2026-12-13 新版侧栏+主体布局（无正文搜索框）。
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
      SymbolGlyph($r('sys.symbol.book_pages'))
        .fontSize(HosSizes.icon)
        .fontColor([HosColors.textSecondary])
      Column() {
        Text((this.holder.rows[0] as ExploreSource).name)
          .fontSize(HosType.subtitle1)
          .fontColor(HosColors.textPrimary)
        Text((this.holder.rows[0] as ExploreSource).group)
          .fontSize(HosType.body3)
          .fontColor(HosColors.textSecondary)
          .margin({ top: HosSpacing.xs })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      .margin({ left: HosSpacing.md })
      Text('有发现规则')
        .fontSize(HosType.caption)
        .fontColor(HosColors.textSecondary)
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

      // 主体（mock 源列表）
      Column() {
        Text('已启用书源 3 个 · 当前显示 3 个')
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
          .width('100%')
          .padding(HosSpacing.lg)
        List() {
          ListItem() {
            Row() {
              SymbolGlyph($r('sys.symbol.book_pages'))
                .fontSize(HosSizes.icon)
                .fontColor([HosColors.textSecondary])
              Column() {
                Text('笔趣阁')
                  .fontSize(HosType.subtitle1)
                  .fontColor(HosColors.textPrimary)
                Text('网络小说')
                  .fontSize(HosType.body3)
                  .fontColor(HosColors.textSecondary)
                  .margin({ top: HosSpacing.xs })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              .margin({ left: HosSpacing.md })
              Text('有发现规则')
                .fontSize(HosType.caption)
                .fontColor(HosColors.textSecondary)
            }
            .width('100%')
            .padding(HosSpacing.lg)
          }
          ListItem() {
            Row() {
              SymbolGlyph($r('sys.symbol.book_pages'))
                .fontSize(HosSizes.icon)
                .fontColor([HosColors.textSecondary])
              Column() {
                Text('纵横中文')
                  .fontSize(HosType.subtitle1)
                  .fontColor(HosColors.textPrimary)
                Text('网络小说')
                  .fontSize(HosType.body3)
                  .fontColor(HosColors.textSecondary)
                  .margin({ top: HosSpacing.xs })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              .margin({ left: HosSpacing.md })
              Text('有发现规则')
                .fontSize(HosType.caption)
                .fontColor(HosColors.textSecondary)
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
