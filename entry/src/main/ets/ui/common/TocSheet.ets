import { HdsListItemCard, HdsListItemCardOptions, SuffixIcon, SymbolGlyphOptions } from '@kit.UIDesignKit';
import { TextModifier } from '@kit.ArkUI';
import { BookChapter } from '../../data/entities/BookChapter';
import { DetailMenuKeys } from '../book/info/detail/DetailOverlays';
import { TocHierarchy } from '../book/toc/TocHierarchy';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosStroke, HosType } from '../theme/HosTokens';

/**
 * TocSheet —— 全仓唯一的「目录底栏」共享组件（2026-12-13 用户令：目录入口统一，
 * 都拉起一个目录底栏，目录相关操作都收在底栏里）。
 *
 * 上游参照：ui/book/toc/TocScreen.kt（全屏目录页，本端以 bindSheet 底栏承载同一功能面）
 *   - 顶栏：Search（searchPlaceholder = search_chapters，:425）+ 定位当前章（FAB LocationOn，:302-311）
 *     + 更多菜单（DynamicTopAppBar dropDownMenuContent，page0 项 :430-502）；
 *   - 列表：卷行 CollapsibleHeader（:771-793，可点折叠 + 层级圆点）+ 章节行 ChapterItem（:830-1000）；
 *   - 缩进 tocIndent = level.coerceIn(0,6) * 16（:824-826）；
 *   - 当前章语义 = 容器色 surfaceContainerLow + 文字 emphasize（:838-852），无障碍文案含「当前阅读」
 *     （:883 a11y_current_reading）；
 *   - 次级文本 textSecondary（:854-860 onSurfaceVariant 档）。
 *
 * 承载形态：宿主用官方 bindSheet 半模态挂本组件（SheetOptions 值全部官方档位，禁自算）：
 *   .bindSheet(this.show, this.sheet(), {
 *     detents: [SheetSize.MEDIUM, SheetSize.LARGE],   // 官方两档：60% 窗高 / 近全高
 *     dragBar: true,
 *     showClose: true,
 *     onDisappear: () => { this.show = false; },
 *   })
 *
 * 组件选型（#328 用户令：能用 @kit.UIDesignKit 的 Hds* 就必须用）：
 *   - 列表行 = HdsListItemCard（官方列表卡片；唯一 HDS 列表行原语，本仓设置行同款）；
 *   - 搜索框 = 系统 Search 组件——UIDesignKit 26.0.1 的导出清单里**没有**搜索类组件
 *     （@kit.UIDesignKit.d.ts:20 的 Hds* 清单：Navigation/NavDestination/Tabs/SideBar/SideMenu/
 *     ListItemCard/Style/ActionBar/SnackBar/ColorPicker/VisualComponent；无 Search），
 *     故按 docs/ui-baseline.md §3.5 用 Search（明禁 TextInput 手搭搜索框）；
 *   - 图标 = SymbolGlyph + $r('sys.symbol.*')（docs/ui-baseline.md §3.6）。
 *
 * 数据面：props 传入，组件内不触 DB / AppModule / AppStorage（零生产依赖，@Preview 可 mock）：
 *   chapters   —— 完整章节（含卷行），按传入顺序渲染；过滤只做本地 title 匹配；
 *   durIndex   —— 当前阅读章 chapter.index（未开卷传 -1）；
 *   durTitle   —— 当前阅读章标题（顶栏进度行）；
 *   isLocal    —— 本地书标志（上游 page0 菜单「本地书选项」分组条件，TocScreen.kt:486）。
 * 操作面（全部回调出参，宿主接线）：
 *   onChapterClick(index)   跳章（index = 行在 chapters 里的下标，见 TocSheetRow.position）；
 *   onReverse()             正序/倒序切换（宿主翻数组或接 TocHierarchy.reverse）；
 *   onRefresh()             刷新目录 / 重分章（宿主接既有重分章链）；
 *   onLocate()              进度定位（回当前章；#446 M1 定位以菜单项承载，不新增按钮）；
 *   onCacheAll()            一键缓存（#446 M2 新增；宿主接 BatchCacheDownloadUseCase 链）；
 *   onTxtTocRule()          TXT 目录规则（#446 M6 并族；宿主收底栏后进 ROUTE_TXT_TOC_RULE）；
 *   onMenuAction(key)       菜单键上抛（#446 M7 拆分超长章节走 DetailMenuKeys 键面单源）。
 * 空态：chapters 为空时显示官方列表规范空态占位（「目录为空」），不做第二套加载态。
 */

/**
 * 底栏单行模型。
 *   position  —— 行在**传入 chapters** 里的下标，点击回传它（跳章必须用它，过滤/折叠后行号≠章节序号）；
 *   index     —— chapter.index（上游 TocItemUi.id，卷折叠集合 collapsedVolumes 的成员判据）；
 *   level     —— chapter.tocLevel（缩进层，上游 tocIndent）；
 *   wordCount —— chapter.wordCount（「显示字数」菜单项开启时作为次级文本）。
 */
export class TocSheetRow {
  position: number;
  index: number;
  isVolume: boolean;
  title: string;
  isDur: boolean;
  level: number;
  wordCount: string | null;
  collapsed: boolean;

  constructor(position: number, index: number, isVolume: boolean, title: string, isDur: boolean,
    level: number, wordCount: string | null, collapsed: boolean) {
    this.position = position;
    this.index = index;
    this.isVolume = isVolume;
    this.title = title;
    this.isDur = isDur;
    this.level = level;
    this.wordCount = wordCount;
    this.collapsed = collapsed;
  }
}

@Component
export struct TocSheet {
  /** 订阅应用内字号倍数：HosTokens 的 getter 读同一个 AppStorage 键，值变了本组件重绘 */
  @StorageProp('appFontScale') appFontScale: number = 1;
  /** 完整章节列表（宿主已按正/倒序排好） */
  @Prop @Watch('onChaptersChange') chapters: BookChapter[] = [];
  /** 当前阅读章 index（未开卷 -1） */
  @Prop durIndex: number = -1;
  /** 当前阅读章标题 */
  @Prop durTitle: string = '';
  /** 本地书标志（上游「本地书选项」分组条件；宿主未接线时该分组不出现，见 PORTING.md notPorted） */
  @Prop isLocal: boolean = false;
  /** 跳章回调：参数是行在 chapters 里的下标（rebuildRows 保证与传入顺序一致） */
  onChapterClick: (index: number) => void = () => {};
  /** 正序/倒序切换（宿主接线） */
  onReverse: () => void = () => {};
  /** 刷新目录/重分章（宿主接线既有重分章链） */
  onRefresh: () => void = () => {};
  /** 进度定位：回当前章（宿主把列表滚到当前章或触发页内定位） */
  onLocate: () => void = () => {};
  /** 一键缓存（#446 M2 新增）：宿主接 domain/usecase/BatchCacheDownloadUseCase 链；接线前菜单项保持禁用态 */
  onCacheAll: () => void = () => {};
  /** TXT 目录规则（#446 M6 并族）：宿主收底栏后进 ROUTE_TXT_TOC_RULE；接线前菜单项保持禁用态 */
  onTxtTocRule: () => void = () => {};
  /** 菜单键上抛（#446 M7）：键 = detail/DetailOverlays.ets 的 DetailMenuKeys（单源），宿主经既有 infoHost 分派 */
  onMenuAction: (key: string) => void = () => {};

  /** 搜索词；空串 = 不过滤（上游 SetSearchQuery） */
  @State query: string = '';
  /** 正在倒序（菜单「正序/倒序」的选中态镜像，宿主反转后 chapters 引用变化重算行） */
  @State isReverse: boolean = false;
  /** 「显示字数」开关（上游 TocScreen.kt:439 show_word_count） */
  @State showWordCount: boolean = false;
  /** 已折叠卷行的 chapter.index（上游 collapsedVolumes: Set<Int>） */
  @State collapsedVolumes: number[] = [];

  private scroller: Scroller = new Scroller();

  /** 过滤 + 折叠 + 行模型重建（搜索是本地 title 匹配，大小写不敏感；卷行在搜索时也参与匹配） */
  @State private rowSource: TocSheetRow[] = [];

  /** 懒加载数据源实例（rebuildRows 末尾重建，LazyForEach 键变化触发刷新） */
  @State private dataSource: ArrayDataSource = new ArrayDataSource([]);

  private onChaptersChange(): void {
    // 宿主传入新数组（正/倒序或刷新后）时重建懒加载数据源
    this.rebuildRows();
  }

  private rebuildRows(): void {
    const chapters: BookChapter[] = this.chapters;
    const q: string = this.query.trim().toLowerCase();
    // 行下标表：过滤/折叠都只做「删行」，位置要回原始数组下标（跳章回调契约）
    const posOf: Map<BookChapter, number> = new Map();
    const searched: BookChapter[] = [];
    for (let i: number = 0; i < chapters.length; i++) {
      const c: BookChapter = chapters[i];
      posOf.set(c, i);
      if (q.length > 0 && c.title.toLowerCase().indexOf(q) < 0) {
        continue;
      }
      searched.push(c);
    }
    const visible: BookChapter[] = TocHierarchy.filterCollapsed(searched, this.collapsedVolumes);
    const rows: TocSheetRow[] = [];
    for (let i: number = 0; i < visible.length; i++) {
      const c: BookChapter = visible[i];
      const position: number = posOf.get(c) ?? 0;
      rows.push(new TocSheetRow(position, c.index, c.isVolume, c.title, c.index === this.durIndex,
        c.tocLevel, c.wordCount, this.collapsedVolumes.indexOf(c.index) >= 0));
    }
    this.rowSource = rows;
    this.dataSource = new ArrayDataSource(rows);
  }

  aboutToAppear(): void {
    this.rebuildRows();
  }

  /** 卷行折叠开关（上游 TocIntent.ToggleVolume） */
  private toggleVolume(index: number): void {
    const next: number[] = [];
    let removed: boolean = false;
    for (let i: number = 0; i < this.collapsedVolumes.length; i++) {
      const v: number = this.collapsedVolumes[i];
      if (v === index) {
        removed = true;
        continue;
      }
      next.push(v);
    }
    if (!removed) {
      next.push(index);
    }
    this.collapsedVolumes = next;
    this.rebuildRows();
  }

  /** 展开所有卷（#446 M3 新增；纯 UI 态：清空折叠集合后重建行） */
  private expandAllVolumes(): void {
    if (this.collapsedVolumes.length === 0) {
      return;
    }
    this.collapsedVolumes = [];
    this.rebuildRows();
  }

  /** 折叠所有卷（#446 M4 新增；纯 UI 态：收集全部卷行 index 后重建行） */
  private collapseAllVolumes(): void {
    const volumes: number[] = [];
    for (let i: number = 0; i < this.chapters.length; i++) {
      if (this.chapters[i].isVolume) {
        volumes.push(this.chapters[i].index);
      }
    }
    this.collapsedVolumes = volumes;
    this.rebuildRows();
  }

  private onRowClick(row: TocSheetRow): void {
    if (row.isVolume) {
      this.toggleVolume(row.index);
      return;
    }
    this.onChapterClick(row.position);
  }

  /**
   * 「更多」菜单（#446 M1–M8 逐条对位 #424 §四 final 版式，顺序 = M 表序）：
   * M1 回到当前章（原定位钮下移）/ M2 一键缓存（新增，宿主待接）/ M3 展开所有卷 /
   * M4 折叠所有卷 / M5 更新目录（保留）/ M6 TXT 目录规则（并族，宿主待接）/
   * M7 拆分超长章节（DetailMenuKeys 单源分派）/ M8 替换规则 3 项（保留禁用态）。
   * 「显示字数」「正序/倒序」已下移为 L2/L3 切换钮（tocControlsRow），不再进菜单。
   */
  private moreMenuItems(): MenuElement[] {
    const items: MenuElement[] = [];
    // M1 回到当前章：原「定位」图标钮下移进菜单（不新增按钮；沿用自动滚动到当前章语义）
    items.push({
      value: '回到当前章',
      action: () => {
        this.onLocate();
      }
    });
    // M2 一键缓存（新增）：domain 已有 BatchCacheDownloadUseCase；宿主接线前保持禁用态（不做点了无响应的假入口）
    items.push({
      value: '一键缓存',
      enabled: false,
      action: () => {
        this.onCacheAll();
      }
    });
    // M3/M4 展开所有卷 / 折叠所有卷（新增，纯 UI 态）
    items.push({
      value: '展开所有卷',
      action: () => {
        this.expandAllVolumes();
      }
    });
    items.push({
      value: '折叠所有卷',
      action: () => {
        this.collapseAllVolumes();
      }
    });
    // M5 更新目录（保留）
    items.push({
      value: '更新目录',
      action: () => {
        this.onRefresh();
      }
    });
    if (this.isLocal) {
      // M6 TXT 目录规则（并族：原「本地目录规则」占位并入本项；宿主收底栏后进 ROUTE_TXT_TOC_RULE，接线前禁用态）
      items.push({
        value: 'TXT 目录规则',
        enabled: false,
        action: () => {
          this.onTxtTocRule();
        }
      });
      // M7 拆分超长章节（键面 = DetailMenuKeys 单源；宿主经既有 infoHost 分派 toggle + 目录重载）
      items.push({
        value: '拆分超长章节',
        action: () => {
          this.onMenuAction(DetailMenuKeys.TOGGLE_SPLIT_LONG_CHAPTER);
        }
      });
    }
    // M8 替换规则 3 项（保留禁用态；是否接线由替换规则域单独裁定）
    items.push({
      value: '使用替换规则',
      enabled: false,
      action: () => {}
    });
    items.push({
      value: '替换规则标题',
      enabled: false,
      action: () => {}
    });
    items.push({
      value: '添加替换规则',
      enabled: false,
      action: () => {}
    });
    return items;
  }

  /** 缩进：上游 tocIndent = level.coerceIn(0,6) * 16dp，再叠底栏行自身的 16dp 起始边距（HosSpacing.lg = 16） */
  private indentOf(row: TocSheetRow): number {
    const clamped: number = row.level < 0 ? 0 : (row.level > TocHierarchy.MAX_LEVEL ? TocHierarchy.MAX_LEVEL : row.level);
    return HosSpacing.lg + clamped * HosSpacing.lg;
  }

  /**
   * 行主文本样式（上游 ChapterItem :935 bodyMediumEmphasized + Medium / :933 卷行 bodySmallEmphasized + Bold）。
   * HDS TextOptions 只暴露 text + modifier，样式走 TextModifier（@kit.ArkUI）。
   */
  private titleModifier(row: TocSheetRow): TextModifier {
    const modifier: TextModifier = new TextModifier();
    modifier.fontSize(row.isVolume ? HosType.subtitle2 : HosType.body2);
    modifier.fontWeight(row.isVolume || row.isDur ? FontWeight.Medium : FontWeight.Normal);
    modifier.fontColor(row.isDur ? HosColors.emphasize : HosColors.textPrimary);
    return modifier;
  }

  /** 无障碍文案（上游 :880-889 buildList + a11y_current_reading :883） */
  private rowAccessibility(row: TocSheetRow): string {
    const parts: string[] = [row.title];
    if (row.isVolume) {
      parts.push(row.collapsed ? '已折叠' : '已展开');
    }
    if (row.isDur) {
      parts.push('当前阅读');
    }
    if (this.showWordCount && row.wordCount !== null && row.wordCount.length > 0) {
      parts.push('字数 ' + row.wordCount);
    }
    return parts.join('，');
  }

  /** 行卡片选项（HdsListItemCard = 官方列表行原语；当前章底色 = surfaceContainerLow，同上游 :841） */
  private cardOptions(row: TocSheetRow): HdsListItemCardOptions {
    // 次级文本恒在场（关闭时留一个空格，同 ui/common/settings/SwitchRow 的 secondaryText 口径）：
    // HdsListItemCardOptions.textItem 的官方类型 TextItemOptions 未从 @kit.UIDesignKit 导出（导入报 10505001），
    // 故整段按目标类型上下文推导，不声明中间变量。
    const count: string = this.showWordCount && row.wordCount !== null && row.wordCount.length > 0 ? row.wordCount : ' ';
    const options: HdsListItemCardOptions = {
      textItem: {
        primaryText: { text: row.title, modifier: this.titleModifier(row) },
        secondaryText: { text: count }
      },
      cardHeight: HosSizes.rowMinHeight,
      cardBorderRadius: 0,
      cardBackgroundColor: row.isDur ? HosColors.surfaceContainerLow : Color.Transparent,
      onClick: () => {
        this.onRowClick(row);
      },
      accessibilityOptions: {
        accessibilityText: this.rowAccessibility(row)
      }
    };
    if (row.isVolume) {
      // 上游 CollapsibleHeader 的展开箭头（:87-103 ExpandMore + 旋转）：折叠态用 chevron_right 表达
      const icon: SymbolGlyphOptions = {
        symbol: row.collapsed ? $r('sys.symbol.chevron_right') : $r('sys.symbol.chevron_down')
      };
      options.suffixItem = new SuffixIcon({ iconValue: icon });
    }
    return options;
  }

  @Builder
  private emptyList() {
    Column() {
      Text('目录为空')
        .fontSize(HosType.body2)
        .fontColor(HosColors.textTertiary)
    }
    .width('100%')
    .constraintSize({ minHeight: 120 })
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private searchRow() {
    Row() {
      // L1 章节搜索框（独占一行）：官方 Search 组件（docs/ui-baseline.md §3.5 明禁 TextInput 搭搜索框；
      // UIDesignKit 26.0.1 无搜索类组件，见文件头组件选型）
      Search({ value: $$this.query, placeholder: '搜索章节标题' })
        .layoutWeight(1)
        .height(HosSizes.touchTarget)
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .accessibilityText('搜索章节标题')
        .onChange((value: string) => {
          this.query = value;
          this.rebuildRows();
        })
    }
    .width('100%')
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm, bottom: HosSpacing.sm })
  }

  /**
   * L2–L4 控制行（#424 §四 final）：「显示字数」「正序/倒序」自菜单下移为同排切换钮
   * （开=强调底色，关=次级底色），功能菜单钮保留行尾；「定位当前章」不再占按钮位
   * （M1：下移进菜单，沿用自动滚动到当前章；上游 FAB LocationOn 项 TocScreen.kt:302-311）。
   */
  @Builder
  private tocControlsRow() {
    Row({ space: HosSpacing.sm }) {
      Button() {
        Text('显示字数')
          .fontSize(HosType.body3)
          .fontColor(this.showWordCount ? HosColors.onEmphasize : HosColors.textPrimary)
          .maxLines(1)
      }
      .type(ButtonType.Capsule)
      .height(HosSizes.touchTarget)
      .constraintSize({ minWidth: HosSizes.touchTarget })
      .backgroundColor(this.showWordCount ? HosColors.emphasize : HosColors.componentNormal)
      .padding({ left: HosSpacing.md, right: HosSpacing.md })
      .accessibilityText('显示字数' + (this.showWordCount ? '，已开启' : '，未开启'))
      .onClick(() => {
        this.showWordCount = !this.showWordCount;
        this.rebuildRows();
      })
      Button() {
        Text('正序/倒序')
          .fontSize(HosType.body3)
          .fontColor(this.isReverse ? HosColors.onEmphasize : HosColors.textPrimary)
          .maxLines(1)
      }
      .type(ButtonType.Capsule)
      .height(HosSizes.touchTarget)
      .constraintSize({ minWidth: HosSizes.touchTarget })
      .backgroundColor(this.isReverse ? HosColors.emphasize : HosColors.componentNormal)
      .padding({ left: HosSpacing.md, right: HosSpacing.md })
      .accessibilityText('正序/倒序' + (this.isReverse ? '，当前倒序' : '，当前正序'))
      .onClick(() => {
        this.isReverse = !this.isReverse;
        this.onReverse();
      })
      Blank()
      Button() {
        SymbolGlyph($r('sys.symbol.ellipsis_circle'))
          .fontSize(HosSizes.icon)
          .fontColor([HosColors.textPrimary])
      }
      .type(ButtonType.Circle)
      .width(HosSizes.mediumButton)
      .height(HosSizes.mediumButton)
      .backgroundColor(HosColors.componentNormal)
      .accessibilityText('更多目录操作')
      .bindMenu(this.moreMenuItems())
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.sm })
  }

  @Builder
  private progressRow() {
    if (this.durTitle.length > 0) {
      Row() {
        Text((this.durIndex >= 0 ? (this.durIndex + 1) : '-') + ' / ' + this.chapters.length)
          .fontSize(HosType.caption)
          .fontColor(HosColors.textSecondary)
        Text(this.durTitle)
          .fontSize(HosType.body3)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: HosSpacing.sm })
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)
      .padding({ left: HosSpacing.lg, right: HosSpacing.lg, bottom: HosSpacing.xs })
      .accessibilityText('当前阅读：' + this.durTitle)
    }
  }

  @Builder
  private tocRow(row: TocSheetRow) {
    Row() {
      HdsListItemCard(this.cardOptions(row))
    }
    .width('100%')
    .padding({ left: this.indentOf(row) })
  }

  build() {
    Column() {
      this.progressRow()
      this.searchRow()
      this.tocControlsRow()
      if (this.rowSource.length === 0) {
        this.emptyList()
      } else {
        List({ scroller: this.scroller }) {
          LazyForEach(this.dataSource, (row: TocSheetRow) => {
            ListItem() {
              this.tocRow(row)
            }
          }, (row: TocSheetRow) => row.position + '|' + row.title + '|' + (row.isDur ? 1 : 0) + '|'
            + (row.collapsed ? 1 : 0))
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Auto)
        .divider({
          strokeWidth: HosStroke.hairline,
          color: HosColors.separator,
          startMargin: HosSpacing.lg,
          endMargin: HosSpacing.lg
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(HosColors.dialogBackground)
  }
}

/** 本组件私有懒加载数据源（List + LazyForEach 官方形态的最小 IDataSource） */
class ArrayDataSource implements IDataSource {
  private data: TocSheetRow[] = [];
  private listeners: DataChangeListener[] = [];

  constructor(rows: TocSheetRow[]) {
    this.data = rows;
  }

  totalCount(): number {
    return this.data.length;
  }

  getData(index: number): TocSheetRow {
    return this.data[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const pos: number = this.listeners.indexOf(listener);
    if (pos >= 0) {
      this.listeners.splice(pos, 1);
    }
  }
}


// ------------------------------ 预览（@Preview 专段；mock 数据，不依赖 AppModule） ------------------------------

function previewChapters(): BookChapter[] {
  const out: BookChapter[] = [];
  out.push(new BookChapter('/book/vol1', '第一卷 起源', true, 0, '/book', '/book', 0));
  for (let i: number = 1; i <= 19; i++) {
    out.push(new BookChapter('/book/c' + i, '第' + i + '章 示例章节标题', false, 0, '/book', '/book', i));
  }
  return out;
}

@Preview({ title: 'TocSheet', deviceType: 'phone', width: 1080, height: 2340, colorMode: 'light' })
@Component
struct TocSheetPreview {
  build() {
    Column() {
      TocSheet({
        chapters: previewChapters(),
        durIndex: 5,
        durTitle: '第5章 示例章节标题',
        isLocal: true,
        onChapterClick: () => {},
        onReverse: () => {},
        onRefresh: () => {},
        onLocate: () => {}
      })
    }
    .backgroundColor(HosColors.dialogBackground)
  }
}
