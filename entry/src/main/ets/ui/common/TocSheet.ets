import { BookChapter } from '../../data/entities/BookChapter';
import { HosColors, HosRadius, HosSizes, HosSpacing, HosType } from '../theme/HosTokens';
import { AppIcons } from './theme/icons/AppIcons';
import { HosIcon } from './theme/icons/HosIcon';

/**
 * TocSheet —— 全仓唯一的「目录底栏」共享组件（2026-12-13 用户令：目录入口统一，
 * 都拉起一个目录底栏，目录相关操作都收在底栏里）。
 *
 * 上游参照（ReadBookActivity 目录弹层的 sheet 版 + BookInfoScreen 目录预览操作面）：
 *   - ui/book/read/sheet/ReaderBookSheet.kt#ReaderBookTocPage（L653-798）
 *     章节列表（卷行/章节行、当前章高亮与自动定位、正倒序、搜索过滤、跳章）+ 顶部动作条；
 *   - ui/book/info/BookInfoScreen 目录预览的「继续阅读/跳转」操作位。
 *
 * 承载形态：宿主用官方 bindSheet 半模态挂本组件（SheetOptions 值全部官方档位，禁自算）：
 *   .bindSheet(this.show, this.sheet(), {
 *     detents: [SheetSize.MEDIUM, SheetSize.LARGE],   // 官方两档：60% 窗高 / 近全高（ux-design
 *                                                     // 半模态直板机规格 Size-Medium / Size-Regular）
 *     dragBar: true,                                  // 多挡位时 dragBar 默认显示（API 参考 detents 注）
 *     showClose: true,
 *     onDisappear: () => { this.show = false; },
 *   })
 *
 * 数据面：props 传入，组件内不触 DB / AppModule / AppStorage（零生产依赖，@Preview 可 mock）：
 *   chapters   —— 完整章节（含卷行），按传入顺序渲染；过滤只做本地 title 匹配；
 *   durIndex   —— 当前阅读章 chapter.index（未开卷传 -1）；
 *   durTitle   —— 当前阅读章标题（顶栏进度行）。
 * 操作面（全部回调出参，宿主接线）：
 *   onChapterClick(index)   跳章（index = chapter.index）；
 *   onReverse()             正序/倒序切换（宿主翻数组或接 TocHierarchy.reverse）；
 *   onRefresh()             刷新目录 / 重分章（宿主接既有重分章链）；
 *   onLocate()              进度定位（回当前章）。
 * 空态：chapters 为空时显示官方列表规范空态占位（「目录为空」），不做第二套加载态。
 */

/** 底栏单行模型：position 是行在传入 chapters 里的下标，点击回传它（跳章必须用它，过滤后行号≠章节 index）。 */
export class TocSheetRow {
  position: number;
  isVolume: boolean;
  title: string;
  isDur: boolean;

  constructor(position: number, isVolume: boolean, title: string, isDur: boolean) {
    this.position = position;
    this.isVolume = isVolume;
    this.title = title;
    this.isDur = isDur;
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
  /** 跳章回调：参数是 chapter.index（rowsMap 保证与传入下标一致） */
  onChapterClick: (index: number) => void = () => {};
  /** 正序/倒序切换（宿主接线） */
  onReverse: () => void = () => {};
  /** 刷新目录/重分章（宿主接线既有重分章链） */
  onRefresh: () => void = () => {};
  /** 进度定位：回当前章（宿主把列表滚到当前章或触发页内定位） */
  onLocate: () => void = () => {};

  /** 搜索词；空串 = 不过滤 */
  @State query: string = '';
  /** 正在倒序（按钮选中态镜像，宿主反转后 chapters 引用变化重算行） */
  @State isReverse: boolean = false;

  private scroller: Scroller = new Scroller();

  private onChaptersChange(): void {
    // 宿主传入新数组（正/倒序或刷新后）时重建懒加载数据源
    this.rebuildRows();
  }

  /** 过滤 + 行模型重建：本地 title 匹配（大小写不敏感），卷行在搜索时也参与匹配 */
  @State private rowSource: TocSheetRow[] = [];

  /** 懒加载数据源实例（rebuildRows 末尾重建，LazyForEach 键变化触发刷新） */
  @State private dataSource: ArrayDataSource = new ArrayDataSource([]);

  private rebuildRows(): void {
    const q: string = this.query.trim().toLowerCase();
    const rows: TocSheetRow[] = [];
    const chapters: BookChapter[] = this.chapters;
    for (let i: number = 0; i < chapters.length; i++) {
      const c: BookChapter = chapters[i];
      if (q.length > 0 && c.title.toLowerCase().indexOf(q) < 0) {
        continue;
      }
      rows.push(new TocSheetRow(i, c.isVolume, c.title, c.index === this.durIndex));
    }
    this.rowSource = rows;
    this.dataSource = new ArrayDataSource(rows);
  }

  aboutToAppear(): void {
    this.rebuildRows();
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
  private actionRow() {
    Row() {
      // 章节搜索（本地 title 过滤）
      TextInput({ text: $$this.query, placeholder: '搜索章节标题' })
        .layoutWeight(1)
        .height(40)
        .backgroundColor(HosColors.textFieldBackground)
        .borderRadius(HosRadius.textField)
        .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
        .onChange((value: string) => {
          this.query = value;
          this.rebuildRows();
        })
        .accessibilityText('搜索章节标题')
      // 进度定位：回当前章
      Button() {
        HosIcon({ name: AppIcons.INFO, label: '回到当前章', iconSize: HosSizes.icon, tint: HosColors.onEmphasize })
      }
      .type(ButtonType.Circle)
      .width(HosSizes.mediumButton)
      .height(HosSizes.mediumButton)
      .backgroundColor(HosColors.emphasize)
      .margin({ left: HosSpacing.sm })
      .accessibilityText('回到当前章')
      .onClick(() => {
        this.onLocate();
      })
      // 正序/倒序
      Button() {
        HosIcon({ name: AppIcons.CHEVRON_DOWN, label: '正序/倒序切换', iconSize: HosSizes.icon, tint: HosColors.textPrimary })
      }
      .type(ButtonType.Circle)
      .width(HosSizes.mediumButton)
      .height(HosSizes.mediumButton)
      .backgroundColor(HosColors.componentNormal)
      .margin({ left: HosSpacing.sm })
      .accessibilityText(this.isReverse ? '切回正序' : '倒序目录')
      .onClick(() => {
        this.isReverse = !this.isReverse;
        this.onReverse();
      })
      // 刷新目录/重分章
      Button() {
        HosIcon({ name: AppIcons.REFRESH, label: '刷新目录', iconSize: HosSizes.icon, tint: HosColors.textPrimary })
      }
      .type(ButtonType.Circle)
      .width(HosSizes.mediumButton)
      .height(HosSizes.mediumButton)
      .backgroundColor(HosColors.componentNormal)
      .margin({ left: HosSpacing.sm })
      .accessibilityText('刷新目录')
      .onClick(() => {
        this.onRefresh();
      })
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg, top: HosSpacing.sm, bottom: HosSpacing.sm })
  }

  @Builder
  private progressRow() {
    if (this.durTitle.length > 0) {
      Row() {
        Text(`${this.durIndex >= 0 ? (this.durIndex + 1) : '-'} / ${this.chapters.length}`)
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
      .accessibilityText(`当前阅读：${this.durTitle}`)
    }
  }

  @Builder
  private tocRow(row: TocSheetRow) {
    Row() {
      if (row.isVolume) {
        Text(row.title)
          .fontSize(HosType.subtitle2)
          .fontWeight(FontWeight.Medium)
          .fontColor(HosColors.textPrimary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      } else {
        Text(row.title)
          .fontSize(HosType.body2)
          .fontWeight(row.isDur ? FontWeight.Medium : FontWeight.Normal)
          .fontColor(row.isDur ? HosColors.emphasize : HosColors.textPrimary)
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (row.isDur) {
          Text('当前')
            .fontSize(HosType.caption)
            .fontColor(HosColors.emphasize)
            .margin({ left: HosSpacing.sm })
        }
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .constraintSize({ minHeight: HosSizes.rowMinHeight })
    .padding({ left: HosSpacing.lg, right: HosSpacing.lg })
    .backgroundColor(row.isVolume ? HosColors.surfaceContainerLow : Color.Transparent)
    .onClick(() => {
      if (row.isVolume) {
        // 卷行不跳章：保持上游「卷行只展示」的目录弹层口径（ReaderBookSheet 卷行可折叠，
        // 底栏共享版不承载折叠态——折叠属于全屏目录页职责）
        return;
      }
      this.onChapterClick(row.position);
    })
  }

  build() {
    Column() {
      this.progressRow()
      this.actionRow()
      if (this.rowSource.length === 0) {
        this.emptyList()
      } else {
        List({ scroller: this.scroller }) {
          LazyForEach(this.dataSource, (row: TocSheetRow) => {
            ListItem() {
              this.tocRow(row)
            }
          }, (row: TocSheetRow) => `${row.position}|${row.title}|${row.isDur ? 1 : 0}`)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Auto)
        .divider({
          strokeWidth: 0.5,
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
  out.push(new BookChapter('/book/vol1', '第一卷 起源', true, 0));
  for (let i: number = 1; i <= 19; i++) {
    out.push(new BookChapter(`/book/c${i}`, `第${i}章 示例章节标题`, false, 0, '/book', '/book', i));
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
        onChapterClick: () => {},
        onReverse: () => {},
        onRefresh: () => {},
        onLocate: () => {}
      })
    }
    .backgroundColor(HosColors.dialogBackground)
  }
}
