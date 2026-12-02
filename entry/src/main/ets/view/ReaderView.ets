import { AppModule } from '../di/AppModule';
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { ReadBookConfig, ReadTipType } from '../help/config/ReadBookConfig';
import { Logger } from '../utils/AppLog';
import { ReadTheme } from '../common/Constants';
import { AppTheme, ThemeColors } from './Theme';
import { ThemeTokens } from '../ui/theme/ThemeTokens';
import { SettingsSheet } from './SettingsSheet';
import { BookContent, ContentProcessor } from '../help/book/ContentProcessor';
import { createContentProcessor } from '../service/BookContentAdapter';
import { ReplaceRule } from '../data/entities/ReplaceRule';
import { BookmarkSheet } from './BookmarkSheet';
import { Bookmark } from '../data/entities/Bookmark';
import { MarkingSheet } from './MarkingSheet';
import { BookMarking } from '../data/entities/BookMarking';
import { BookMarkingCodec } from '../data/BookMarkingCodec';
import { SaveMarkingUseCase } from '../domain/usecase/SaveMarkingUseCase';
import { util } from '@kit.ArkTS';
import { ReaderPage } from '../feature/reader/core/model/ReaderPage';
import { readerBackgroundAlpha } from '../feature/reader/core/model/ReaderBackgroundAlpha';
import { resolveReaderTipColor } from '../feature/reader/core/model/ReaderTipColor';
import {
  ReaderTipValueContext,
  ReaderTipValueFormatter,
  ReaderTipValueType
} from '../feature/reader/core/model/ReaderTipValue';
import type { ReaderTipValueTypeValue } from '../feature/reader/core/model/ReaderTipValue';
import {
  ReaderMeasuredBlock,
  ReaderMeasuredBlockPageBreak,
  ReaderPaginationConfig,
  ReaderPaginator
} from '../feature/reader/core/layout/ReaderPaginator';
import { TextLayoutService } from '../service/TextLayoutService';
import { SearchHit } from '../service/BookSearchService';
import { InBookSearchModel } from '../ui/book/search/InBookSearchModel';
import { InBookSearchSheet } from '../ui/book/search/InBookSearchSheet';
import { display } from '@kit.ArkUI';
import { batteryInfo } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { EpubBookParser } from '../service/EpubBookParser';
import { OnlineBookParser } from '../service/OnlineBookParser';
import {
  IMAGE_PLACEHOLDER,
  ReaderContentBlock,
  ReaderContentBlocks,
  ReaderImagePathResolver,
  ReaderImageSize,
  ReaderImageTags
} from '../reader/model/ReaderContentBlock';
import {
  ReaderChapterInlineSourceImage,
  ReaderChapterInlineSourceText,
  ReaderChapterSource,
  ReaderChapterSourceBlockHtml,
  ReaderChapterSourceBlockImage,
  ReaderChapterSourceBlockPageBreak,
  ReaderChapterSourceBlockParagraph,
  ReaderChapterSourceBlockText,
  ReaderHtmlSemanticTextResolver
} from '../feature/reader/core/source/ReaderChapterSource';
import { ReaderContentBlockLayout } from '../service/ReaderContentBlockLayout';
import { ReaderImageLoader, ReaderLoadedImage } from './ReaderImageLoader';
import { htmlToReaderText } from "../feature/reader/core/source/ReaderHtmlText";
import { LocalBookSource, LocalSourceKind } from '../model/localBook/LocalBookSource';

const SHEET_TOC: number = 1;
const SHEET_SETTINGS: number = 2;
const SHEET_BOOKMARK: number = 3;
const SHEET_SEARCH: number = 4;
const SHEET_MARKING: number = 5;

/**
 * '#RRGGBB' / '#AARRGGBB' + 0..1 不透明度 -> '#AARRGGBB'。
 * 颜色不是 hex 串（主题包可能存别的写法）时原样返回：宁可保持不透明，也不凭空造一个 ArkUI 不认的色串。
 */
function withAlpha(color: string, alpha: number): string {
  if (color.length === 0 || color.charAt(0) !== '#') {
    return color;
  }
  let hex: string = color.substring(1);
  if (hex.length === 3) {
    hex = hex.charAt(0) + hex.charAt(0) + hex.charAt(1) + hex.charAt(1) + hex.charAt(2) + hex.charAt(2);
  }
  if (hex.length !== 6 && hex.length !== 8) {
    return color;
  }
  const rgb: string = hex.length === 8 ? hex.substring(2) : hex;
  let head: string = Math.round(Math.max(0, Math.min(1, alpha)) * 255).toString(16).toUpperCase();
  if (head.length < 2) {
    head = '0' + head;
  }
  return '#'.concat(head).concat(rgb.toUpperCase());
}

// ---------------------------------------------------------------- 富文本段降级
// <usehtml>…</usehtml> 段在解析层是 ReaderChapterSourceBlockHtml，鸿蒙端没有
// 「HTML → Spanned / ReaderLocalPresentation」的平台解析器（上游是
// AndroidReaderHtmlSemanticTextResolver + AndroidReaderHtmlSourceResolver，后者 800+ 行且依赖
// android.text.Spanned 的 span 体系），所以渲染侧先按「降级为纯文本」的口径处理：
//   - 只留文字：剥掉除 <img> 之外的所有标签，行级标签折成换行；
//   - 图片照旧走已有的图片通道：<img src> 由章节图片解析闭包归一成 EPUB 包内路径；
//   - 实体解码不做 &lt; / &gt;（解码出来会凭空造出一个标签，正文里的转义性子会被当图片）。
// 关键约束：HTML 标签本身绝不能出现在正文里 —— 这正是批 3.2 打开 adaptSpecialStyle 后的回归点。

/** 注释与不可见标签块：剥标签会把 CSS/JS 源码漏给用户，整块删掉。 */

/**
 * 目录面板的一行。
 *
 * 卷章节（BookChapter.isVolume）只是目录里的分组标题、没有正文：点它只展开/折叠，不跳正文；
 * 可读章节按 tocLevel 缩进。position 是它在 chapters 里的下标（= 章节 index）——
 * LazyForEach 给回调的 index 是「当前可见行」的下标，折叠后与章节下标不再一致，不能拿来跳转。
 */
class TocItem {
  readonly chapter: BookChapter;
  readonly position: number;
  /** 缩进层级：取章节的 tocLevel（负值归 0，上限 6），卷与章节同一口径 */
  readonly level: number;
  /** 卷行当前是否折叠；非卷恒 false */
  readonly collapsed: boolean;

  constructor(chapter: BookChapter, position: number, level: number, collapsed: boolean) {
    this.chapter = chapter;
    this.position = position;
    this.level = level;
    this.collapsed = collapsed;
  }
}

/**
 * 目录行懒加载数据源，避免上千章一次性创建组件。展开/折叠后整表重设，可见行数随之变化。
 */
class TocDataSource implements IDataSource {
  private data: TocItem[] = [];
  private listeners: DataChangeListener[] = [];

  setData(data: TocItem[]): void {
    this.data = data;
    for (let i = 0; i < this.listeners.length; i++) {
      this.listeners[i].onDataReloaded();
    }
  }

  totalCount(): number {
    return this.data.length;
  }

  getData(index: number): TocItem {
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

/** ReaderPageRenderItem 的构造参数。 */
interface ReaderPageRenderItemOptions {
  kind: 'Text' | 'Image';
  text?: string;
  imagePath?: string;
  pixelMap?: image.PixelMap;
  widthVp?: number;
  heightVp?: number;
}

/**
 * 图片页的渲染单元：一段文字或一张已解码图片。
 *
 * 图片页不能按页文本（page.text 里图片是 U+FFFC）渲染，只能回到分页器产出的元素：
 * 逐字元素按 paragraphIndex 并回段落文字，图片元素单独成项。文本页仍走原来的
 * pageParagraphs() 路径，保证既有排版不变。
 */
class ReaderPageRenderItem {
  readonly kind: 'Text' | 'Image';
  readonly text: string;
  readonly imagePath: string;
  /** kind === 'Image' 时保证非 null（加载失败的图片在构造前已降级成「[图片]」文本项）。 */
  readonly pixelMap: image.PixelMap | null;
  readonly widthVp: number;
  readonly heightVp: number;

  constructor(options: ReaderPageRenderItemOptions) {
    this.kind = options.kind;
    this.text = options.text !== undefined ? options.text : '';
    this.imagePath = options.imagePath !== undefined ? options.imagePath : '';
    this.pixelMap = options.pixelMap !== undefined ? options.pixelMap : null;
    this.widthVp = options.widthVp !== undefined ? options.widthVp : 0;
    this.heightVp = options.heightVp !== undefined ? options.heightVp : 0;
  }
}

/**
 * 阅读页：正文 + 目录 + 设置。章节切换时写回阅读进度。
 */
@Component
export struct ReaderView {
  @Prop book: Book;
  @Prop config: ReadBookConfig;
  onExit: () => void = () => {};

  @State chapters: BookChapter[] = [];
  @State chapterIndex: number = 0;
  @State content: string = '';
  @State loading: boolean = false;
  /** 半模态内容类型；关闭时不变，避免收起动画期间切换内容 */
  @State sheetType: number = SHEET_TOC;
  @State sheetVisible: boolean = false;
  @State bookmarks: Bookmark[] = [];
  @State markings: BookMarking[] = [];
  @State searchKeyword: string = '';
  @State searchResults: SearchHit[] = [];
  @State searching: boolean = false;
  /** 上一次真正执行完搜索的关键词（结果空态与命中高亮用；与输入框里的草稿值分开） */
  @State searchCommittedKeyword: string = '';
  /** 命中被 BookSearchService 的 80 条上限截断：是正常提前结束，不是错误 */
  @State searchHitLimitReached: boolean = false;
  @State searchErrorMessage: string = '';
  /** 书内搜索状态机（可读章节过滤 / 过期结果丢弃 / 上限哨兵），首次打开面板时按当前章节表构造 */
  private searchModel: InBookSearchModel | null = null;
  /** 分页结果；为空时回退到滚动模式 */
  @State pages: ReaderPage[] = [];
  @State pageIndex: number = 0;
  /** 正文块（文本 + 图片）：滚动兜底与纯文本投影用；图片取不到时在加载阶段被替换成「[图片]」文本块 */
  @State contentBlocks: ReaderContentBlock[] = [];
  /**
   * 正文分段：`[newpage]`（PageBreak）切出来的段，段与段之间由分页器强制换页。
   * 非 @State：分页输入不进渲染，逐段重排只经 paginateChapter()。
   */
  private contentSegments: ReaderContentBlock[][] = [];
  /** 当前章节的图片路径解析闭包（只有 EPUB 有；富文本段里的 <img> 也走它） */
  private imagePathResolver: ReaderImagePathResolver | null = null;
  private areaWidthPx: number = 0;
  /** 进入阅读页的时间，退出时结算阅读时长 */
  private enterTimeMs: number = 0;
  private areaHeightPx: number = 0;
  @State toast: string = '';
  /** 本地书源文件读不到（备份恢复只带回书籍行）：决定空目录提示说的是「没解析到」还是「文件缺失」 */
  @State localFileMissing: boolean = false;
  /** 在线书拉目录失败的原因（已翻成用户能看懂的一句话）；空串表示没有失败 */
  @State tocError: string = '';

  private scroller: Scroller = new Scroller();
  private tocSource: TocDataSource = new TocDataSource();
  /** 已折叠的卷（键是章节 index，与上游 collapsedVolumes 同口径） */
  private collapsedVolumes: Set<number> = new Set<number>();
  /** 位置 → 可读序号（0 起；卷为 -1）。目录行号与底部进度共用，避免每次渲染扫整本目录 */
  private readableOrdinals: number[] = [];
  /** 可读章节数（不含卷）：「共 N 章」与进度条的分母 */
  private readableCount: number = 0;
  /** 正文图片解码缓存（换章清空，见 ReaderImageLoader） */
  private imageLoader: ReaderImageLoader = new ReaderImageLoader();
  /** 图片包内路径 → 原始像素尺寸；分页按它算图片块占位高度 */
  private imageSizes: Map<string, ReaderImageSize> = new Map<string, ReaderImageSize>();
  /** 图片字节读取器：只有本地 EPUB 有；TXT 书为 null（正文里不会有图片块） */
  private imageParser: EpubBookParser | null = null;

  aboutToAppear(): void {
    this.enterTimeMs = Date.now();
    this.initReader();
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.config.theme);
  }

  // ------------------------------------------------------------ 排版取值
  // @Prop 深拷贝会丢类原型，ReadBookConfig 的访问器别名（fontSize / lineHeight /
  // pagePadding / showChapterTitle）与实例方法在这里一律不可用，所有派生值都按
  // 真实字段就地重算；单位口径与上游 LegacyReaderPaginationStyleFactory 逐项对应。

  /** 正文行高（vp）= 字号 × lineSpacingExtra / 10（12 即 1.2 倍） */
  private lineHeightVp(): number {
    return this.config.textSize * (this.config.lineSpacingExtra / 10);
  }

  /** 段距（vp）= 行高 × paragraphSpacing / 10，与上游 paragraphSpacingPx 同口径 */
  private paragraphSpacingVp(): number {
    return this.lineHeightVp() * (this.config.paragraphSpacing / 10);
  }

  /** 上游 Config.isTitleSizeRelative()：null 时按旧值自动识别，< 8 视为相对偏移 */
  private isTitleSizeRelative(): boolean {
    const relative: boolean | null = this.config.titleSizeRelative;
    return relative === null ? this.config.titleSize < 8 : relative;
  }

  /** 上游 Config.resolvedTitleSizeSp()：相对模式 = 正文字号 + 偏移，下限 1sp */
  private titleSizeVp(): number {
    const size: number = this.isTitleSizeRelative()
      ? this.config.textSize + this.config.titleSize
      : this.config.titleSize;
    return Math.max(size, 1);
  }

  /** 上游 resolveWeight()：1 粗体 / 2 细体 / 100..900 直取 / 其余常规 */
  private textWeight(): number {
    const weight: number = this.config.textBold;
    if (weight === 1) {
      return 900;
    }
    if (weight === 2) {
      return 300;
    }
    if (weight >= 100 && weight <= 900) {
      return weight;
    }
    return 400;
  }

  /**
   * 正文区域背景：白天 / 护眼读 bgStr，夜间读 bgStrNight（与 SettingsSheet 同口径）。
   * 上游 ReadBookConfig.bgAlpha（0..100 百分比）经 readerBackgroundAlpha 折算成 0..1 后写进颜色的
   * alpha 通道：bgAlpha=100 时结果与原来那个不透明色等价（'#FF' + 原 RGB），改动前行为不变。
   */
  private pageBackground(): string {
    const base: string = this.config.theme === ReadTheme.DARK ? this.config.bgStrNight : this.config.bgStr;
    return withAlpha(base, readerBackgroundAlpha(this.config.bgAlpha));
  }

  /** 正文颜色：白天 / 护眼读 textColor，夜间读 textColorNight */
  private textColor(): string {
    return this.config.theme === ReadTheme.DARK ? this.config.textColorNight : this.config.textColor;
  }

  /** 正文颜色 '#RRGGBB' / '#AARRGGBB' -> ARGB 数值（只给分页块的样式快照用） */
  private textColorArgb(): number {
    const raw: string = this.textColor();
    const hex: string = raw.charAt(0) === '#' ? raw.substring(1) : raw;
    const value: number = parseInt(hex, 16);
    if (Number.isNaN(value)) {
      return 0xff111111;
    }
    if (hex.length <= 6) {
      // 不透明色补上 alpha；加法而不是位或，避免 32 位整数符号问题
      return 0xff000000 + value;
    }
    return value;
  }

  private isNightTheme(): boolean {
    return this.config.theme === ReadTheme.DARK;
  }

  /** ARGB 数值 -> '#AARRGGBB'（ArkUI 只认色串，不认上游的 int 颜色）。 */
  private argbToHex(argb: number): string {
    let hex: string = (argb >>> 0).toString(16).toUpperCase();
    while (hex.length < 8) {
      hex = '0' + hex;
    }
    return '#'.concat(hex);
  }

  /**
   * 页眉 / 页脚提示色：配置值 0 表示「跟随正文字色」而不是透明（判断落在
   * ReaderTipColor.resolveReaderTipColor 里），这里只负责挑白天 / 夜间的那一格。
   */
  private tipColorArgb(isHeader: boolean): number {
    const configured: number = isHeader
      ? (this.isNightTheme() ? this.config.tipHeaderColorNight : this.config.tipHeaderColor)
      : (this.isNightTheme() ? this.config.tipFooterColorNight : this.config.tipFooterColor);
    return resolveReaderTipColor(configured, this.textColorArgb());
  }

  /** 分隔线颜色：-1 = 未设置，退回副文字色。 */
  private tipDividerHex(): string {
    if (this.config.tipDividerColor === -1) {
      return this.colors().subText;
    }
    return this.argbToHex(this.config.tipDividerColor);
  }

  private tipDividerVisible(isHeader: boolean): boolean {
    return isHeader ? this.config.showHeaderLine : this.config.showFooterLine;
  }

  /** 上游 ReadTipType（int 常量）-> ReaderTipValueType（本端字符串查封）。 */
  private tipTypeValue(type: number): ReaderTipValueTypeValue {
    if (type === ReadTipType.tipChapterTitle) {
      return ReaderTipValueType.CHAPTER_TITLE;
    }
    if (type === ReadTipType.tipTime) {
      return ReaderTipValueType.TIME;
    }
    if (type === ReadTipType.tipBattery) {
      return ReaderTipValueType.BATTERY;
    }
    if (type === ReadTipType.tipPage) {
      return ReaderTipValueType.PAGE;
    }
    if (type === ReadTipType.tipTotalProgress) {
      return ReaderTipValueType.TOTAL_PROGRESS;
    }
    if (type === ReadTipType.tipPageAndTotal) {
      return ReaderTipValueType.PAGE_AND_TOTAL;
    }
    if (type === ReadTipType.tipBookName) {
      return ReaderTipValueType.BOOK_NAME;
    }
    if (type === ReadTipType.tipTimeBattery) {
      return ReaderTipValueType.TIME_BATTERY;
    }
    if (type === ReadTipType.tipChapterTitleArrow) {
      return ReaderTipValueType.CHAPTER_TITLE_ARROW;
    }
    if (type === ReadTipType.tipCustom) {
      return ReaderTipValueType.CUSTOM;
    }
    if (type === ReadTipType.tipWholeBookPage) {
      return ReaderTipValueType.WHOLE_BOOK_PAGE;
    }
    if (type === ReadTipType.tipWholeBookPageAndProgress) {
      return ReaderTipValueType.WHOLE_BOOK_PAGE_AND_PROGRESS;
    }
    // 9/10/11/13..17 是上游用专用图标与「经典样式」另画的一批，ReaderTipValue 不覆盖，落空串。
    return ReaderTipValueType.NONE;
  }

  /** 槽位（0 左 / 1 中 / 2 右）里的 ReadTipType 原值。 */
  private tipSlotRaw(isHeader: boolean, slot: number): number {
    if (isHeader) {
      if (slot === 0) {
        return this.config.tipHeaderLeft;
      }
      if (slot === 1) {
        return this.config.tipHeaderMiddle;
      }
      return this.config.tipHeaderRight;
    }
    if (slot === 0) {
      return this.config.tipFooterLeft;
    }
    if (slot === 1) {
      return this.config.tipFooterMiddle;
    }
    return this.config.tipFooterRight;
  }

  /** 槽位里的自定义模板（tipCustom 时用）。 */
  private tipSlotCustom(isHeader: boolean, slot: number): string {
    if (isHeader) {
      if (slot === 0) {
        return this.config.customTipHeaderLeft;
      }
      if (slot === 1) {
        return this.config.customTipHeaderMiddle;
      }
      return this.config.customTipHeaderRight;
    }
    if (slot === 0) {
      return this.config.customTipFooterLeft;
    }
    if (slot === 1) {
      return this.config.customTipFooterMiddle;
    }
    return this.config.customTipFooterRight;
  }

  /** 电池百分比：上游取系统 BatteryManager，本端取 batteryInfo.batterySOC。 */
  private batteryPercent(): number {
    const soc: number = batteryInfo.batterySOC;
    return Math.max(0, Math.min(100, Math.round(soc)));
  }

  private timeText(): string {
    const now: Date = new Date();
    const hour: number = now.getHours();
    const minute: number = now.getMinutes();
    return (hour < 10 ? '0' : '').concat(hour.toString()).concat(':')
      .concat(minute < 10 ? '0' : '').concat(minute.toString());
  }

  /** 与 progressText 同一口径的百分比数值（提示行的 {ReadProgress} 用）。 */
  private progressPercent(): number {
    if (this.readableCount <= 0) {
      return 0;
    }
    const pages: number = Math.max(this.pages.length, 1);
    const within: number = pages > 1 ? this.pageIndex / pages : 0;
    const ordinal: number = this.readableOrdinalOf(this.chapterIndex);
    const position: number = ordinal >= 0 ? ordinal : 0;
    return Math.round(((position + within) * 100) / this.readableCount);
  }

  /**
   * 提示行取值上下文。整书页数（wholeBookPage*）本端没有「全书分页」缓存，传 null
   * 让 formatter 退回「本章页码」——正是上游「整书页数还没算出来」时的那个兜底分支。
   */
  private tipContext(): ReaderTipValueContext {
    const pageCount: number = Math.max(this.pages.length, 0);
    return new ReaderTipValueContext({
      bookName: this.book.name,
      chapterTitle: this.currentTitle(),
      time: this.timeText(),
      batteryPercent: this.batteryPercent(),
      chapterIndex: Math.max(this.readableOrdinalOf(this.chapterIndex), 0),
      chapterCount: Math.max(this.readableCount, 0),
      pageIndex: Math.max(this.pageIndex, 0),
      pageCount: pageCount,
      readProgress: this.progressPercent().toString().concat('%'),
      pageCountText: pageCount > 0 ? pageCount.toString() : ReaderTipValueFormatter.UNKNOWN_PAGE_COUNT,
      wholeBookPageIndex: null,
      wholeBookPageCount: null
    });
  }

  private tipText(isHeader: boolean, slot: number): string {
    const type: ReaderTipValueTypeValue = this.tipTypeValue(this.tipSlotRaw(isHeader, slot));
    if (type === ReaderTipValueType.NONE) {
      return '';
    }
    return ReaderTipValueFormatter.format(type, this.tipContext(), this.tipSlotCustom(isHeader, slot));
  }

  private tipFontSize(isHeader: boolean): number {
    return isHeader ? this.config.headerFontSize : this.config.footerFontSize;
  }

  /** 三槽全空（都是 tipNone 或未覆盖类型）时整行不占位。 */
  private tipRowVisible(isHeader: boolean): boolean {
    return this.tipText(isHeader, 0).length > 0 ||
      this.tipText(isHeader, 1).length > 0 ||
      this.tipText(isHeader, 2).length > 0;
  }

  /**
   * 页眉 / 页脚提示行（上游 ReaderTipRowLayout 那一行）。
   *
   * 平台替身（C 类）：上游按 FontMetrics 的 ascent/descent 算基线（headerBaseline /
   * footerBaseline / extent），ArkUI 不暴露 FontMetrics，本端只保证三槽先后关系、
   * 内边距、字号、颜色、分隔线与上游一致，基线级对齐不复刻。
   * 详见 feature/reader/core/PORTING.md §3。
   */
  @Builder
  tipRow(isHeader: boolean) {
    Column() {
      // 三槽各占满行宽、靠自身 textAlign 贴到左 / 中 / 右：槽位为空时不挤占别槽的位置。
      Stack() {
        Text(this.tipText(isHeader, 0))
          .width('100%')
          .textAlign(TextAlign.Start)
          .fontSize(this.tipFontSize(isHeader))
          .fontColor(this.argbToHex(this.tipColorArgb(isHeader)))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.tipText(isHeader, 1))
          .width('100%')
          .textAlign(TextAlign.Center)
          .fontSize(this.tipFontSize(isHeader))
          .fontColor(this.argbToHex(this.tipColorArgb(isHeader)))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(this.tipText(isHeader, 2))
          .width('100%')
          .textAlign(TextAlign.End)
          .fontSize(this.tipFontSize(isHeader))
          .fontColor(this.argbToHex(this.tipColorArgb(isHeader)))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .width('100%')
      .alignContent(Alignment.Center)

      if (this.tipDividerVisible(isHeader)) {
        Divider()
          .strokeWidth(1)
          .color(this.tipDividerHex())
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({
      left: isHeader ? this.config.headerPaddingLeft : this.config.footerPaddingLeft,
      right: isHeader ? this.config.headerPaddingRight : this.config.footerPaddingRight,
      top: isHeader ? this.config.headerPaddingTop : this.config.footerPaddingTop,
      bottom: isHeader ? this.config.headerPaddingBottom : this.config.footerPaddingBottom
    })
    .backgroundColor(this.pageBackground())
  }

  /**
   * 分页器在段末往页文本里写 '\n'（段间不加分隔符的续行不写），所以按 '\n' 切出的非空项就是本页的段落。
   * 空项只可能出现在段末正好落在页尾时的终止符，丢掉它才不会在页脚多出一行。
   */
  private splitParagraphs(text: string): string[] {
    const lines: string[] = text.split('\n');
    const out: string[] = [];
    for (let i = 0; i < lines.length; i++) {
      if (lines[i].length > 0) {
        out.push(lines[i]);
      }
    }
    return out;
  }

  /** 当前页的段落（分页模式渲染单位） */
  private pageParagraphs(): string[] {
    if (this.pages.length === 0 || this.pageIndex < 0 || this.pageIndex >= this.pages.length) {
      return [];
    }
    return this.splitParagraphs(this.pages[this.pageIndex].text);
  }

  /** 整章段落（分页失败回退到滚动模式时用） */
  private contentParagraphs(): string[] {
    return this.splitParagraphs(this.content);
  }

  /** 段后间距：最后一段不加，否则页尾会多出一段空白（分页时也没给它留位置） */
  private paragraphSpacingFor(index: number): number {
    return index + 1 < this.pageParagraphs().length ? this.paragraphSpacingVp() : 0;
  }

  /** 当前页是否含图片元素：含图片才走元素渲染分支，纯文本页保持既有按段渲染 */
  private pageHasImage(): boolean {
    if (this.pages.length === 0 || this.pageIndex < 0 || this.pageIndex >= this.pages.length) {
      return false;
    }
    for (const element of this.pages[this.pageIndex].elements) {
      if (element.kind === 'Image') {
        return true;
      }
    }
    return false;
  }

  /**
   * 图片页的渲染单元：逐字元素按 paragraphIndex 并回段落，图片元素按分页算出的宽高单独成项。
   *
   * 为什么不能直接用页文本：分页器把图片写成 U+FFFC 占位符（page.text），拿它渲染只会显示
   * 一个豆腐块。图片页必须回到元素层，图片才能变成 Image() 组件。
   *
   * 文本仍按段落流式排版（与文本页同一套字号/行距），不逐行绝对定位：分页器的行坐标是按
   * 逐字测量算的，和 ArkUI 实际排版有亚像素差，硬套绝对坐标反而会跳行。
   */
  private pageRenderItems(): ReaderPageRenderItem[] {
    const items: ReaderPageRenderItem[] = [];
    if (this.pages.length === 0 || this.pageIndex < 0 || this.pageIndex >= this.pages.length) {
      return items;
    }
    const page: ReaderPage = this.pages[this.pageIndex];
    const density: number = TextLayoutService.densityPx();
    let text: string = '';
    let paragraphIndex: number = -1;
    for (const element of page.elements) {
      if (element.kind === 'Text') {
        if (text.length > 0 && element.paragraphIndex !== paragraphIndex) {
          items.push(new ReaderPageRenderItem({ kind: 'Text', text: text }));
          text = '';
        }
        if (text.length === 0) {
          paragraphIndex = element.paragraphIndex;
        }
        text += element.value;
        continue;
      }
      if (element.kind === 'Image') {
        if (text.length > 0) {
          items.push(new ReaderPageRenderItem({ kind: 'Text', text: text }));
          text = '';
        }
        const loaded: ReaderLoadedImage | null = this.imageLoader.get(element.source);
        if (loaded === null) {
          // 解码缓存里没有（超限淘汰 / 换章后未重新解码）：占位一行，绝不空着
          items.push(new ReaderPageRenderItem({ kind: 'Text', text: IMAGE_PLACEHOLDER }));
          continue;
        }
        items.push(new ReaderPageRenderItem({
          kind: 'Image',
          imagePath: element.source,
          pixelMap: loaded.pixelMap,
          widthVp: element.bounds.width / density,
          heightVp: element.bounds.height / density
        }));
      }
    }
    if (text.length > 0) {
      items.push(new ReaderPageRenderItem({ kind: 'Text', text: text }));
    }
    return items;
  }

  /** 上游 titleMode：0 居左 / 1 居中 / 2 隐藏，即 2 表示不显示章节标题 */
  private showChapterTitle(): boolean {
    return this.config.titleMode !== 2;
  }

  private currentTitle(): string {
    if (this.chapterIndex >= 0 && this.chapterIndex < this.chapters.length) {
      return this.chapters[this.chapterIndex].title;
    }
    return '';
  }

  /**
   * 进度：只数可读章节——卷没有正文，既不占分母也不占序号（上游语义：卷只是分组标题）。
   * 没有卷的书分母/序号与整本目录完全一致，行为不变。
   */
  private progressText(): string {
    if (this.readableCount <= 0) {
      return '--';
    }
    // 章节级百分比：按可读章节数折算，章节内再按页码细分
    const pages: number = Math.max(this.pages.length, 1);
    const within: number = pages > 1 ? this.pageIndex / pages : 0;
    const ordinal: number = this.readableOrdinalOf(this.chapterIndex);
    const position: number = ordinal >= 0 ? ordinal : 0;
    const percent: number = Math.round(((position + within) * 100) / this.readableCount);
    const chapterPart: string = (position + 1).toString() + '/' + this.readableCount.toString();
    const pagePart: string = pages > 1 ? ' · ' + (this.pageIndex + 1).toString() + '/' + pages.toString() : '';
    return chapterPart + pagePart + ' · ' + percent.toString() + '%';
  }

  private emptyHint(): string {
    if (this.chapters.length === 0) {
      if (this.localFileMissing) {
        return '本地文件缺失，请重新导入该书';
      }
      if (this.tocError.length > 0) {
        return '目录拉取失败：' + this.tocError;
      }
      return '未解析到章节，请返回书架重新导入';
    }
    const chapter: BookChapter = this.chapters[this.chapterIndex];
    if (chapter !== undefined && chapter.isVolume) {
      return '卷标题没有正文，请点开卷内章节阅读';
    }
    if (this.readableCount === 0) {
      return '本书目录只有卷，没有可读的章节';
    }
    return '本章暂无内容';
  }

  // ------------------------------------------------------------ 卷 / 可读章节
  // 上游 BookChapter.isVolume 语义：卷只是目录里的分组标题，本身不含正文，子章节才可读。
  // 阅读页的三条硬约束都落在这里：目录里卷不可点正文、上一章/下一章跳过卷、
  // 落点（进度 / 书签 / 划线 / 搜索命中）若是卷则收敛到卷内第一个可读章节。

  /** 重建「位置 → 可读序号」表与可读章节数（载入目录时调一次） */
  private prepareReadableIndexes(list: BookChapter[]): void {
    const ordinals: number[] = [];
    let readable: number = 0;
    for (let i: number = 0; i < list.length; i++) {
      if (list[i].isVolume) {
        ordinals.push(-1);
        continue;
      }
      ordinals.push(readable);
      readable++;
    }
    this.readableOrdinals = ordinals;
    this.readableCount = readable;
  }

  /** 位置对应的可读序号（0 起）；越界或卷返回 -1 */
  private readableOrdinalOf(position: number): number {
    if (position < 0 || position >= this.readableOrdinals.length) {
      return -1;
    }
    return this.readableOrdinals[position];
  }

  /** 从 from 起步按 delta（±1）找最近的可读章节；找不到返回 -1 */
  private findReadable(from: number, delta: number): number {
    let target: number = from + delta;
    while (target >= 0 && target < this.chapters.length) {
      if (!this.chapters[target].isVolume) {
        return target;
      }
      target += delta;
    }
    return -1;
  }

  /**
   * 把任意落点收敛到可读章节：本身可读就原样返回；是卷则先向卷内（向后）找，
   * 再向前找（书末卷兜底）；整本目录都没有可读章节返回 -1。
   */
  private normalizeReadableIndex(position: number): number {
    if (position < 0 || position >= this.chapters.length) {
      return -1;
    }
    if (!this.chapters[position].isVolume) {
      return position;
    }
    const forward: number = this.findReadable(position, 1);
    return forward >= 0 ? forward : this.findReadable(position, -1);
  }

  /** 目录行重算（载入目录 / 打开面板 / 展开折叠后） */
  private refreshToc(): void {
    this.tocSource.setData(this.buildTocItems());
  }

  /** 目录行的缩进层级：tocLevel 归一到 0..6，避免脏数据把标题挤出屏幕 */
  private tocLevelOf(chapter: BookChapter): number {
    if (chapter.tocLevel <= 0) {
      return 0;
    }
    return Math.min(chapter.tocLevel, 6);
  }

  /**
   * 目录行：卷渲染成可折叠的分组标题，可读章节按 tocLevel 缩进。
   *
   * 折叠口径对齐上游 filterCollapsedToc 的两种场景：
   *   1. 目录没有层级（全是 tocLevel 0，典型是 TXT 分卷）：靠 isVolume 界定卷边界，
   *      折叠某卷后隐藏它到下一卷之间的所有非卷章节；
   *   2. 目录有层级（EPUB 嵌套目录）：用栈记被折叠卷的层级，栈非空时跳过更深层的子项。
   */
  private buildTocItems(): TocItem[] {
    const items: TocItem[] = [];
    let hasLevels: boolean = false;
    for (let i: number = 0; i < this.chapters.length; i++) {
      if (this.chapters[i].tocLevel > 0) {
        hasLevels = true;
        break;
      }
    }
    if (!hasLevels) {
      let collapsed: boolean = false;
      for (let i: number = 0; i < this.chapters.length; i++) {
        const chapter: BookChapter = this.chapters[i];
        if (chapter.isVolume) {
          const folded: boolean = this.collapsedVolumes.has(chapter.index);
          items.push(new TocItem(chapter, i, this.tocLevelOf(chapter), folded));
          collapsed = folded;
          continue;
        }
        if (!collapsed) {
          items.push(new TocItem(chapter, i, this.tocLevelOf(chapter), false));
        }
      }
      return items;
    }
    const collapsedLevels: number[] = [];
    for (let i: number = 0; i < this.chapters.length; i++) {
      const chapter: BookChapter = this.chapters[i];
      const level: number = this.tocLevelOf(chapter);
      while (collapsedLevels.length > 0 && collapsedLevels[collapsedLevels.length - 1] >= level) {
        collapsedLevels.pop();
      }
      const visible: boolean = collapsedLevels.length === 0;
      const folded: boolean = chapter.isVolume && this.collapsedVolumes.has(chapter.index);
      if (visible) {
        items.push(new TocItem(chapter, i, level, folded));
      }
      if (folded) {
        collapsedLevels.push(level);
      }
    }
    return items;
  }

  /** 卷行点击：只展开/折叠子章节，不跳正文 */
  private toggleVolume(position: number): void {
    if (position < 0 || position >= this.chapters.length) {
      return;
    }
    const chapter: BookChapter = this.chapters[position];
    if (!chapter.isVolume) {
      return;
    }
    if (this.collapsedVolumes.has(chapter.index)) {
      this.collapsedVolumes.delete(chapter.index);
    } else {
      this.collapsedVolumes.add(chapter.index);
    }
    this.refreshToc();
  }

  /** 目录行号：按可读序号编号（卷不占号），与底部进度「N/M」同一口径 */
  private chapterNumberText(item: TocItem): string {
    const ordinal: number = this.readableOrdinalOf(item.position);
    return (ordinal >= 0 ? ordinal + 1 : 0).toString();
  }

  private showToast(message: string): void {
    this.toast = message;
    setTimeout(() => {
      if (this.toast === message) {
        this.toast = '';
      }
    }, 1600);
  }

  private async initReader(): Promise<void> {
    this.loading = true;
    try {
      let list: BookChapter[] = await AppModule.chapters.getChapterList(this.book.bookUrl);
      if (list.length === 0) {
        // 库里没有目录：按书重解析一次并落库（上游 ReadBook 打开时同序行为）。
        // 本地书解源文件，在线书走书源；两边的失败原因都不伪造，交给 emptyHint 说明白。
        list = await this.repairToc();
      }
      this.chapters = list;
      this.prepareReadableIndexes(list);
      let index: number = this.book.durChapterIndex;
      if (index < 0 || index >= list.length) {
        index = 0;
      }
      // 上次进度可能停在卷上（卷没有正文）：收敛到卷内第一个可读章节，打开书不再落到空章
      this.chapterIndex = list.length === 0 ? 0 : this.normalizeReadableIndex(index);
      this.refreshToc();
      await this.loadChapter();
    } catch (err) {
      Logger.error('initReader failed: ' + JSON.stringify(err));
      this.chapters = [];
      this.content = '';
    } finally {
      this.loading = false;
    }
  }

  /**
   * 目录为空时的补解析。分派口径与上游 ReadBook 打开时一致：
   *   本地书 → 解源文件（LocalBook.getChapterList），落库后返回；
   *   在线书 → 走书源 ruleToc（OnlineBookParser.parseChapters 内部已落库，见该文件头）。
   *
   * 本地书源文件缺失时置 localFileMissing（备份恢复后的常态），不做任何伪造；
   * 在线书失败时把 describe() 翻好的原因存进 tocError，由空态文案直出，避免"点了没反应"。
   */
  private async repairToc(): Promise<BookChapter[]> {
    this.tocError = '';
    if (AppModule.isLocalBook(this.book)) {
      if (LocalBookSource.kindOf(this.book) === LocalSourceKind.MISSING) {
        this.localFileMissing = true;
        return [];
      }
      this.localFileMissing = false;
      try {
        const chapters: BookChapter[] = await AppModule.parserOf(this.book).parseChapters(this.book);
        if (chapters.length > 0) {
          await AppModule.chapters.insert(this.book.bookUrl, chapters);
        }
        return chapters;
      } catch (err) {
        Logger.error('ReaderView repairToc(local) failed: ' + (err as Error).message);
        return [];
      }
    }
    try {
      // 在线书的目录由解析器自己落库（chapters + books 统计），这里不再重复 insert
      return await AppModule.parserOf(this.book).parseChapters(this.book);
    } catch (err) {
      const reason: string = OnlineBookParser.describe(err instanceof Error ? err as Error : new Error(String(err)));
      Logger.error('ReaderView repairToc(online) failed: ' + reason);
      this.tocError = reason;
      return [];
    }
  }

  private async loadChapter(): Promise<void> {
    if (this.chapters.length === 0) {
      this.content = '';
      this.contentBlocks = [];
      this.contentSegments = [];
      return;
    }
    const current: BookChapter = this.chapters[this.chapterIndex];
    if (current === undefined || current.isVolume) {
      // 卷章节没有正文（上游语义：卷只是分组标题，子章节才可读）：
      // 直接清空并跳过 ContentProcessor，不拿空串去跑整条正文管线
      this.content = '';
      this.contentBlocks = [];
      this.contentSegments = [];
      this.pages = [];
      this.pageIndex = 0;
      return;
    }
    this.loading = true;
    try {
      const chapter: BookChapter = current;
      const parser = AppModule.parserOf(this.book);
      const raw: string = await parser.loadChapterContent(this.book, chapter);
      // 正文处理只走这一处，阶段顺序与上游 ContentProcessor 一致：
      //   缩进 → null 哨兵 → 去重复标题 → 段落重排 → 简繁转换 → 替换净化 → 加标题 → NBSP → 切段。
      // 规则读取留在调用方（管线本身同步）；阅读页自己渲染章节标题，这里 includeTitle 传 false 避免标题重复。
      const rules: ReplaceRule[] = await AppModule.replaceRules.getAll();
      // 图片通道：只有本地 EPUB 解析器能按包内路径取字节；TXT 书传 null（标签按旧行为剥掉）
      const imageParser: EpubBookParser | null = parser instanceof EpubBookParser ? parser : null;
      this.imageParser = imageParser;
      this.imageLoader.clear();
      const resolver: ReaderImagePathResolver | null =
        imageParser === null ? null : this.imageResolverFor(chapter, imageParser);
      this.imagePathResolver = resolver;
      // 首行缩进由管线阶段 0 拼进正文（渲染层没有缩进通道），所以要把阅读设置传进工厂
      const processor: ContentProcessor = createContentProcessor(
        this.book, chapter, rules, this.config.paragraphIndent, resolver);
      const bookContent: BookContent = processor.getContent(raw, false);
      // 「切段」（MixedContentSegments.paragraphs）之后是「解析」：
      //   [newpage]              → PageBreak
      //   <usehtml>…</usehtml>   → Html 块（语义文本由本文件的平台解析器降级成纯文本）
      //   其余                    → Paragraph（段内 <img> 切成行内 Image）
      // 解析失败（没有解析器却遇到 <usehtml>）会按上游 requireNotNull 口径整章失败，绝不静默漏标记。
      const htmlResolver: ReaderHtmlSemanticTextResolver =
        (html: string): string => this.htmlSemanticText(html);
      const source: ReaderChapterSource = processor.parseChapterSource(
        bookContent, this.chapterIndex, false, htmlResolver);
      // 语义块 → 渲染块分段（PageBreak 是分段边界），再把图片字节读出来解码：
      // 失败的在 prepareChapterImages 里降级成「[图片]」
      this.contentSegments = await this.prepareChapterSegments(this.buildRenderSegments(source));
      this.contentBlocks = this.flattenSegments(this.contentSegments);
      // 书签/划线摘录与滚动兜底仍用纯文本投影（图片投影成「[图片]」，不把标签漏给用户）
      this.content = ReaderContentBlocks.textProjection(this.contentBlocks);
      this.pages = [];
      this.pageIndex = 0;
      this.paginateChapter();
    } catch (err) {
      Logger.error('loadChapter failed: ' + JSON.stringify(err));
      this.content = '';
      this.contentBlocks = [];
      this.contentSegments = [];
      // 在线书的失败原因（无书源 / 规则不支持 / 网络失败）翻成一句话直出；本地书保持原文案
      const reason: string = AppModule.isLocalBook(this.book) ? ''
        : OnlineBookParser.describe(err instanceof Error ? err as Error : new Error(String(err)));
      this.showToast(reason.length > 0 ? '正文加载失败：' + reason : '正文加载失败');
    } finally {
      this.loading = false;
    }
  }

  /** 图片路径解析闭包：把当前章节的 <img src> 解析成 EPUB 包内路径，取不到返回 null */
  private imageResolverFor(chapter: BookChapter, parser: EpubBookParser): ReaderImagePathResolver {
    return (src: string): string | null => {
      const path: string = parser.resolveImagePath(this.book, chapter, src);
      return path.length > 0 ? path : null;
    };
  }

  /**
   * Html 块（`<usehtml>…</usehtml>`）的平台语义解析器 —— 上游 AndroidReaderHtmlSemanticTextResolver
   * 在鸿蒙端的降级实现。
   *
   * 为什么是降级而不是完整移植：上游把一个 HTML 片段解析成 android.text.Spanned（含 span 样式、
   * 段首装饰、ruby、行内图），鸿蒙端没有这条通道（ReaderChapterBlockMeasurer /
   * AndroidReaderHtmlSourceResolver 都未移植）。本批只保证**标记不进正文**：
   *   - HTML 标签全部剥掉，行级标签折成换行（htmlToReaderText）；
   *   - 段内 <img> 保留成标签，再走已有的图片通道（ReaderImageTags.parse → ReaderContentBlock.image）；
   *   - <img src> 用当前章节的图片解析闭包归一成 EPUB 包内路径（TXT 书没有闭包，原样保留）。
   * 解析层（Html 块的 semanticLength）与渲染层调用的是同一个方法，语义长度与屏幕文字不会各说各话。
   */
  private htmlSemanticText(html: string): string {
    const text: string = htmlToReaderText(html);
    const resolver: ReaderImagePathResolver | null = this.imagePathResolver;
    return resolver === null ? text : ReaderImageTags.rewrite(text, resolver);
  }

  /**
   * 解析产物（ReaderChapterSource.blocks）→ 渲染块分段。
   *
   * 逐块映射（这是「解析层」和「渲染层」之间唯一的接缝）：
   *   Paragraph(items) → 现有文本/图片通道：Text 仍按 <img> 标签再扫一遍（守住单引号 src 这类旧边角），
   *                      Image 走已有的图片块通道（鸿蒙端没有行内图通道，按块级图片渲染，见
   *                      reader/model/ReaderContentBlock 的取舍说明）
   *   PageBreak        → 分段边界：分页时插入分页器已有的 ReaderMeasuredBlockPageBreak
   *   Html             → htmlSemanticText 降级成纯文本段落（标签不显示），段内 <img> 仍走图片通道
   *   Text（标题块）    → 普通文本（includeTitle = false 时不会出现；出现也不丢字）
   *   Image（整章图片） → 图片块
   * BlankLine / BgmScene 没有渲染通道：空行由段距表达，BGM 胶囊随朗读链路一起未移植。
   */
  private buildRenderSegments(source: ReaderChapterSource): ReaderContentBlock[][] {
    const segments: ReaderContentBlock[][] = [];
    let current: ReaderContentBlock[] = [];
    for (const block of source.blocks) {
      if (block instanceof ReaderChapterSourceBlockPageBreak) {
        if (current.length > 0) {
          segments.push(current);
          current = [];
        }
        continue;
      }
      if (block instanceof ReaderChapterSourceBlockParagraph) {
        for (const item of block.items) {
          if (item instanceof ReaderChapterInlineSourceText) {
            this.pushTextBlocks(current, item.value);
          } else if (item instanceof ReaderChapterInlineSourceImage) {
            if (item.source.length > 0) {
              current.push(ReaderContentBlock.image(item.source, item.source));
            } else {
              current.push(ReaderContentBlock.text(IMAGE_PLACEHOLDER));
            }
          }
        }
        continue;
      }
      if (block instanceof ReaderChapterSourceBlockHtml) {
        this.pushTextBlocks(current, this.htmlSemanticText(block.value));
        continue;
      }
      if (block instanceof ReaderChapterSourceBlockImage) {
        if (block.source.length > 0) {
          current.push(ReaderContentBlock.image(block.source, block.source));
        }
        continue;
      }
      if (block instanceof ReaderChapterSourceBlockText) {
        this.pushTextBlocks(current, block.value);
      }
    }
    if (current.length > 0) {
      segments.push(current);
    }
    return segments;
  }

  /** 一段文本 → 正文块：按换行拆段，段内 <img> 标签切成独立图片块（与旧 fromParagraphs 同一口径）。 */
  private pushTextBlocks(out: ReaderContentBlock[], text: string): void {
    const lines: string[] = text.split('\n');
    for (const line of lines) {
      for (const block of ReaderImageTags.parse(line)) {
        out.push(block);
      }
    }
  }

  /** 分段拍平：滚动兜底与纯文本投影只需要线性块序列。 */
  private flattenSegments(segments: ReaderContentBlock[][]): ReaderContentBlock[] {
    const blocks: ReaderContentBlock[] = [];
    for (const segment of segments) {
      for (const block of segment) {
        blocks.push(block);
      }
    }
    return blocks;
  }

  /** 逐段解码图片：imageSizes 是整章共用的一张表，所以在段循环外重置一次。 */
  private async prepareChapterSegments(segments: ReaderContentBlock[][]): Promise<ReaderContentBlock[][]> {
    this.imageSizes = new Map<string, ReaderImageSize>();
    const out: ReaderContentBlock[][] = [];
    for (const segment of segments) {
      out.push(await this.prepareChapterImages(segment));
    }
    return out;
  }

  /**
   * 读取并解码本章图片：成功的图片块保留（原始像素尺寸记进 imageSizes），失败的替换成「[图片]」文本块。
   *
   * 为什么在加载阶段一次做完：分页需要图片原始像素尺寸、渲染需要 PixelMap，两者都是异步的；
   * 放进 build() 会把渲染变成异步流程。图片型 EPUB 通常一章一张图，一次加载的开销可以接受；
   * 解码结果有上限缓存（ReaderImageLoader.CACHE_LIMIT），超出的按最旧淘汰。
   */
  private async prepareChapterImages(blocks: ReaderContentBlock[]): Promise<ReaderContentBlock[]> {
    const parser: EpubBookParser | null = this.imageParser;
    if (parser === null) {
      return this.replaceImagesWithPlaceholder(blocks);
    }
    const maxWidthPx: number = Math.max(this.contentWidthPx(), 1);
    const maxHeightPx: number = Math.max(this.contentHeightPx(), 1);
    const out: ReaderContentBlock[] = [];
    for (const block of blocks) {
      if (block.kind !== 'Image') {
        out.push(block);
        continue;
      }
      const bytes: ArrayBuffer | null = await parser.readImageBytes(this.book, block.imagePath);
      if (bytes === null) {
        out.push(ReaderContentBlock.text(IMAGE_PLACEHOLDER));
        continue;
      }
      const loaded: ReaderLoadedImage | null = await this.imageLoader.decode(
        block.imagePath, bytes, maxWidthPx, maxHeightPx);
      if (loaded === null) {
        out.push(ReaderContentBlock.text(IMAGE_PLACEHOLDER));
        continue;
      }
      this.imageSizes.set(block.imagePath, new ReaderImageSize(loaded.widthPx, loaded.heightPx));
      out.push(block);
    }
    return out;
  }

  /** 没有图片通道时把图片块降级成占位文本（理论上不会出现，兜住脏数据） */
  private replaceImagesWithPlaceholder(blocks: ReaderContentBlock[]): ReaderContentBlock[] {
    const out: ReaderContentBlock[] = [];
    for (const block of blocks) {
      out.push(block.kind === 'Image' ? ReaderContentBlock.text(IMAGE_PLACEHOLDER) : block);
    }
    return out;
  }

  /** 视口尺寸（px）：onAreaChange 还没测量时用屏幕尺寸兜底，图片解码上限不能是 1px */
  private viewportWidthPx(): number {
    if (this.areaWidthPx > 0) {
      return this.areaWidthPx;
    }
    try {
      return display.getDefaultDisplaySync().width;
    } catch (err) {
      return 720;
    }
  }

  private viewportHeightPx(): number {
    if (this.areaHeightPx > 0) {
      return this.areaHeightPx;
    }
    try {
      return display.getDefaultDisplaySync().height;
    } catch (err) {
      return 1280;
    }
  }

  /** 正文内容区宽/高（px）：分页与图片解码上限共用同一口径 */
  private contentWidthPx(): number {
    const density: number = TextLayoutService.densityPx();
    const width: number = this.viewportWidthPx() - (this.config.paddingLeft + this.config.paddingRight) * density;
    return width > 0 ? width : this.viewportWidthPx();
  }

  private contentHeightPx(): number {
    const density: number = TextLayoutService.densityPx();
    const height: number = this.viewportHeightPx() - (this.config.paddingTop + this.config.paddingBottom) * density;
    return height > 0 ? height : this.viewportHeightPx();
  }

  /** 打开书内搜索面板（状态机在 InBookSearchModel；按打开时的章节表新建，换书/重开即作废旧结果） */
  private openSearch(): void {
    this.searchResults = [];
    this.searchCommittedKeyword = '';
    this.searchHitLimitReached = false;
    this.searchErrorMessage = '';
    this.searchModel = new InBookSearchModel(this.book, this.chapters);
    this.sheetType = SHEET_SEARCH;
    this.sheetVisible = true;
  }

  /**
   * 书内搜索：匹配/上下文切片在 service/BookSearchService（SearchContentRepository 的 1:1 产物），
   * InBookSearchModel 负责「只把可读章节交给搜索 / 丢弃过期结果 / 80 条上限」三件事。
   * 上限哨兵不是错误：旧实现把它当异常，命中超过 80 条会整批丢弃并提示「搜索失败」。
   */
  private async doSearch(): Promise<void> {
    const key: string = this.searchKeyword.trim();
    if (key.length === 0 || this.searching) {
      return;
    }
    if (this.searchModel === null) {
      this.searchModel = new InBookSearchModel(this.book, this.chapters);
    }
    const model: InBookSearchModel = this.searchModel;
    model.updateChapters(this.chapters);
    model.keyword = key;
    this.searching = true;
    await model.search();
    this.searchResults = model.hits;
    this.searchCommittedKeyword = model.committedKeyword;
    this.searchHitLimitReached = model.hitLimitReached;
    this.searchErrorMessage = model.errorMessage;
    this.searching = model.searching;
  }

  private jumpToChapter(index: number): void {
    // 搜索命中的是章节下标；万一是卷（老数据）也收敛到可读章节，绝不再显示空正文
    const target: number = this.normalizeReadableIndex(index);
    if (target < 0) {
      this.showToast('该章节没有正文');
      return;
    }
    this.sheetVisible = false;
    this.chapterIndex = target;
    this.loadChapter();
    this.saveProgress();
  }

  private async openBookmarks(): Promise<void> {
    await this.loadBookmarks();
    this.sheetType = SHEET_BOOKMARK;
    this.sheetVisible = true;
  }

  private async loadBookmarks(): Promise<void> {
    try {
      this.bookmarks = await AppModule.bookmarks.getByBook(this.book.bookUrl);
    } catch (err) {
      Logger.error('loadBookmarks failed: ' + (err as Error).message);
      this.showToast('书签加载失败');
    }
  }

  /** 在当前章节加书签（章节级定位，chapterPos 暂为 0） */
  private async addBookmark(): Promise<void> {
    try {
      const exists: boolean = await AppModule.bookmarks.exists(this.book.bookUrl, this.chapterIndex, 0);
      if (exists) {
        this.showToast('本章已有书签');
        return;
      }
      const chapter: BookChapter = this.chapters[this.chapterIndex];
      const bm: Bookmark = new Bookmark();
      bm.time = Date.now();
      bm.bookName = this.book.name;
      bm.bookAuthor = this.book.author;
      bm.bookUrl = this.book.bookUrl;
      bm.chapterIndex = this.chapterIndex;
      bm.chapterPos = 0;
      bm.chapterName = chapter === undefined ? '' : chapter.title;
      bm.content = this.content.length > 60 ? this.content.substring(0, 60) : this.content;
      await AppModule.bookmarks.insert(bm);
      await this.loadBookmarks();
      this.showToast('已添加书签');
    } catch (err) {
      Logger.error('addBookmark failed: ' + (err as Error).message);
      this.showToast('添加书签失败');
    }
  }

  private jumpToBookmark(bm: Bookmark): void {
    this.sheetVisible = false;
    const target: number = this.normalizeReadableIndex(bm.chapterIndex);
    if (target < 0) {
      this.showToast('章节已变化，无法跳转');
      return;
    }
    this.chapterIndex = target;
    this.loadChapter();
    this.saveProgress();
  }

  private async deleteBookmark(bm: Bookmark): Promise<void> {
    try {
      await AppModule.bookmarks.delete(bm.time);
      await this.loadBookmarks();
      this.showToast('已删除书签');
    } catch (err) {
      Logger.error('deleteBookmark failed: ' + (err as Error).message);
      this.showToast('删除书签失败');
    }
  }

  /** 打开划线笔记面板并刷新列表 */
  private async openMarkings(): Promise<void> {
    await this.loadMarkings();
    this.sheetType = SHEET_MARKING;
    this.sheetVisible = true;
  }

  private async loadMarkings(): Promise<void> {
    try {
      this.markings = await AppModule.markings.getByBook(this.book.name, this.book.author, null);
    } catch (err) {
      Logger.error('loadMarkings failed: ' + (err as Error).message);
      this.showToast('划线加载失败');
    }
  }

  /** 本章第一段（非空行）；占位实现把它当作整章划线的摘录 */
  private firstParagraph(): string {
    const lines: string[] = this.content.split('\n');
    for (let i = 0; i < lines.length; i++) {
      const text: string = lines[i].trim();
      if (text.length > 0) {
        return text;
      }
    }
    return '';
  }

  /**
   * 占位：整章划线。真正的文本选择（长按选区 → 划线段落）后续再做，
   * 这里先取本章第一段作为 bookText、段首偏移作为 chapterPos 把链路跑通。
   */
  private async addChapterMarking(): Promise<void> {
    if (this.chapters.length === 0) {
      this.showToast('章节未加载');
      return;
    }
    const excerpt: string = this.firstParagraph();
    if (excerpt.length === 0) {
      this.showToast('本章暂无内容');
      return;
    }
    try {
      // 落库统一走上游 domain/usecase/SaveMarkingUseCase.kt 的落地：
      // 同锚点（章序 + 章内位置 + 归一化文本）已存在则原地更新，否则新增；id 用 Uuid。
      const position: number = Math.max(this.content.indexOf(excerpt), 0);
      const existing: BookMarking | null = await AppModule.saveMarkings.find(this.book.name, this.book.author,
        this.chapterIndex, position, excerpt);
      if (existing !== null) {
        this.showToast('本章已划线');
        return;
      }
      const chapter: BookChapter = this.chapters[this.chapterIndex];
      await AppModule.saveMarkings.save(this.book.name, this.book.author, this.book.bookUrl,
        this.chapterIndex, position, excerpt, SaveMarkingUseCase.DEFAULT_STYLE,
        chapter === undefined ? '' : chapter.title);
      await this.loadMarkings();
      this.showToast('已划线本章');
    } catch (err) {
      Logger.error('addChapterMarking failed: ' + (err as Error).message);
      this.showToast('划线失败');
    }
  }

  private jumpToMarking(marking: BookMarking): void {
    this.sheetVisible = false;
    // chapterIndex 在上游是可空列（BookMarking.chapterIndex: Int?）；没有章序的标记无法定位
    if (marking.chapterIndex === null) {
      this.showToast('章节已变化，无法跳转');
      return;
    }
    const target: number = this.normalizeReadableIndex(marking.chapterIndex);
    if (target < 0) {
      this.showToast('章节已变化，无法跳转');
      return;
    }
    this.chapterIndex = target;
    this.loadChapter();
    this.saveProgress();
  }

  private async deleteMarking(marking: BookMarking): Promise<void> {
    try {
      await AppModule.markings.delete(marking.id);
      await this.loadMarkings();
      this.showToast('已删除划线');
    } catch (err) {
      Logger.error('deleteMarking failed: ' + (err as Error).message);
      this.showToast('删除划线失败');
    }
  }

  /**
   * 正文分段 → 分页器要的「已测量块」。
   *
   * PageBreak 不需要改分页器：ReaderMeasuredBlockPageBreak 落在 processBlock 的默认分支 →
   * advanceColumn()，而 advanceColumn() 在页/栏还没有内容时直接返回，所以章首或连续的分页标记
   * 不会造出空白页。分页器（62/62 页保真的产物）一行未动。
   *
   * 分段各自调用 buildBlocks，语义坐标（chapterPosition）会在每段重新从 0 起算；它只随元素透传、
   * 不参与排版计算，渲染侧按「元素顺序 + paragraphIndex」成段，因此不影响分页结果。
   */
  private measuredBlocks(fontSizePx: number, lineHeightPx: number): ReaderMeasuredBlock[] {
    const measured: ReaderMeasuredBlock[] = [];
    const colorArgb: number = this.textColorArgb();
    for (let i: number = 0; i < this.contentSegments.length; i++) {
      if (i > 0) {
        measured.push(new ReaderMeasuredBlockPageBreak());
      }
      // 文本块逐字测量复用 TextLayoutService；图片块按原始像素尺寸单独成块（ReaderMeasuredBlockImage）
      for (const block of ReaderContentBlockLayout.buildBlocks(
        this.getUIContext(), this.contentSegments[i], fontSizePx, lineHeightPx,
        colorArgb, this.imageSizes)) {
        measured.push(block);
      }
    }
    return measured;
  }

  /**
   * 把当前正文排版成页。尺寸未知或测量失败时清空 pages，界面回退到滚动模式。
   */
  private paginateChapter(): void {
    if (this.contentSegments.length === 0 || this.areaWidthPx <= 0 || this.areaHeightPx <= 0) {
      this.pages = [];
      return;
    }
    try {
      const density: number = TextLayoutService.densityPx();
      const fontSizePx: number = this.config.textSize * density;
      // 上游把行距存成 1/10 倍数（lineSpacingExtra = 12 即 1.2 倍），这里换算回倍数再乘字号
      const lineHeightPx: number = fontSizePx * (this.config.lineSpacingExtra / 10);
      const blocks: ReaderMeasuredBlock[] = this.measuredBlocks(fontSizePx, lineHeightPx);
      const config = new ReaderPaginationConfig({
        chapterIndex: this.chapterIndex,
        chapterTitle: this.currentTitle(),
        viewportWidthPx: Math.round(this.areaWidthPx),
        viewportHeightPx: Math.round(this.areaHeightPx),
        // 四边内边距各自取值（上游 paddingLeft/Top/Right/Bottom 分档存，面板里也是四个滑杆）
        paddingLeftPx: this.config.paddingLeft * density,
        paddingTopPx: this.config.paddingTop * density,
        paddingRightPx: this.config.paddingRight * density,
        paddingBottomPx: this.config.paddingBottom * density,
        lineHeightPx: lineHeightPx,
        baselineOffsetPx: lineHeightPx * 0.8,
        // 段距直接进分页：上游 paragraphSpacingPx = 正文行高 × paragraphSpacing / 10
        paragraphSpacingPx: lineHeightPx * (this.config.paragraphSpacing / 10)
      });
      const result: ReaderPage[] = ReaderPaginator.paginateBlocks(blocks, config);
      this.pages = result;
      if (this.pageIndex >= result.length) {
        this.pageIndex = Math.max(result.length - 1, 0);
      }
    } catch (err) {
      Logger.error('paginate failed: ' + (err as Error).message);
      this.pages = [];
    }
  }

  private prevPage(): void {
    if (this.pageIndex > 0) {
      this.pageIndex -= 1;
      this.saveProgress();
      return;
    }
    this.goChapter(-1);
  }

  private nextPage(): void {
    if (this.pageIndex + 1 < this.pages.length) {
      this.pageIndex += 1;
      this.saveProgress();
      return;
    }
    this.goChapter(1);
  }

  private async saveProgress(): Promise<void> {
    if (this.chapterIndex < 0) {
      // 整本目录只有卷时没有可读章节落点：别把 -1 写进进度
      return;
    }
    try {
      await AppModule.books.upReadProgress(this.book.bookUrl, this.chapterIndex, this.pageIndex);
    } catch (err) {
      Logger.error('saveProgress failed: ' + JSON.stringify(err));
    }
  }

  private scrollToTop(): void {
    setTimeout(() => {
      this.scroller.scrollTo({ xOffset: 0, yOffset: 0 });
    }, 16);
  }

  /**
   * 上一章 / 下一章：跳过卷章节（卷没有正文，不能让翻页停在空章上）。
   * 到书首/书尾的提示沿用旧口径；目录只有卷时同样落到「没有可读章节」的提示。
   */
  private async goChapter(delta: number): Promise<void> {
    let target: number = -1;
    if (this.chapterIndex >= 0 && this.chapterIndex < this.chapters.length) {
      target = this.findReadable(this.chapterIndex, delta);
    } else {
      // chapterIndex 为 -1（目录只有卷 / 尚未定位）：从目录相应的一端开始扫
      target = delta > 0 ? this.findReadable(-1, 1) : this.findReadable(this.chapters.length, -1);
    }
    if (target < 0) {
      this.showToast(delta > 0 ? '已经是最后一章' : '已经是第一章');
      return;
    }
    this.chapterIndex = target;
    await this.loadChapter();
    await this.saveProgress();
    this.scrollToTop();
  }

  private async jumpTo(position: number): Promise<void> {
    this.sheetVisible = false;
    const target: number = this.normalizeReadableIndex(position);
    if (target < 0 || target === this.chapterIndex) {
      return;
    }
    this.chapterIndex = target;
    await this.loadChapter();
    await this.saveProgress();
    this.scrollToTop();
  }

  private openToc(): void {
    this.refreshToc();
    this.sheetType = SHEET_TOC;
    this.sheetVisible = true;
  }

  private async exitReader(): Promise<void> {
    await this.saveProgress();
    if (this.enterTimeMs > 0) {
      await AppModule.books.addReadTime(this.book.bookUrl, Date.now() - this.enterTimeMs);
      this.enterTimeMs = 0;
    }
    this.onExit();
  }

  private applyConfig(next: ReadBookConfig): void {
    // 缩进是正文管线的产物，只重排分页不会变；其他排版参数只影响分页
    const indentChanged: boolean = next.paragraphIndent !== this.config.paragraphIndent;
    this.config = next;
    this.persistConfig(next);
    this.pageIndex = 0;
    if (indentChanged) {
      this.loadChapter();
      return;
    }
    // 字号/行距/段距/四边内边距/分段参数变了，已有分页作废重排
    this.paginateChapter();
  }

  private async persistConfig(next: ReadBookConfig): Promise<void> {
    try {
      await AppModule.settings.saveReadConfig(next);
    } catch (err) {
      Logger.error('saveReadConfig failed: ' + JSON.stringify(err));
    }
  }

  @Builder
  topBar() {
    Row() {
      Text('返回')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 8, top: 10, bottom: 10 })
        .accessibilityText('返回书架')
        .onClick(() => {
          this.exitReader();
        })

      Column() {
        Text(this.book.name)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.colors().text)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.currentTitle())
          .fontSize(11)
          .fontColor(this.colors().subText)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 8, right: 8 })

      Text('书签')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 8, top: 10, bottom: 10 })
        .accessibilityText('打开书签')
        .onClick(() => {
          this.openBookmarks();
        })

      Text('划线')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 8, top: 10, bottom: 10 })
        .accessibilityText('打开划线笔记')
        .onClick(() => {
          this.openMarkings();
        })

      Text('目录')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 8, top: 10, bottom: 10 })
        .accessibilityText('打开目录')
        .onClick(() => {
          this.openToc();
        })

      Text('设置')
        .fontSize(15)
        .fontColor(this.colors().accent)
        .padding({ left: 8, right: 4, top: 10, bottom: 10 })
        .accessibilityText('阅读设置')
        .onClick(() => {
          this.sheetType = SHEET_SETTINGS;
          this.sheetVisible = true;
        })
    }
    .width('100%')
    .height(52)
    .padding({ left: 12, right: 12 })
    .backgroundColor(this.colors().surface)
  }

  @Builder
  bottomBar() {
    Row() {
      Text('上一章')
        .fontSize(14)
        .fontColor(this.colors().accent)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .padding({ top: 12, bottom: 12 })
        .accessibilityText('上一章')
        .onClick(() => {
          this.goChapter(-1);
        })

      Text(this.progressText())
        .fontSize(12)
        .fontColor(this.colors().subText)
        .width(150)
        .textAlign(TextAlign.Center)

      Text('下一章')
        .fontSize(14)
        .fontColor(this.colors().accent)
        .layoutWeight(1)
        .textAlign(TextAlign.Center)
        .padding({ top: 12, bottom: 12 })
        .accessibilityText('下一章')
        .onClick(() => {
          this.goChapter(1);
        })
    }
    .width('100%')
    .backgroundColor(this.colors().surface)
  }

  @Builder
  tocContent() {
    Column() {
      Row() {
        Text('目录')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.colors().text)
        Blank()
        Text('搜索')
          .fontSize(14)
          .fontColor(this.colors().accent)
          .margin({ right: 12 })
          .accessibilityText('搜索本书内容')
          .onClick(() => {
            this.openSearch();
          })
        Text('共 ' + this.readableCount.toString() + ' 章')
          .fontSize(12)
          .fontColor(this.colors().subText)
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })

      List() {
        LazyForEach(this.tocSource, (item: TocItem) => {
          ListItem() {
            if (item.chapter.isVolume) {
              // 卷：分组标题，只展开/折叠，点它不跳正文（卷本身没有正文）
              Row() {
                Text(item.collapsed ? '▸' : '▾')
                  .fontSize(12)
                  .fontColor(this.colors().subText)
                  .width(20)
                Text(item.chapter.title)
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(this.colors().text)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
              }
              .width('100%')
              .height(46)
              .padding({ left: 16 + item.level * 16, right: 16 })
              .backgroundColor(this.colors().background)
              .accessibilityText('卷 ' + item.chapter.title
                + (item.collapsed ? ' 已折叠，点击展开' : ' 已展开，点击折叠'))
              .onClick(() => {
                this.toggleVolume(item.position);
              })
            } else {
              Row() {
                Text(this.chapterNumberText(item))
                  .fontSize(12)
                  .fontColor(item.position === this.chapterIndex ? this.colors().accent : this.colors().subText)
                  .width(44)
                Text(item.chapter.title)
                  .fontSize(14)
                  .fontColor(item.position === this.chapterIndex ? this.colors().accent : this.colors().text)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
                if (item.position === this.chapterIndex) {
                  Text('阅读中')
                    .fontSize(11)
                    .fontColor(this.colors().accent)
                }
              }
              .width('100%')
              .height(46)
              .padding({ left: 16 + item.level * 16, right: 16 })
              .accessibilityText('第' + this.chapterNumberText(item) + '章 ' + item.chapter.title)
              .onClick(() => {
                this.jumpTo(item.position);
              })
            }
          }
        }, (item: TocItem) => {
          // 折叠状态进 key：展开/折叠后卷行必须重建，不然箭头与可见行会沿用旧节点
          return item.chapter.bookUrl + '_' + item.chapter.index.toString()
            + (item.chapter.isVolume ? (item.collapsed ? '_c' : '_e') : '');
        })
      }
      .width('100%')
      .layoutWeight(1)
      .cachedCount(8)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().surface)
  }

  @Builder
  settingsContent() {
    SettingsSheet({
      config: this.config,
      onChange: (next: ReadBookConfig) => {
        this.applyConfig(next);
      },
      onClose: () => {
        this.sheetVisible = false;
      }
    })
  }

  /**
   * 书内搜索面板：直接挂 ui/book/search 的既有组件（不在这里手拼第二套搜索 UI）。
   * 组件用的是 List + ListItem + TextInput/Button + LoadingProgress，命中摘要按关键词高亮。
   */
  @Builder
  searchContent() {
    InBookSearchSheet({
      keyword: this.searchKeyword,
      committedKeyword: this.searchCommittedKeyword,
      hits: this.searchResults,
      searching: this.searching,
      hitLimitReached: this.searchHitLimitReached,
      errorMessage: this.searchErrorMessage,
      theme: this.config.theme,
      onKeywordChange: (value: string) => {
        this.searchKeyword = value;
      },
      onSearch: () => {
        this.doSearch();
      },
      onJump: (hit: SearchHit) => {
        this.jumpToChapter(hit.chapterIndex);
      }
    })
  }

  /** 目录/搜索之外的半模态高度：书签 420、划线 460、设置 380 */
  private sheetHeight(): number {
    if (this.sheetType === SHEET_BOOKMARK) {
      return 420;
    }
    if (this.sheetType === SHEET_MARKING) {
      return 460;
    }
    return 380;
  }

  @Builder
  sheetContent() {
    if (this.sheetType === SHEET_TOC) {
      this.tocContent()
    } else if (this.sheetType === SHEET_SEARCH) {
      this.searchContent()
    } else if (this.sheetType === SHEET_BOOKMARK) {
      BookmarkSheet({
        bookmarks: this.bookmarks,
        theme: this.config.theme,
        onJump: (bm: Bookmark) => {
          this.jumpToBookmark(bm);
        },
        onDelete: (bm: Bookmark) => {
          this.deleteBookmark(bm);
        },
        onAdd: () => {
          this.addBookmark();
        }
      })
    } else if (this.sheetType === SHEET_MARKING) {
      MarkingSheet({
        markings: this.markings,
        theme: this.config.theme,
        onJump: (marking: BookMarking) => {
          this.jumpToMarking(marking);
        },
        onDelete: (marking: BookMarking) => {
          this.deleteMarking(marking);
        },
        onAdd: () => {
          this.addChapterMarking();
        }
      })
    } else {
      this.settingsContent()
    }
  }

  /**
   * 图片页正文：段落文字 + Image() 图片。
   *
   * Image() 的入参是 PixelMap（ArkUI 的 Image 只接受 PixelMap / ResourceStr / DrawableDescriptor，
   * 不接受 ArrayBuffer）：字节由 EpubBookParser.readImageBytes 从 zip 读出，再经 ReaderImageLoader
   * 用 ImageKit 解码。加载失败的图片在 pageRenderItems() 里已经降级成「[图片]」文本项。
   */
  @Builder
  imagePageItems() {
    ForEach(this.pageRenderItems(), (item: ReaderPageRenderItem, index: number) => {
      if (item.kind === 'Image') {
        Row() {
          if (item.pixelMap !== null) {
            Image(item.pixelMap)
              .width(item.widthVp)
              .height(item.heightVp)
              .objectFit(ImageFit.Contain)
              .accessibilityText('正文图片')
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.Center)
        .margin({ bottom: this.paragraphSpacingVp() })
      } else {
        Text(item.text)
          .width('100%')
          .fontSize(this.config.textSize)
          .lineHeight(this.lineHeightVp())
          .fontColor(this.textColor())
          .fontWeight(this.textWeight())
          .margin({ bottom: this.paragraphSpacingVp() })
      }
    }, (item: ReaderPageRenderItem, index: number) => {
      return this.pageIndex.toString() + '|' + index.toString() + '|' + item.kind + '|' +
        (item.kind === 'Image' ? item.imagePath : item.text);
    })
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        this.topBar()

        // 页眉提示行：放在正文区之外，不参与 onAreaChange 的测量面积，分页结果不变
        if (this.tipRowVisible(true)) {
          this.tipRow(true)
        }

        Stack() {
          if (this.pages.length > 0) {
            Column() {
              if (this.showChapterTitle() && this.pageIndex === 0) {
                Text(this.currentTitle())
                  .width('100%')
                  .fontSize(this.titleSizeVp())
                  .fontWeight(FontWeight.Bold)
                  .fontColor(this.textColor())
                  .margin({
                    top: this.config.titleTopSpacing,
                    bottom: this.config.titleBottomSpacing
                  })
              }
              if (this.pageHasImage()) {
                // 图片页：按分页器产出的元素渲染（文本并回段落 + 图片用 Image()）
                this.imagePageItems()
              } else {
                // 一段一个 Text：ArkUI 的 Text 没有段间距属性，只能按段拆开各自留 bottom margin
                ForEach(this.pageParagraphs(), (paragraph: string, index: number) => {
                  Text(paragraph)
                    .width('100%')
                    .fontSize(this.config.textSize)
                    .lineHeight(this.lineHeightVp())
                    .fontColor(this.textColor())
                    .fontWeight(this.textWeight())
                    .margin({ bottom: this.paragraphSpacingFor(index) })
                }, (paragraph: string, index: number) => {
                  // key 带上正文：只靠 index 时换页/换章会复用旧节点而不刷新
                  return this.pageIndex.toString() + '|' + index.toString() + '|' + paragraph;
                })
              }
            }
            .width('100%')
            .height('100%')
            .alignItems(HorizontalAlign.Start)
            .padding({
              left: this.config.paddingLeft,
              top: this.config.paddingTop,
              right: this.config.paddingRight,
              bottom: this.config.paddingBottom
            })

            Row() {
              Column()
                .width('34%')
                .height('100%')
                .onClick(() => {
                  this.prevPage();
                })
              Column()
                .layoutWeight(1)
                .height('100%')
              Column()
                .width('34%')
                .height('100%')
                .onClick(() => {
                  this.nextPage();
                })
            }
            .width('100%')
            .height('100%')
          } else {
            Scroll(this.scroller) {
          Column() {
            if (this.showChapterTitle()) {
              Text(this.currentTitle())
                .width('100%')
                .fontSize(this.titleSizeVp())
                .fontWeight(FontWeight.Bold)
                .fontColor(this.textColor())
                .margin({
                  top: this.config.titleTopSpacing,
                  bottom: this.config.titleBottomSpacing
                })
            }
            // 滚动兜底模式同样按段渲染；段后间距统一留，末段尾距对可滚动内容不可见
            ForEach(this.contentParagraphs(), (paragraph: string, index: number) => {
              Text(paragraph)
                .width('100%')
                .fontSize(this.config.textSize)
                .lineHeight(this.lineHeightVp())
                .fontColor(this.textColor())
                .fontWeight(this.textWeight())
                .margin({ bottom: this.paragraphSpacingVp() })
            }, (paragraph: string, index: number) => {
              return index.toString() + '|' + paragraph;
            })
            if (this.content.length === 0) {
              Text(this.loading ? '正在加载…' : this.emptyHint())
                .width('100%')
                .fontSize(14)
                .fontColor(this.colors().subText)
                .margin({ top: 12 })
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .padding({
            left: this.config.paddingLeft,
            top: this.config.paddingTop,
            right: this.config.paddingRight,
            bottom: this.config.paddingBottom
          })
        }
            .width('100%')
            .height('100%')
            .scrollBar(BarState.Off)
          }
        }
        .width('100%')
        .layoutWeight(1)
        // 正文区域底色取阅读配置（bgStr / bgStrNight），工具栏与面板仍用主题色板
        .backgroundColor(this.pageBackground())
        .onAreaChange((oldValue: Area, newValue: Area) => {
          const w: number = Number(newValue.width) * TextLayoutService.densityPx();
          const h: number = Number(newValue.height) * TextLayoutService.densityPx();
          if (w > 0 && h > 0 && (Math.abs(w - this.areaWidthPx) > 2 || Math.abs(h - this.areaHeightPx) > 2)) {
            this.areaWidthPx = w;
            this.areaHeightPx = h;
            this.paginateChapter();
          }
        })

        // 页脚提示行：同样在正文区之外
        if (this.tipRowVisible(false)) {
          this.tipRow(false)
        }

        this.bottomBar()
      }
      .width('100%')
      .height('100%')

      if (this.toast.length > 0) {
        Text(this.toast)
          .fontSize(14)
          .fontColor(ThemeTokens.tokensOf(this.config.theme).colors.fontOnPrimary)
          .backgroundColor(ThemeTokens.tokensOf(this.config.theme).colors.scrimThick)
          .borderRadius(18)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .margin({ bottom: 72 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
    .bindSheet(this.sheetVisible, this.sheetContent(), {
      height: (this.sheetType === SHEET_TOC || this.sheetType === SHEET_SEARCH) ? SheetSize.LARGE : this.sheetHeight(),
      dragBar: true,
      showClose: false,
      backgroundColor: this.colors().surface,
      onDisappear: () => {
        this.sheetVisible = false;
        // 收起面板即作废还在跑的那次搜索，别再回调到已隐藏的列表上
        if (this.searchModel !== null) {
          this.searchModel.cancel();
        }
      }
    })
  }
}
