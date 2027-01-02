import { AppModule } from '../di/AppModule';
import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { ReadBookConfig } from '../help/config/ReadBookConfig';
import { ReadTipType } from '../constant/ReadTipType';
import { Logger } from '../utils/AppLog';
import { ColorUtils } from '../ui/common/theme/ColorUtils';
import { ReadTheme } from '../common/Constants';
import { AppTheme, ThemeColors } from './Theme';
import { SettingsSheet } from './SettingsSheet';
import { BookContent, ContentProcessor } from '../help/book/ContentProcessor';
import { createContentProcessor } from '../service/BookContentAdapter';
import { ReplaceRule } from '../data/entities/ReplaceRule';
import { AppToast, BookSheet, BookSheetTab, bookSheetLastTab, saveBookSheetLastTab } from '../ui/common';
import {
  BookInfoBookUi,
  BookInfoIntent,
  BookInfoIntentKind,
  BookInfoMenuAction
} from '../ui/book/info/BookInfoContract';
import { BookInfoActionHost, BookInfoActionSinks } from '../ui/book/info/BookInfoActionHost';
import { BookInfoPanels } from '../ui/book/info/BookInfoPanels';
import { shareBookInfo } from '../ui/book/info/BookInfoShare';
import { DetailMenuKeys, detailMenuIntentOf } from '../ui/book/info/detail/DetailOverlays';
import { SearchBook } from '../service/source/schedule/SourceScheduler';
import { BookType } from '../constant/BookType';
import { RouteParams } from '../ui/main/routes/RouteParams';
import { Bookmark } from '../data/entities/Bookmark';
import { BookMarking } from '../data/entities/BookMarking';
import { BookMarkingCodec } from '../data/BookMarkingCodec';
import { SaveMarkingUseCase } from '../domain/usecase/SaveMarkingUseCase';
import { util } from '@kit.ArkTS';
import { ReaderPage, ReaderElement, ReaderElementText } from '../feature/reader/core/model/ReaderPage';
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
  ReaderPaginator,
  ReaderTextAlignment,
  ReaderTextAlignmentValue
} from '../feature/reader/core/layout/ReaderPaginator';
import { ParagraphMeasurer } from '../feature/reader/core/layout/ParagraphMeasurer';
import { ReaderParagraphStyle, ReaderParagraphStyleFactory } from '../feature/reader/core/style/ReaderParagraphStyleFactory';
import type { ReaderCompiledStyleRanges } from '../feature/reader/core/style/ReaderCharacterStyle';
import { HighlightRuleRepository } from '../data/repository/HighlightRuleRepository';
import { ReadStyleHighlightProducer } from '../data/repository/ReadStyleHighlightProducer';
import type { HighlightRule } from '../data/entities/HighlightRule';
import { SearchHit } from '../service/BookSearchService';
import { InBookSearchModel } from '../ui/book/search/InBookSearchModel';
import { InBookSearchSheet } from '../ui/book/search/InBookSearchSheet';
import { display } from '@kit.ArkUI';
import { batteryInfo } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { EpubBookParser } from '../service/EpubBookParser';
import { PdfBookParser } from '../service/PdfBookParser';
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
import { TocHierarchy } from '../ui/book/toc/TocHierarchy';
import { ReaderMenuPanel } from '../ui/reader/ReaderMenu';
import {
  ReaderMenuActionId, ReaderActionId, ReaderBottomActionJump,
  MENU_BRIGHTNESS_MIN, MENU_BRIGHTNESS_MAX,
  MENU_AUTO_READ_MIN, MENU_AUTO_READ_MAX, MENU_ALOUD_UNAVAILABLE_PREFIX,
} from '../ui/reader/ReaderMenuDefs';
import { window } from '@kit.ArkUI';
import { KeyCode } from '@kit.InputKit';
import { SettingsGateways } from '../help/config/settings/SettingsGateways';
import { ReadSettings } from '../help/config/settings/ReadSettings';
import { ReadAloud, ReadAloudPlayRequest } from '../model/audio/ReadAloud';
import { ReadAloudDeps } from '../service/audio/ReadAloudDeps';
import { readAloudSessionStore } from '../model/audio/ReadAloudSessionStore';
import { ReadAloudSessionState, ReadAloudSessionStatus } from '../model/audio/ReadAloudTypes';
import {
  ROUTE_REPLACE_RULES,
  ROUTE_BOOK_SOURCE_EDIT,
  ROUTE_BOOK_INFO,
  ROUTE_READ_BOOK,
  ROUTE_BOOK_INFO_EDIT,
  ROUTE_SOURCE_LOGIN,
  ROUTE_BOOK_KNOWLEDGE,
  ROUTE_SEARCH,
  ROUTE_EXPLORE_SHOW,
  BookSourceEditParam,
  ReadBookParam,
  BookInfoEditParam,
  SourceLoginParam,
  SearchParam,
  BookKnowledgeParam,
  BookInfoParam,
  ExploreShowParam
} from '../ui/main/MainNavKey';
import { MainNavigator } from '../ui/main/MainNavigator';
import { ROUTE_TXT_TOC_RULE, TxtTocRuleParam } from '../ui/main/MainNavKey';
import { CacheBook } from '../model/CacheBook';

/** sheetType 分支键；SHEET_TOC 分支现挂统一书籍底栏 BookSheet（issue #284 四标签：目录/书籍信息/书签/笔记） */
const SHEET_TOC: number = 1;
const SHEET_SETTINGS: number = 2;
const SHEET_SEARCH: number = 4;

// 颜色换算（'#RRGGBB' + alpha -> '#AARRGGBB'）已下沉 ui/common/theme/ColorUtils（B1b 删除本地副本）。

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

/** 页内渲染单元的类别：分页器 ReaderElementKind 的每个取值都有显式消费分支（issue #362 ②）。 */
type ReaderPageRenderItemKind =
  | 'Text'
  | 'Image'
  | 'Rule'
  | 'Spacer'
  | 'ParagraphMarker'
  | 'RoleCast'
  | 'BgmScene'
  | 'Review';

/** ReaderPageRenderItem 的构造参数。 */
interface ReaderPageRenderItemOptions {
  kind: ReaderPageRenderItemKind;
  /** ForEach key：页 + 序号 + 类别 + 内容；换页 / 换样式会换键，旧节点不被复用 */
  key: string;
  text?: string;
  /** Text 单元的同源 StyledString（ReaderParagraphStyleFactory 唯一产地，与 W1 测量同一份产出） */
  styled?: StyledString | null;
  /** Text 单元的 TextController（setStyledString 的唯一落点） */
  controller?: TextController | null;
  imagePath?: string;
  pixelMap?: image.PixelMap | null;
  widthVp?: number;
  heightVp?: number;
  /** 与上一单元之间的空隙（px）：取自分页元素的 bounds，渲染侧不再另猜段距 */
  gapTopPx?: number;
  /** 单元自身高（px）；Text 为 -1（高度由排版引擎决定） */
  heightPx?: number;
  /** 单元自身宽（px）；Rule / ParagraphMarker 用 */
  widthPx?: number;
  colorArgb?: number;
  thicknessPx?: number;
  dashed?: boolean;
  label?: string;
  circular?: boolean;
  /** 设备对拍读数：该段在分页行盒里的行数（distinct bounds.top）与上下沿（px） */
  rowCount?: number;
  rowTopPx?: number;
  rowBottomPx?: number;
  paragraphIndex?: number;
}

/**
 * 页内一个渲染单元：文本段 / 图片 / 分隔线 / 空行 / 段首装饰 / 角色胶囊 / 配乐 / 想法。
 *
 * 与旧类的区别（issue #362 ②③⑦）：不再只认 Text + Image —— 分页器产出的每种 element kind
 * 都有对应单元；单元的垂直位置来自分页行盒几何（gapTopPx），不再由渲染侧另行猜段距。
 */
class ReaderPageRenderItem {
  readonly kind: ReaderPageRenderItemKind;
  readonly key: string;
  readonly text: string;
  readonly styled: StyledString | null;
  readonly controller: TextController | null;
  readonly imagePath: string;
  /** kind === 'Image' 时保证非 null（加载失败的图片在构造前已降级成「[图片]」文本项）。 */
  readonly pixelMap: image.PixelMap | null;
  readonly widthVp: number;
  readonly heightVp: number;
  readonly gapTopPx: number;
  readonly heightPx: number;
  readonly widthPx: number;
  readonly colorArgb: number;
  readonly thicknessPx: number;
  readonly dashed: boolean;
  readonly label: string;
  readonly circular: boolean;
  readonly rowCount: number;
  readonly rowTopPx: number;
  readonly rowBottomPx: number;
  readonly paragraphIndex: number;

  constructor(options: ReaderPageRenderItemOptions) {
    this.kind = options.kind;
    this.key = options.key;
    this.text = options.text !== undefined ? options.text : '';
    this.styled = options.styled !== undefined ? options.styled : null;
    this.controller = options.controller !== undefined ? options.controller : null;
    this.imagePath = options.imagePath !== undefined ? options.imagePath : '';
    this.pixelMap = options.pixelMap !== undefined ? options.pixelMap : null;
    this.widthVp = options.widthVp !== undefined ? options.widthVp : 0;
    this.heightVp = options.heightVp !== undefined ? options.heightVp : 0;
    this.gapTopPx = options.gapTopPx !== undefined ? options.gapTopPx : 0;
    this.heightPx = options.heightPx !== undefined ? options.heightPx : -1;
    this.widthPx = options.widthPx !== undefined ? options.widthPx : 0;
    this.colorArgb = options.colorArgb !== undefined ? options.colorArgb : 0;
    this.thicknessPx = options.thicknessPx !== undefined ? options.thicknessPx : 0;
    this.dashed = options.dashed !== undefined ? options.dashed : false;
    this.label = options.label !== undefined ? options.label : '';
    this.circular = options.circular !== undefined ? options.circular : false;
    this.rowCount = options.rowCount !== undefined ? options.rowCount : 0;
    this.rowTopPx = options.rowTopPx !== undefined ? options.rowTopPx : 0;
    this.rowBottomPx = options.rowBottomPx !== undefined ? options.rowBottomPx : 0;
    this.paragraphIndex = options.paragraphIndex !== undefined ? options.paragraphIndex : -1;
  }

  /** Text 单元绑定的控制器（非 Text 单元没有；调用点必须已按 kind 分支）。 */
  textController(): TextController {
    return this.controller as TextController;
  }

  /** Text 单元的同源 StyledString（非 Text 单元没有）。 */
  styledValue(): StyledString {
    return this.styled as StyledString;
  }
}

/**
 * 阅读页：正文 + 菜单。章节切换时写回阅读进度。
 * 目录弹层 = ui/common/BookSheet 统一书籍底栏（2026-12-13 目录入口统一令 + issue #284 四标签扩展）。
 * #432 C4：自绘上下栏（#430 顶栏 / #431 底栏）已删除，上下栏常驻于壳 ReaderChrome 并浮于主体之前；
 * 主体中央点按上行 ReaderShell.toggleChrome()；页眉/页脚提示行只在上下栏隐藏时占位（#261/#277 机制的判据由菜单开合改为 chrome 显隐）。
 */
@Component
export struct ReaderView {
  @Prop book: Book;
  @Prop config: ReadBookConfig;
  /** #430：上栏尾入口（书籍信息底栏）的壳→芯信号——tick 自增即走既有 openToc() 打开统一底栏（默认标签=目录） */
  @Prop @Watch('onTailEntryTickChange') tailEntryTick: number = 0;
  /** #431 C3：下栏命令的壳→芯信号（seq 自增触发；载荷从 ReaderBottomActionJump 单槽取，只消费一次） */
  @Prop @Watch('onBottomActionSeqChange') bottomActionSeq: number = 0;
  /** #432 C4：上下栏显隐镜像（壳 chromeVisible 下行）——页眉/页脚提示行让位判据（原 menuVisible 互斥判据） */
  @Prop chromeVisible: boolean = true;
  /** #432 C4：主体点按上行 → 壳 ReaderShell.toggleChrome()（唯一入口；单向定式同 onBottomStateChange） */
  onChromeToggle: () => void = () => {};
  /** #431 C3：下栏数据上行（进度读数 / 自动翻页状态位 / 阅读主题）——notifyBottomState 为唯一出口 */
  onBottomStateChange: (progressText: string, autoReadActive: boolean, theme: number) => void =
    (_progressText: string, _autoReadActive: boolean, _theme: number) => {};
  /** #430：换章后章名上行（壳标题栏 subTitle 数据源），notifyChapterContext 为唯一出口 */
  onChapterChange: (chapterTitle: string) => void = (_chapterTitle: string) => {};

  @State chapters: BookChapter[] = [];
  @State chapterIndex: number = 0;
  @State content: string = '';
  @State loading: boolean = false;
  /** 半模态内容类型；关闭时不变，避免收起动画期间切换内容 */
  @State sheetType: number = SHEET_SETTINGS;

  @Builder
  menuCover() {
    Column() {
      // #430：菜单层自绘顶栏已删除——书名/章节名/返回由 HdsNavDestination 标题栏承载，
      // 书签/划线/目录/设置仍经 ReaderMenuPanel（openMenuPanel 同链路）可达，
      // 书籍信息底栏入口上收至标题栏尾菜单（tailEntryTick 信号）；#432 C4：本覆盖层只承载 ReaderMenuPanel（功能面板），显隐不再与上下栏互斥。
      Blank()
      ReaderMenuPanel({
        bookName: this.book.name,
        chapterTitle: this.menuChapterTitle,
        progressText: this.menuProgressText,
        nightMode: this.config.theme === ReadTheme.DARK,
        brightnessValue: Math.max(MENU_BRIGHTNESS_MIN, Math.min(MENU_BRIGHTNESS_MAX, this.brightnessValue)),
        brightnessAuto: this.brightnessAuto,
        autoReadSpeed: Math.max(MENU_AUTO_READ_MIN, Math.min(MENU_AUTO_READ_MAX, this.readingSettings.autoReadSpeed)),
        autoReadActive: this.autoReadActive,
        aloudRunning: this.aloudRunning,
        aloudPaused: this.aloudPaused,
        aloudAvailable: this.aloudAvailable,
        aloudUnavailableReason: this.aloudAvailable ? '' : MENU_ALOUD_UNAVAILABLE_PREFIX + this.aloudUnavailableReason,
        refreshTocRunning: this.refreshTocRunning,
        onAction: (actionId: string): void => {
          this.onMenuAction(actionId);
        },
        onClose: (): void => {
          this.menuVisible = false;
        },
        onBrightnessChange: (value: number): void => {
          this.brightnessValue = value;
          this.brightnessAuto = false;
          this.windowOf().then((win: window.Window | null) => {
            if (win !== null) {
              this.syncBrightness(win);
            }
          });
          this.persistReadingSettings((next: ReadSettings): void => {
            next.readBrightness = value;
            next.brightnessAuto = false;
          });
        },
        onBrightnessAutoToggle: (auto: boolean): void => {
          this.brightnessAuto = auto;
          this.windowOf().then((win: window.Window | null) => {
            if (win !== null) {
              this.syncBrightness(win);
            }
          });
          this.persistReadingSettings((next: ReadSettings): void => {
            next.brightnessAuto = auto;
          });
        },
        onAutoReadSpeedChange: (speed: number): void => {
          this.persistReadingSettings((next: ReadSettings): void => {
            next.autoReadSpeed = Math.max(MENU_AUTO_READ_MIN, Math.min(MENU_AUTO_READ_MAX, speed));
          });
          if (this.autoReadActive) {
            this.startAutoReadTimer();
          }
        },
        onAutoReadToggle: (active: boolean): void => {
          if (active !== this.autoReadActive) {
            this.onMenuAction(ReaderMenuActionId.AUTO_READ);
          }
        }
      })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.End)
  }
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
  /** 分页那一次的正文样式（渲染与测量同源：paginateChapter 写、renderStyle() 读，issue #362 ①） */
  private paragraphStyle: ReaderParagraphStyle | null = null;
  /** #792：当前章启用高亮规则（loadEnabled 缓存）、章节语义文本与编译后的逐字样式区间 */
  private chapterHighlightRules: HighlightRule[] = [];
  private chapterSemanticTitle: string = '';
  private chapterSemanticBody: string = '';
  private highlightStyleRanges: ReaderCompiledStyleRanges | null = null;
  /** 进入阅读页的时间，退出时结算阅读时长 */
  private enterTimeMs: number = 0;
  private areaHeightPx: number = 0;
  @State toast: string = '';
  /** 本地书源文件读不到（备份恢复只带回书籍行）：决定空目录提示说的是「没解析到」还是「文件缺失」 */
  @State localFileMissing: boolean = false;
  /** 在线书拉目录失败的原因（已翻成用户能看懂的一句话）；空串表示没有失败 */
  @State tocError: string = '';
  /** #432 C4：阅读菜单面板可见（bindContentCover 全屏覆盖层）；入口改为显式动作——下栏「朗读界面」开面板，面板内同 ID 走播放控制（见 onMenuAction） */
  @State menuVisible: boolean = false;
  /** 阅读设置快照（音量键翻页/亮度/自动翻页速度；写库经 SettingsGateways.read） */
  @State readingSettings: ReadSettings = new ReadSettings();
  @State brightnessValue: number = 100;
  @State brightnessAuto: boolean = true;
  @State autoReadActive: boolean = false;
  /** 朗读会话镜像（readAloudSessionStore 订阅） */
  @State aloudRunning: boolean = false;
  @State aloudPaused: boolean = false;
  @State aloudAvailable: boolean = false;
  @State aloudUnavailableReason: string = '';
  @State refreshTocRunning: boolean = false;
  @State menuChapterTitle: string = '';
  @State menuProgressText: string = '';
  @State menuChapterIndex: number = 0;
  private aloudUnsubscribe: (() => void) | null = null;
  private autoReadTimerId: number = -1;
  private brightnessAdjusted: boolean = false;

  private scroller: Scroller = new Scroller();
  /** 书籍底栏目录标签正/倒序镜像（传给 TocSheet 的 chapters 已按该序排好） */
  @State tocReversed: boolean = false;
  /** 位置 → 可读序号（0 起；卷为 -1）。目录行号与底部进度共用，避免每次渲染扫整本目录 */
  private readableOrdinals: number[] = [];
  /** 书籍底栏（目录标签）展示用章节序列：正/倒序与刷新后由 refreshToc 重建 */
  @State tocSheetChapters: BookChapter[] = [];
  /** 书籍底栏（issue #284）当前标签；打开时按入口语义落位并记忆上次选中 */
  @State bookSheetTab: number = BookSheetTab.TOC;
  /** 书籍底栏书目投影（BookInfoBookUi 契约模型面，与详情整页同模型；组件不感知宿主实体） */
  @State bookSheetInfo: BookInfoBookUi = new BookInfoBookUi();
  /** 详情动作宿主（issue #337）：面板内换源/分组/编辑信息/分享/更多真接线；实现单源见 ui/book/info */
  private infoHost: BookInfoActionHost = new BookInfoActionHost();
  @State infoVersion: number = 0;
  /** 可读章节数（不含卷）：「共 N 章」与进度条的分母 */
  private readableCount: number = 0;
  /** 正文图片解码缓存（换章清空，见 ReaderImageLoader） */
  private imageLoader: ReaderImageLoader = new ReaderImageLoader();
  /** 图片包内路径 → 原始像素尺寸；分页按它算图片块占位高度 */
  private imageSizes: Map<string, ReaderImageSize> = new Map<string, ReaderImageSize>();
  /** 图片字节读取器：只有本地 EPUB 有；TXT 书为 null（正文里不会有图片块） */
  /** 正文图片字节源：EPUB = 包内路径取字节；PDF（issue #270）= pdfService 页渲染。两者同 readImageBytes 契约 */
  private imageParser: EpubBookParser | PdfBookParser | null = null;

  aboutToAppear(): void {
    this.enterTimeMs = Date.now();
    this.initReader();
    this.wireReadingMenu();
  }

  aboutToDisappear(): void {
    if (this.aloudUnsubscribe !== null) {
      this.aloudUnsubscribe();
      this.aloudUnsubscribe = null;
    }
    this.stopAutoReadTimer();
    ReadAloud.shared().stop();
    this.restoreWindowBrightness();
    // #430：退出持久化唯一出口（进度 + 阅读时长），随组件卸载触发
    this.persistOnExit();
  }

  // ------------------------------------------------------------ 阅读菜单（上游 menuBar / 亮度 / 朗读 / 自动翻页 / 音量键 / 常亮）

  private async windowOf(): Promise<window.Window | null> {
    try {
      return await window.getLastWindow(AppModule.context);
    } catch (err) {
      Logger.error('getLastWindow failed: ' + (err as Error).message);
      return null;
    }
  }

  /** 进阅读页：读设置快照 + 亮度接管 + 常亮（上游 keepScreenOn 开关粒度）+ 朗读能力与订阅。 */
  private async wireReadingMenu(): Promise<void> {
    try {
      this.readingSettings = SettingsGateways.read.currentSettings;
      this.brightnessValue = Math.max(MENU_BRIGHTNESS_MIN,
        Math.min(MENU_BRIGHTNESS_MAX, this.readingSettings.readBrightness));
      this.brightnessAuto = this.readingSettings.brightnessAuto;
    } catch (err) {
      Logger.error('load ReadSettings failed: ' + (err as Error).message);
    }
    const win: window.Window | null = await this.windowOf();
    if (win !== null) {
      await this.syncBrightness(win);
      try {
        await win.setWindowKeepScreenOn(this.readingSettings.keepLight !== '0');
      } catch (err) {
        Logger.error('setWindowKeepScreenOn failed: ' + (err as Error).message);
      }
    }
    const capability = ReadAloud.shared().capability();
    this.aloudAvailable = capability.available;
    this.aloudUnavailableReason = capability.reason;
    this.aloudUnsubscribe = readAloudSessionStore.subscribe((state: ReadAloudSessionState) => {
      this.aloudRunning = state.status === ReadAloudSessionStatus.Playing
        || state.status === ReadAloudSessionStatus.Paused;
      this.aloudPaused = state.status === ReadAloudSessionStatus.Paused;
    });
  }

  /** 上游 SetBrightness effect：screenBrightness = value/100；auto = 还给系统亮度（-1）。 */
  private async syncBrightness(win: window.Window): Promise<void> {
    try {
      if (this.brightnessAuto) {
        await win.setWindowBrightness(-1);
        this.brightnessAdjusted = false;
      } else {
        const clamped: number = Math.max(MENU_BRIGHTNESS_MIN, Math.min(MENU_BRIGHTNESS_MAX, this.brightnessValue));
        await win.setWindowBrightness(clamped / MENU_BRIGHTNESS_MAX);
        this.brightnessAdjusted = true;
      }
    } catch (err) {
      Logger.error('setWindowBrightness failed: ' + (err as Error).message);
    }
  }

  private async restoreWindowBrightness(): Promise<void> {
    if (!this.brightnessAdjusted) {
      return;
    }
    const win: window.Window | null = await this.windowOf();
    if (win === null) {
      return;
    }
    try {
      await win.setWindowBrightness(-1);
    } catch (err) {
      Logger.error('restore brightness failed: ' + (err as Error).message);
    }
  }

  private startAutoReadTimer(): void {
    this.stopAutoReadTimer();
    const speed: number = Math.max(MENU_AUTO_READ_MIN,
      Math.min(MENU_AUTO_READ_MAX, this.readingSettings.autoReadSpeed));
    // 档位 1..10 → 周期 (11-档位)×3s：10 档 3s 一翻，1 档 30s 一翻
    const periodMs: number = (11 - speed) * 3000;
    this.autoReadTimerId = setInterval(() => {
      this.nextPage();
    }, periodMs);
  }

  private stopAutoReadTimer(): void {
    if (this.autoReadTimerId >= 0) {
      clearInterval(this.autoReadTimerId);
      this.autoReadTimerId = -1;
    }
  }

  private persistReadingSettings(transform: (current: ReadSettings) => void): void {
    SettingsGateways.read.update((current: ReadSettings): ReadSettings => {
      const next: ReadSettings = current.clone();
      transform(next);
      return next;
    });
    this.readingSettings = SettingsGateways.read.currentSettings;
  }

  private async startAloud(): Promise<void> {
    // 阅读器起播注入点：把组合根已装配的朗读依赖（正文来源 + HTTP 源 + 后台 context）注给朗读单例。
    // 幂等（缺项不覆盖已有值）；上游同一注入面见 ReadAloudPlayerCoordinator.kt:55-63（Koin 侧构造注入，
    // 起播前必已就绪）。未接线时 play() 会以「未注入章节正文来源」显式报错返回，不静默空播。
    ReadAloudDeps.shared().applyTo(ReadAloud.shared());
    const request: ReadAloudPlayRequest = new ReadAloudPlayRequest();
    request.bookUrl = this.book.bookUrl;
    request.chapterIndex = Math.max(this.menuChapterIndex, 0);
    await ReadAloud.shared().play(request);
  }

  /** 菜单动作分派（上游 ReadBookIntent 的菜单子集；语义逐条对齐）。 */
  private async onMenuAction(actionId: string): Promise<void> {
    if (actionId === ReaderMenuActionId.BOOK_SHEET) {
      // #431 C3：下栏「书籍信息」入口 → 既有统一底栏 openToc()（默认标签=上次选中），
      // 与 C2 上栏尾入口同一条链路（issue #420 §六：两条入口行为一致、同一条底栏）
      this.openToc();
      return;
    }
    if (actionId === ReaderMenuActionId.TOC || actionId === ReaderMenuActionId.SEARCH
      || actionId === ReaderMenuActionId.BOOKMARK || actionId === ReaderMenuActionId.MARKING
      || actionId === ReaderMenuActionId.INTERFACE || actionId === ReaderMenuActionId.SETTINGS) {
      this.menuVisible = false;
      this.openMenuPanel(actionId);
      return;
    }
    if (actionId === ReaderMenuActionId.READ_ALOUD) {
      // #432 C4：下栏「朗读界面」= 阅读菜单面板的显式动作入口——面板未开时先开面板；
      // 面板已开时同一动作 ID 落既有播放/暂停/继续分支（一次动作两态，不新增 ID、不造第二套面板）。
      if (!this.menuVisible) {
        this.menuVisible = true;
        return;
      }
      if (!this.aloudAvailable) {
        return;
      }
      if (this.aloudRunning && !this.aloudPaused) {
        ReadAloud.shared().pause();
        return;
      }
      if (this.aloudRunning && this.aloudPaused) {
        ReadAloud.shared().resume();
        return;
      }
      await this.startAloud();
      return;
    }
    if (actionId === ReaderMenuActionId.AUTO_READ) {
      this.autoReadActive = !this.autoReadActive;
      if (this.autoReadActive) {
        this.startAutoReadTimer();
      } else {
        this.stopAutoReadTimer();
      }
      // #431 C3：状态位上行给壳下栏（面板开关与下栏入口共用本分支，两处都要刷新）
      this.notifyBottomState();
      return;
    }
    if (actionId === ReaderMenuActionId.REFRESH_TOC) {
      await this.refreshTocAction();
      return;
    }
    if (actionId === ReaderMenuActionId.REPLACE) {
      this.menuVisible = false;
      MainNavigator.navigateToRoute(ROUTE_REPLACE_RULES, new Object());
      return;
    }
    if (actionId === ReaderMenuActionId.SOURCE_EDIT) {
      this.menuVisible = false;
      const editParam: BookSourceEditParam = new BookSourceEditParam();
      editParam.sourceUrl = this.book.origin;
      MainNavigator.navigateToRoute(ROUTE_BOOK_SOURCE_EDIT, editParam);
      return;
    }
    if (actionId === ReaderMenuActionId.NIGHT) {
      const next: ReadBookConfig = ReadBookConfig.copyOf(this.config);
      next.theme = next.theme === ReadTheme.DARK ? ReadTheme.LIGHT : ReadTheme.DARK;
      this.config = next;
      try {
        await AppModule.settings.saveReadConfig(next);
      } catch (err) {
        Logger.error('saveReadConfig(night) failed: ' + JSON.stringify(err));
      }
      return;
    }
    Logger.warn('reader menu: unhandled action ' + actionId);
  }

  /**
   * 上游 BookController.refreshToc（api/controller/BookController.kt:137）：本地书解源文件、
   * 在线书走书源，都是「重解析 → delByBook → insert → update(book)」同序、无条件删插。
   * 本端差异：在线解析器 parseChapters 已在事务里覆盖写（OnlineBookParser.parseChapters 尾部），
   * 本地解析器不落库（repairToc 显式 insert）——这里统一按上游口径无条件 del+insert，
   * 在线书多一次覆盖写无害；完成后重开当前章。判据：TXT 改规则后章节列表条数变化可断言。
   */
  private async refreshTocAction(): Promise<void> {
    this.refreshTocRunning = true;
    try {
      const chapters: BookChapter[] = await AppModule.parserOf(this.book).parseChapters(this.book);
      if (chapters.length > 0) {
        await AppModule.chapters.delByBook(this.book.bookUrl);
        await AppModule.chapters.insert(this.book.bookUrl, chapters);
      }
      this.refreshTocRunning = false;
      this.menuVisible = false;
      await this.reloadAfterTocRefresh();
    } catch (err) {
      this.refreshTocRunning = false;
      const reason: string = err instanceof Error ? (err as Error).message : String(err);
      AppToast.show('目录刷新失败：' + reason);
      Logger.error('refreshTocAction failed: ' + reason);
    }
  }

  private colors(): ThemeColors {
    return AppTheme.colorsOf(this.config.theme);
  }

  // ------------------------------------------------------------ 排版取值
  // @Prop 深拷贝会丢类原型，ReadBookConfig 的访问器别名（fontSize / lineHeight /
  // pagePadding / showChapterTitle）与实例方法在这里一律不可用，所有派生值都按
  // 真实字段就地重算；单位口径与上游 LegacyReaderPaginationStyleFactory 逐项对应。

  // #362 W2：正文行高 / 段距的 vp 旧式换算（lineHeightVp / paragraphSpacingVp）随渲染同源一并删除 ——
  // 行高与段距现在只由 ReaderParagraphStyleFactory 出（ReaderParagraphStyle.lineHeightPx / paragraphSpacingPx），
  // 渲染侧不再保留第二套 vp 公式。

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

  /** #277 章节标题字重：titleBold 同一 resolveWeight 口径（上游 titlePaint 同源） */
  private titleWeight(): number {
    const weight: number = this.config.titleBold;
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

  /** #277 正文对齐：textFullJustify（默认 true）→ 两端对齐（上游 bodyAlignment 同式） */
  private bodyTextAlign(): TextAlign {
    return this.readingSettings.textFullJustify ? TextAlign.JUSTIFY : TextAlign.Start;
  }

  /** #277 标题对齐：titleMode 1 = 居中（上游 titleAlignment，LegacyReaderChapterPaginator.kt:319） */
  private titleTextAlign(): TextAlign {
    return this.config.titleMode === 1 ? TextAlign.Center : TextAlign.Start;
  }

  /** #277 标题颜色：白天/夜间各一档；0 = 跟随正文色（上游 resolvedTitleColor 同语义） */
  private titleColorHex(): string {
    const configured: number = this.isNightTheme() ? this.config.titleColorNight : this.config.titleColor;
    return configured !== 0 ? this.argbToHex(configured) : this.textColor();
  }

  /**
   * 正文区域背景：白天 / 护眼读 bgStr，夜间读 bgStrNight（与 SettingsSheet 同口径）。
   * 上游 ReadBookConfig.bgAlpha（0..100 百分比）经 readerBackgroundAlpha 折算成 0..1 后写进颜色的
   * alpha 通道：bgAlpha=100 时结果与原来那个不透明色等价（'#FF' + 原 RGB），改动前行为不变。
   */
  private pageBackground(): string {
    const base: string = this.config.theme === ReadTheme.DARK ? this.config.bgStrNight : this.config.bgStr;
    return ColorUtils.applyAlphaHex(base, readerBackgroundAlpha(this.config.bgAlpha));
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
  /** ResourceColor：-1 未设置时回退 HosColors 资源令牌；显式值走 argbToHex 字符串（同为 ResourceColor 形态）。 */
  private tipDividerHex(): ResourceColor {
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
    // 提示行渲染在正文区外（不占分页视口），字号超过视口高时钳到视口 1/4，防异常数据把行撑出屏幕
    const size: number = isHeader ? this.config.headerFontSize : this.config.footerFontSize;
    const viewportVp: number = this.viewportHeightPx() / ReaderParagraphStyleFactory.densityPx();
    return Math.min(size, Math.max(viewportVp / 4, 1));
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

  // ------------------------------------------------------------ 正文渲染单元（issue #362 ①②③⑦）
  // 一条路径：分页元素 → 渲染单元 → Text / Image / 分隔线 / 空行 / 段首装饰。
  // 与 W1 测量同源：文本单元的样式一律出自 ReaderParagraphStyleFactory（测量与渲染同一份产出）；
  // 垂直几何取自元素 bounds（gapTopPx = 本项上沿 − 上一项下沿），渲染侧不再另猜段距。

  /** 正文样式（渲染与测量同源）：优先用分页那一次算出的 ReaderParagraphStyle，拿不到时按同一工厂现算。 */
  private renderStyle(): ReaderParagraphStyle {
    if (this.paragraphStyle !== null) {
      return this.paragraphStyle;
    }
    return ReaderParagraphStyleFactory.fromConfig(
      this.getUIContext(), this.config, this.textColorArgb(), this.textWeight(), this.bodyTextAlign());
  }

  /** px → vp：渲染侧的几何换算只走这里（density 的唯一来源是样式工厂）。 */
  private pxToVp(px: number): number {
    return px / ReaderParagraphStyleFactory.densityPx();
  }

  /**
   * 分页器在段末往页文本里写 '\n'（段间不加分隔符的续行不写），所以按 '\n' 切出的非空项就是段落。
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

  /** 整章段落（分页失败回退到滚动模式时用）；一次切分，不再每段重算（⑦）。 */
  private contentParagraphs(): string[] {
    return this.splitParagraphs(this.content);
  }

  /** Text 单元的构造：TextController 与同源 StyledString 一次定死。 */
  private newTextItem(key: string, text: string, style: ReaderParagraphStyle, paragraphIndex: number,
                      gapTopPx: number, rowTopPx: number, rowBottomPx: number, rowCount: number): ReaderPageRenderItem {
    return new ReaderPageRenderItem({
      kind: 'Text',
      key: key,
      text: text,
      styled: ReaderParagraphStyleFactory.styledString(text, style),
      controller: new TextController(),
      paragraphIndex: paragraphIndex,
      gapTopPx: gapTopPx,
      rowTopPx: rowTopPx,
      rowBottomPx: rowBottomPx,
      rowCount: rowCount
    });
  }

  /**
   * 当前页的渲染单元：按分页元素顺序展开，ReaderElementKind 的每个取值都有消费分支（②）。
   *
   * - 连续 Text 元素按 paragraphIndex 并回一段（与 W1 测量的段落边界同一来源）；
   *   emphasized 段（章首标题块）走标题样式，与 buildTitleBlock 的测量同源；
   * - Image / Spacer（③ 空行）/ Rule（分隔线 · 页下划线）/ ParagraphMarker（段首装饰）各自成项；
   * - RoleCast / BgmScene / Review 当前产品链路没有生产者（ParagraphMeasurer 不产这三种 inline item），
   *   先按文本标签占位；Action 是纯命中区（上游不绘制，命中消费在 ReaderPage.elementAt）。
   * - ⑦：整页只切一次、只打一行 [ReaderPerf]（不再每段重算 pageParagraphs）。
   */
  private pageRenderItems(): ReaderPageRenderItem[] {
    const items: ReaderPageRenderItem[] = [];
    if (this.pages.length === 0 || this.pageIndex < 0 || this.pageIndex >= this.pages.length) {
      return items;
    }
    const page: ReaderPage = this.pages[this.pageIndex];
    const style: ReaderParagraphStyle = this.renderStyle();
    const titleStyle: ReaderParagraphStyle | null = this.showChapterTitle()
      ? ReaderParagraphStyleFactory.forTitle(this.getUIContext(), this.config, this.titleSizeVp(),
        style.colorArgb, this.titleWeight(), this.titleTextAlign())
      : null;
    const density: number = ReaderParagraphStyleFactory.densityPx();
    const pageKey: string = this.pageIndex.toString() + '|' + page.layoutRevision.toString() + '|';
    let itemIndex: number = 0;
    let text: string = '';
    let paragraphIndex: number = -1;
    let emphasized: boolean = false;
    let rowTopPx: number = -1;
    let rowBottomPx: number = -1;
    let rowTops: number[] = [];
    let previousBottomPx: number = page.contentTopPx;
    const pageRowTops: number[] = [];
    let undrawn: string = '';

    const flush = (): void => {
      if (text.length > 0) {
        const itemStyle: ReaderParagraphStyle = (emphasized && titleStyle !== null) ? titleStyle : style;
        items.push(this.newTextItem(
          pageKey + itemIndex.toString() + '|T|' + text, text, itemStyle, paragraphIndex,
          Math.max(rowTopPx - previousBottomPx, 0), rowTopPx, rowBottomPx, rowTops.length));
        itemIndex += 1;
        if (rowBottomPx > previousBottomPx) {
          previousBottomPx = rowBottomPx;
        }
      }
      text = '';
      paragraphIndex = -1;
      emphasized = false;
      rowTopPx = -1;
      rowBottomPx = -1;
      rowTops = [];
    };

    for (const element of page.elements) {
      if (element.kind === 'Text') {
        if (text.length > 0 && element.paragraphIndex !== paragraphIndex) {
          flush();
        }
        if (text.length === 0) {
          paragraphIndex = element.paragraphIndex;
          emphasized = element.emphasized;
          rowTopPx = element.bounds.top;
          rowBottomPx = element.bounds.bottom;
        }
        if (element.bounds.bottom > rowBottomPx) {
          rowBottomPx = element.bounds.bottom;
        }
        const top: number = Math.round(element.bounds.top);
        if (rowTops.indexOf(top) < 0) {
          rowTops.push(top);
        }
        if (pageRowTops.indexOf(top) < 0) {
          pageRowTops.push(top);
        }
        text += element.value;
        continue;
      }
      flush();
      const top: number = element.bounds.top;
      const bottom: number = element.bounds.bottom;
      const gap: number = Math.max(top - previousBottomPx, 0);
      if (element.kind === 'Image') {
        const loaded: ReaderLoadedImage | null = this.imageLoader.get(element.source);
        if (loaded === null) {
          // 解码缓存里没有（超限淘汰 / 换章后未重新解码）：占位一行，绝不空着
          items.push(this.newTextItem(
            pageKey + itemIndex.toString() + '|I|ph', IMAGE_PLACEHOLDER, style, -1,
            gap, top, bottom, 1));
          itemIndex += 1;
        } else {
          items.push(new ReaderPageRenderItem({
            kind: 'Image',
            key: pageKey + itemIndex.toString() + '|I|' + element.source,
            imagePath: element.source,
            pixelMap: loaded.pixelMap,
            widthVp: element.bounds.width / density,
            heightVp: element.bounds.height / density,
            gapTopPx: gap
          }));
          itemIndex += 1;
        }
        if (bottom > previousBottomPx) {
          previousBottomPx = bottom;
        }
        continue;
      }
      if (element.kind === 'Spacer') {
        // ③ 空行 / 分页留白：分页给 BlankLine 留了高，这里把同一段高还给渲染
        items.push(new ReaderPageRenderItem({
          kind: 'Spacer',
          key: pageKey + itemIndex.toString() + '|S',
          gapTopPx: gap,
          heightPx: Math.max(bottom - top, 0)
        }));
        itemIndex += 1;
        if (bottom > previousBottomPx) {
          previousBottomPx = bottom;
        }
        continue;
      }
      if (element.kind === 'Rule') {
        // ② 分隔线 / 页下划线：overlayStyledUnderline 的页下划线上下沿同点，厚度取 widthPx；
        // 它是叠在行上的装饰，渲染成 0 高叠加物，不让厚度累积到后续行
        items.push(new ReaderPageRenderItem({
          kind: 'Rule',
          key: pageKey + itemIndex.toString() + '|R',
          gapTopPx: gap,
          widthPx: element.bounds.width,
          colorArgb: element.colorArgb,
          thicknessPx: element.widthPx,
          dashed: element.dashed
        }));
        itemIndex += 1;
        if (bottom > previousBottomPx) {
          previousBottomPx = bottom;
        }
        continue;
      }
      if (element.kind === 'ParagraphMarker') {
        // ② 段首装饰（QUOTE 竖条 / BULLET 圆点或序号）
        items.push(new ReaderPageRenderItem({
          kind: 'ParagraphMarker',
          key: pageKey + itemIndex.toString() + '|M',
          gapTopPx: gap,
          widthPx: element.bounds.width,
          heightPx: element.bounds.height,
          colorArgb: element.colorArgb,
          thicknessPx: element.strokeWidthPx,
          circular: element.circular,
          label: element.label !== null ? element.label : ''
        }));
        itemIndex += 1;
        if (bottom > previousBottomPx) {
          previousBottomPx = bottom;
        }
        continue;
      }
      if (element.kind === 'RoleCast') {
        // 朗读 / 演播车道的视觉规格（角色胶囊）另立卡；先按文本标签占位，不走静默丢弃路径
        items.push(this.newTextItem(
          pageKey + itemIndex.toString() + '|C|rc', element.name.length > 0 ? element.name : ' ', style, -1,
          gap, top, bottom, 1));
        itemIndex += 1;
        if (bottom > previousBottomPx) {
          previousBottomPx = bottom;
        }
        continue;
      }
      if (element.kind === 'BgmScene') {
        // 配乐胶囊规格另立卡；先按曲目标签占位
        items.push(this.newTextItem(
          pageKey + itemIndex.toString() + '|C|bgm', element.trackName.length > 0 ? element.trackName : ' ', style, -1,
          gap, top, bottom, 1));
        itemIndex += 1;
        if (bottom > previousBottomPx) {
          previousBottomPx = bottom;
        }
        continue;
      }
      if (element.kind === 'Review') {
        // 想法计数规格另立卡；先按计数值占位
        items.push(this.newTextItem(
          pageKey + itemIndex.toString() + '|C|rv', element.count.toString(), style, -1,
          gap, top, bottom, 1));
        itemIndex += 1;
        if (bottom > previousBottomPx) {
          previousBottomPx = bottom;
        }
        continue;
      }
      // Action：上游语义是纯命中区（不绘制），命中消费在 ReaderPage.elementAt()；这里登记不产能（②）
      undrawn += (undrawn.length > 0 ? ',' : '') + element.kind;
    }
    flush();

    // 设备对拍锚点：page / rows / y（每页只打一行）
    Logger.info('[ReaderPerf] page=' + this.pageIndex.toString() + ' rows=' + pageRowTops.length.toString() +
      ' y=' + previousBottomPx.toFixed(0) + ' contentBottom=' + page.contentBottomPx.toFixed(0) +
      ' items=' + items.length.toString() + ' undrawn=' + (undrawn.length > 0 ? undrawn : '-'));
    return items;
  }

  /** 滚动兜底模式（分页失败）的渲染单元：标题 + 整章段落，同一条 Text 渲染路径。 */
  private contentRenderItems(): ReaderPageRenderItem[] {
    const items: ReaderPageRenderItem[] = [];
    const style: ReaderParagraphStyle = this.renderStyle();
    const baseKey: string = 'scroll|' + this.chapterIndex.toString() + '|' + this.content.length.toString() + '|';
    let itemIndex: number = 0;
    if (this.showChapterTitle() && this.currentTitle().length > 0) {
      const titleStyle: ReaderParagraphStyle = ReaderParagraphStyleFactory.forTitle(
        this.getUIContext(), this.config, this.titleSizeVp(), style.colorArgb, this.titleWeight(), this.titleTextAlign());
      items.push(this.newTextItem(baseKey + itemIndex.toString() + '|title', this.currentTitle(), titleStyle, -1,
        0, 0, 0, 0));
      itemIndex += 1;
    }
    const titleGapPx: number = this.showChapterTitle()
      ? ReaderParagraphStyleFactory.vpToPx(this.config.titleBottomSpacing)
      : 0;
    const paras: string[] = this.contentParagraphs();
    for (let i = 0; i < paras.length; i++) {
      items.push(this.newTextItem(baseKey + itemIndex.toString() + '|p', paras[i], style, i,
        i === 0 ? titleGapPx : style.paragraphSpacingPx, 0, 0, 0));
      itemIndex += 1;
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

  /** 目录标签行序重建（载入目录 / 打开面板 / 倒序切换 / 刷新后）：@State 变化由 TocSheet @Watch 重建行 */
  private refreshToc(): void {
    this.tocSheetChapters = this.tocDisplayChapters();
  }

  /**
   * 目录底栏展示序：正序 = 库序；倒序 = 上游 reverseTocHierarchy（TocHierarchy.reverse：
   * 按 tocLevel 重建树、每层内反转兄弟、父在子前）。共享底栏不承载卷折叠（折叠属全屏目录页职责），
   * 过滤/搜索在 TocSheet 内做本地 title 匹配。
   */
  private tocDisplayChapters(): BookChapter[] {
    if (!this.tocReversed) {
      return this.chapters;
    }
    return TocHierarchy.reverse(this.chapters);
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
      this.notifyChapterContext();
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
    this.chapterHighlightRules = [];
    this.chapterSemanticTitle = '';
    this.chapterSemanticBody = '';
    this.highlightStyleRanges = null;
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
      // 图片通道（issue #270）：EPUB 之外，本地 PDF 的解析器同契约（readImageBytes/resolveImagePath），
      // PDF 章节的页图走 pdfService 页渲染；其余解析器仍无图片字节源，保持 null（占位降级）。
      const imageParser: EpubBookParser | PdfBookParser | null =
        parser instanceof EpubBookParser ? parser : (parser instanceof PdfBookParser ? parser : null);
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
      // #792：高亮数据生产层接线（规则 loadEnabled → compile 逐字样式区间；失败降级为无高亮，不阻塞正文）
      await this.loadHighlightStyleRanges(source);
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
      this.chapterHighlightRules = [];
      this.highlightStyleRanges = null;
      // 在线书的失败原因（无书源 / 规则不支持 / 网络失败）翻成一句话直出；本地书保持原文案
      const reason: string = AppModule.isLocalBook(this.book) ? ''
        : OnlineBookParser.describe(err instanceof Error ? err as Error : new Error(String(err)));
      AppToast.show(reason.length > 0 ? '正文加载失败：' + reason : '正文加载失败');
    } finally {
      this.loading = false;
    }
  }

  /** 图片路径解析闭包：把当前章节的 <img src> 解析成 EPUB 包内路径，取不到返回 null */
  private imageResolverFor(chapter: BookChapter, parser: EpubBookParser | PdfBookParser): ReaderImagePathResolver {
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
            this.pushTextBlocks(current, item.value, item.chapterPosition);
          } else if (item instanceof ReaderChapterInlineSourceImage) {
            if (item.source.length > 0) {
              current.push(ReaderContentBlock.image(item.source, item.source, item.chapterPosition));
            } else {
              current.push(ReaderContentBlock.text(IMAGE_PLACEHOLDER, item.chapterPosition));
            }
          }
        }
        continue;
      }
      if (block instanceof ReaderChapterSourceBlockHtml) {
        this.pushTextBlocks(current, this.htmlSemanticText(block.value), block.chapterPosition);
        continue;
      }
      if (block instanceof ReaderChapterSourceBlockImage) {
        if (block.source.length > 0) {
          current.push(ReaderContentBlock.image(block.source, block.source, block.chapterPosition));
        }
        continue;
      }
      if (block instanceof ReaderChapterSourceBlockText) {
        this.pushTextBlocks(current, block.value, block.chapterPosition);
      }
    }
    if (current.length > 0) {
      segments.push(current);
    }
    return segments;
  }

  /**
   * 一段文本 → 正文块：按换行拆段，段内 <img> 标签切成独立图片块（与旧 fromParagraphs 同一口径）。
   * #792：按章节语义坐标落 chapterPosition（图片标签在 semanticContent 里占 1 个字符，
   * 换行占 1 个语义字符），供 ParagraphMeasurer 逐字 resolve 高亮样式。
   */
  private pushTextBlocks(out: ReaderContentBlock[], text: string, basePosition: number): void {
    const lines: string[] = text.split('\n');
    let lineBase: number = basePosition;
    for (const line of lines) {
      for (const block of ReaderImageTags.parseWithPositions(line, lineBase)) {
        out.push(block);
      }
      const tags = ReaderImageTags.findAll(line);
      let consumed: number = line.length;
      for (const tag of tags) {
        consumed -= (tag.end - tag.start) - 1;
      }
      lineBase += consumed + 1;
    }
  }

  /**
   * #792：读取当前样式绑定的启用高亮规则（HighlightRuleRepository.loadEnabled），
   * 以 source.semanticTitle/semanticContent 为语义坐标编译逐字样式区间；失败只降级不阻塞章节加载。
   */
  private async loadHighlightStyleRanges(source: ReaderChapterSource): Promise<void> {
    this.chapterSemanticTitle = source.semanticTitle;
    this.chapterSemanticBody = source.semanticContent;
    try {
      let configName: string = this.config.name;
      try {
        configName = ReadBookConfig.durConfig().name;
      } catch (err) {
        configName = this.config.name;
      }
      const repository = new HighlightRuleRepository(
        AppModule.highlightRule, AppModule.castCharacters, AppModule.context);
      const producer = new ReadStyleHighlightProducer(repository);
      const metrics = ReadStyleHighlightProducer.metricsFromConfig(
        this.config, ReaderParagraphStyleFactory.densityPx(), this.getUIContext().fp2px(1),
        ReadBookConfig.isEInkMode(), this.isNightTheme());
      const produced = await producer.produce(
        this.chapterSemanticTitle, this.chapterSemanticBody, configName, metrics, null);
      this.chapterHighlightRules = produced.rules;
      this.highlightStyleRanges = produced.compiled;
    } catch (err) {
      this.chapterHighlightRules = [];
      this.highlightStyleRanges = null;
      Logger.warn('highlight style ranges unavailable: ' + (err instanceof Error ? (err as Error).message : String(err)));
    }
  }

  /** 配置（主题/下划线/字色）变更后按已加载规则同步重编译；规则或章节变更走 loadHighlightStyleRanges。 */
  private rebuildHighlightStyleRanges(): void {
    if (this.chapterHighlightRules.length === 0) {
      this.highlightStyleRanges = null;
      return;
    }
    try {
      const metrics = ReadStyleHighlightProducer.metricsFromConfig(
        this.config, ReaderParagraphStyleFactory.densityPx(), this.getUIContext().fp2px(1),
        ReadBookConfig.isEInkMode(), this.isNightTheme());
      this.highlightStyleRanges = ReadStyleHighlightProducer.compile(
        this.chapterHighlightRules, this.chapterSemanticTitle, this.chapterSemanticBody, metrics, null);
    } catch (err) {
      Logger.warn('rebuild highlight style ranges failed: ' + (err as Error).message);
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
    const parser: EpubBookParser | PdfBookParser | null = this.imageParser;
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

  /** 正文内容区宽/高（px）：分页与图片解码上限共用同一口径（density = px/vp，vp 尺寸乘它得 px） */
  private contentWidthPx(): number {
    const width: number = this.viewportWidthPx() -
      ReaderParagraphStyleFactory.vpToPx(this.config.paddingLeft + this.config.paddingRight);
    return width > 0 ? width : this.viewportWidthPx();
  }

  private contentHeightPx(): number {
    const height: number = this.viewportHeightPx() -
      ReaderParagraphStyleFactory.vpToPx(this.config.paddingTop + this.config.paddingBottom);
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
      AppToast.show('该章节没有正文');
      return;
    }
    this.sheetVisible = false;
    this.chapterIndex = target;
    this.loadChapter();
    this.notifyChapterContext();
    this.saveProgress();
  }

  private openBookmarks(): void {
    this.openBookSheet(BookSheetTab.BOOKMARK);
  }

  /**
   * 统一书籍底栏入口（issue #284）：一个 bindSheet 承载 目录/书籍信息/书签/笔记 四标签，
   * 拉起时按目标标签落位 + 预载该标签数据；默认标签=目录，记忆上次选中（AppConfigStore）。
   */
  private openBookSheet(tab: number): void {
    if (tab === BookSheetTab.TOC) {
      this.openToc();
      return;
    }
    this.bookSheetTab = tab;
    saveBookSheetLastTab(tab);
    if (tab === BookSheetTab.BOOKMARK) {
      this.loadBookmarks();
    } else if (tab === BookSheetTab.NOTE) {
      this.loadMarkings();
    } else if (tab === BookSheetTab.INFO) {
      this.bookSheetInfo = this.buildSheetInfo();
      // 信息面板的「更多」菜单条件位与动作需要 VM 快照：进信息标签即装载（幂等）
      this.ensureInfoHostThen((): void => {
      });
    }
    this.sheetType = SHEET_TOC;
    this.sheetVisible = true;
  }

  private async loadBookmarks(): Promise<void> {
    try {
      this.bookmarks = await AppModule.bookmarks.getByBook(this.book.name, this.book.author);
    } catch (err) {
      Logger.error('loadBookmarks failed: ' + (err as Error).message);
      AppToast.show('书签加载失败');
    }
  }

  /** 在当前章节加书签（章节级定位，chapterPos 暂为 0） */
  private async addBookmark(): Promise<void> {
    try {
      const exists: boolean = await AppModule.bookmarks.exists(this.book.bookUrl, this.chapterIndex, 0);
      if (exists) {
        AppToast.show('本章已有书签');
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
      AppToast.show('已添加书签');
    } catch (err) {
      Logger.error('addBookmark failed: ' + (err as Error).message);
      AppToast.show('添加书签失败');
    }
  }

  private jumpToBookmark(bm: Bookmark): void {
    this.sheetVisible = false;
    const target: number = this.normalizeReadableIndex(bm.chapterIndex);
    if (target < 0) {
      AppToast.show('章节已变化，无法跳转');
      return;
    }
    this.chapterIndex = target;
    this.loadChapter();
    this.notifyChapterContext();
    this.saveProgress();
  }

  private async deleteBookmark(bm: Bookmark): Promise<void> {
    try {
      await AppModule.bookmarks.delete(bm.time);
      await this.loadBookmarks();
      AppToast.show('已删除书签');
    } catch (err) {
      Logger.error('deleteBookmark failed: ' + (err as Error).message);
      AppToast.show('删除书签失败');
    }
  }

  /** 打开划线笔记面板并刷新列表 */
  private openMarkings(): void {
    this.openBookSheet(BookSheetTab.NOTE);
  }

  private async loadMarkings(): Promise<void> {
    try {
      this.markings = await AppModule.markings.getByBook(this.book.name, this.book.author, null);
    } catch (err) {
      Logger.error('loadMarkings failed: ' + (err as Error).message);
      AppToast.show('划线加载失败');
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
      AppToast.show('章节未加载');
      return;
    }
    const excerpt: string = this.firstParagraph();
    if (excerpt.length === 0) {
      AppToast.show('本章暂无内容');
      return;
    }
    try {
      // 落库统一走上游 domain/usecase/SaveMarkingUseCase.kt 的落地：
      // 同锚点（章序 + 章内位置 + 归一化文本）已存在则原地更新，否则新增；id 用 Uuid。
      const position: number = Math.max(this.content.indexOf(excerpt), 0);
      const existing: BookMarking | null = await AppModule.saveMarkings.find(this.book.name, this.book.author,
        this.chapterIndex, position, excerpt);
      if (existing !== null) {
        AppToast.show('本章已划线');
        return;
      }
      const chapter: BookChapter = this.chapters[this.chapterIndex];
      await AppModule.saveMarkings.save(this.book.name, this.book.author, this.book.bookUrl,
        this.chapterIndex, position, excerpt, SaveMarkingUseCase.DEFAULT_STYLE,
        chapter === undefined ? '' : chapter.title);
      await this.loadMarkings();
      AppToast.show('已划线本章');
    } catch (err) {
      Logger.error('addChapterMarking failed: ' + (err as Error).message);
      AppToast.show('划线失败');
    }
  }

  private jumpToMarking(marking: BookMarking): void {
    this.sheetVisible = false;
    // chapterIndex 在上游是可空列（BookMarking.chapterIndex: Int?）；没有章序的标记无法定位
    if (marking.chapterIndex === null) {
      AppToast.show('章节已变化，无法跳转');
      return;
    }
    const target: number = this.normalizeReadableIndex(marking.chapterIndex);
    if (target < 0) {
      AppToast.show('章节已变化，无法跳转');
      return;
    }
    this.chapterIndex = target;
    this.loadChapter();
    this.notifyChapterContext();
    this.saveProgress();
  }

  private async deleteMarking(marking: BookMarking): Promise<void> {
    try {
      await AppModule.markings.delete(marking.id);
      await this.loadMarkings();
      AppToast.show('已删除划线');
    } catch (err) {
      Logger.error('deleteMarking failed: ' + (err as Error).message);
      AppToast.show('删除划线失败');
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
  private measuredBlocks(style: ReaderParagraphStyle, bodyAlignment: ReaderTextAlignmentValue): ReaderMeasuredBlock[] {
    const measured: ReaderMeasuredBlock[] = [];
    // #366 W1：内容区宽（px）作为测量约束宽，与分页器 contentWidthPx 同一口径
    const constraintWidthPx: number = this.contentWidthPx();
    // A1（Refs #142）：测量字重与渲染同源——同一 textWeight()（config.textBold → 1→900/2→300/100..900 直取），
    // 由 ReaderParagraphStyleFactory.fromConfig 注入 style.fontWeight，此处不再就地重算。
    // A2（Refs #142）：页 0 标题预留——渲染侧在页 0 绘制章节标题 Text（titleSizeVp + Bold +
    // titleTop/BottomSpacing margin），分页面此前不知道其占高。这里用与渲染同源的参数把标题测成
    // emphasized 段插到块序列头部，分页器按真实占高预留；titleMode=2（隐藏）时双测同源地都不画也不留。
    if (this.showChapterTitle()) {
      const titleStyle: ReaderParagraphStyle = ReaderParagraphStyleFactory.forTitle(
        this.getUIContext(), this.config, this.titleSizeVp(), style.colorArgb, this.titleWeight(), this.titleTextAlign());
      measured.push(ParagraphMeasurer.buildTitleBlock(
        this.getUIContext(), this.currentTitle(), titleStyle,
        this.config.titleMode === 1 ? ReaderTextAlignment.CENTER : ReaderTextAlignment.START, constraintWidthPx,
        this.highlightStyleRanges, 0));
    }
    for (let i: number = 0; i < this.contentSegments.length; i++) {
      if (i > 0) {
        measured.push(new ReaderMeasuredBlockPageBreak());
      }
      // 文本块测量走唯一入口 ParagraphMeasurer（#366 W1）；图片块按原始像素尺寸单独成块（ReaderMeasuredBlockImage）
      for (const block of ReaderContentBlockLayout.buildBlocks(
        this.getUIContext(), this.contentSegments[i], style, bodyAlignment, this.imageSizes, constraintWidthPx,
        this.highlightStyleRanges, 0, false)) {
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
      Logger.info('[ReaderPerf] paginate skip segs=' + this.contentSegments.length.toString() + ' w=' + this.areaWidthPx.toFixed(0) + ' h=' + this.areaHeightPx.toFixed(0));
      this.pages = [];
      return;
    }
    try {
      const density: number = ReaderParagraphStyleFactory.densityPx();
      // #366 W1：字号 / 行高 / 字距 / 段距的唯一产地（fp2px 语义；旧式 textSize × density 只在 fontScale=1 成立）
      const style: ReaderParagraphStyle = ReaderParagraphStyleFactory.fromConfig(
        this.getUIContext(), this.config, this.textColorArgb(), this.textWeight(), this.bodyTextAlign());
      // #362 W2：这一份样式留给渲染（TextController.setStyledString 的同一份产出）
      this.paragraphStyle = style;
      // #277：对齐进测量链——textFullJustify（上游 ReadSettings.kt:16 默认 true）→ JUSTIFY，
      // 与渲染侧 bodyTextAlign() 同一布尔源，分页断行与渲染换行共用一套对齐语义
      const bodyAlignment: ReaderTextAlignmentValue = this.readingSettings.textFullJustify
        ? ReaderTextAlignment.JUSTIFY : ReaderTextAlignment.START;
      this.rebuildHighlightStyleRanges();
      const blocks: ReaderMeasuredBlock[] = this.measuredBlocks(style, bodyAlignment);
      const config = new ReaderPaginationConfig({
        chapterIndex: this.chapterIndex,
        chapterTitle: this.currentTitle(),
        // 契约（#365 ⑨）：视口只在 onAreaChange 的 area→px 换算点整数化一次，此处与分页器内一律不再取整
        viewportWidthPx: this.areaWidthPx,
        viewportHeightPx: this.areaHeightPx,
        // 四边内边距各自取值（上游 paddingLeft/Top/Right/Bottom 分档存，面板里也是四个滑杆）
        paddingLeftPx: ReaderParagraphStyleFactory.vpToPx(this.config.paddingLeft),
        paddingTopPx: ReaderParagraphStyleFactory.vpToPx(this.config.paddingTop),
        paddingRightPx: ReaderParagraphStyleFactory.vpToPx(this.config.paddingRight),
        paddingBottomPx: ReaderParagraphStyleFactory.vpToPx(this.config.paddingBottom),
        lineHeightPx: style.lineHeightPx,
        baselineOffsetPx: style.lineHeightPx * 0.8,
        // 段距直接进分页：上游 paragraphSpacingPx = 正文行高 × paragraphSpacing / 10
        paragraphSpacingPx: style.paragraphSpacingPx,
        // A2（Refs #142）：页 0 标题预留接线——同一来源（config.titleTopSpacing/titleBottomSpacing，vp→px），
        // 与渲染侧标题 Text margin（view/ReaderView.ets:1899-1901）同字段
        titleTopSpacingPx: ReaderParagraphStyleFactory.vpToPx(this.config.titleTopSpacing),
        titleBottomSpacingPx: ReaderParagraphStyleFactory.vpToPx(this.config.titleBottomSpacing),
        // #277：字距进分页——分页器在断行/推进时按字符间距累加（ReaderPaginator.ets :1109/:1437）
        // #366 W1：统一为渲染侧 fp 字距（fp2px），旧式 letterSpacing × fontSizePx 与渲染差 20 倍
        letterSpacingPx: style.letterSpacingPx,
        // #792：ReadBookConfig 的 underline / underlineHeight / underlinePadding / underlineExtend / dotted*
        pageUnderline: ReadStyleHighlightProducer.pageUnderlineFromConfig(
          this.config, ReaderParagraphStyleFactory.densityPx(), ReadBookConfig.isEInkMode(),
          this.isNightTheme(), false)
      });
      const result: ReaderPage[] = ReaderPaginator.paginateBlocks(blocks, config);
      Logger.info('[ReaderPerf] paginate vp=' + this.areaWidthPx.toString() + 'x' + this.areaHeightPx.toString() + ' density=' + density.toFixed(2) + ' fs=' + style.fontSizePx.toFixed(1) + ' lh=' + style.lineHeightPx.toFixed(1) + ' pages=' + result.length.toString());
      const pageStats: string[] = [];
      for (let pi = 0; pi < Math.min(result.length, 4); pi++) {
        let maxB: number = 0;
        for (const el of result[pi].elements) {
          if (el.bounds.bottom > maxB) maxB = el.bounds.bottom;
        }
        pageStats.push(pi.toString() + ':' + result[pi].elements.length.toString() + '@' + maxB.toFixed(0));
      }
      Logger.info('[ReaderPerf] paginate2 cfg=ts' + this.config.textSize.toString() + ' pad' + this.config.paddingLeft.toString() + '/' + this.config.paddingTop.toString() + '/' + this.config.paddingRight.toString() + '/' + this.config.paddingBottom.toString() + ' ps=' + this.config.paragraphSpacing.toString() + ' lse=' + this.config.lineSpacingExtra.toString() + ' pages3=' + pageStats.join(','));
      const firstText: ReaderElement | null = result.length > 0 && result[0].elements.length > 0 ? result[0].elements[0] : null;
      if (firstText !== null && firstText.kind === 'Text') {
        const rows: number[] = [];
        for (const el of result[0].elements) {
          const top: number = Math.round(el.bounds.top);
          if (!rows.includes(top)) rows.push(top);
        }
        Logger.info('[ReaderPerf] paginate3 styleFs=' + (firstText as ReaderElementText).style.fontSizePx.toFixed(1) + ' rows=' + rows.length.toString() + ' row0top=' + rows[0].toString() + ' row1top=' + (rows.length > 1 ? rows[1].toString() : '-'));
      if (result.length > 0) {
        Logger.info('[ReaderPerf] paginate4 p0textLines=' + result[0].text.split('\n').length.toString() + ' p0textLen=' + result[0].text.length.toString() + ' p0els=' + result[0].elements.length.toString());
      }
      } else {
        Logger.info('[ReaderPerf] paginate3 firstEl=' + (firstText === null ? 'none' : (firstText as ReaderElement).kind));
      }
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
      // #431 C3：页内翻页也要上行进度读数（壳下栏行1 的进度/页号与这里同源）
      this.notifyBottomState();
      return;
    }
    this.goChapter(-1);
  }

  private nextPage(): void {
    if (this.pageIndex + 1 < this.pages.length) {
      this.pageIndex += 1;
      this.saveProgress();
      // #431 C3：页内翻页也要上行进度读数
      this.notifyBottomState();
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
    const goStartMs: number = Date.now();
    let target: number = -1;
    if (this.chapterIndex >= 0 && this.chapterIndex < this.chapters.length) {
      target = this.findReadable(this.chapterIndex, delta);
    } else {
      // chapterIndex 为 -1（目录只有卷 / 尚未定位）：从目录相应的一端开始扫
      target = delta > 0 ? this.findReadable(-1, 1) : this.findReadable(this.chapters.length, -1);
    }
    if (target < 0) {
      AppToast.show(delta > 0 ? '已经是最后一章' : '已经是第一章');
      return;
    }
    this.chapterIndex = target;
    await this.loadChapter();
    this.perfMark('goChapter.loadChapter', goStartMs);
    this.notifyChapterContext();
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
    this.notifyChapterContext();
    await this.saveProgress();
    this.scrollToTop();
  }

  private openToc(): void {
    this.tocSheetChapters = this.tocDisplayChapters();
    this.sheetType = SHEET_TOC;
    // issue #284：统一书籍底栏默认标签=目录、记忆上次选中
    this.bookSheetTab = bookSheetLastTab();
    this.bookSheetInfo = this.buildSheetInfo();
    this.sheetVisible = true;
  }

  /** 书籍底栏「书籍信息」标签的书目投影（Book 实体 → BookInfoBookUi 契约模型，与详情整页同模型） */
  private buildSheetInfo(): BookInfoBookUi {
    const info: BookInfoBookUi = new BookInfoBookUi();
    info.bookUrl = this.book.bookUrl;
    info.name = this.book.name;
    info.author = this.book.author;
    info.origin = this.book.origin;
    info.originName = this.book.originName;
    info.coverPath = this.book.coverPath.length > 0 ? this.book.coverPath : null;
    info.group = this.book.group;
    info.isLocal = this.book.origin === BookType.localTag;
    info.type = this.book.type;
    info.totalChapterNum = this.readableCount > 0 ? this.readableCount : this.book.totalChapterNum;
    info.durChapterTitle = this.book.durChapterTitle;
    info.remark = this.book.remark;
    info.intro = this.book.intro;
    info.customTag = this.book.customTag ?? '';
    return info;
  }

  /**
   * 「整页」升格入口的目的地（issue #337 后本屏只剩这一个用途）：独立详情整页是完整详情目的地，
   * 面板内的换源/分组/编辑信息/分享/更多不再落这里。
   */
  private openBookInfoForSheetAction(): void {
    this.sheetVisible = false;
    MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, RouteParams.bookInfo(this.book));
  }

  /**
   * 详情副作用落地（阅读页宿主）：能就地服务的就地服务，需要别的屏的走既有路由。
   * 「有哪些副作用」的单源在 ui/book/info/BookInfoActionHost.runEffects。
   */
  private infoSinks(): BookInfoActionSinks {
    const sinks: BookInfoActionSinks = new BookInfoActionSinks();
    sinks.showMessage = (message: string): void => {
      AppToast.show(message);
    };
    sinks.openReader = (bookUrl: string, inBookshelf: boolean, chapterChanged: boolean): void => {
      if (bookUrl === this.book.bookUrl) {
        return; // 已在本书阅读页
      }
      const param: ReadBookParam = new ReadBookParam();
      param.bookUrl = bookUrl;
      param.inBookshelf = inBookshelf;
      param.chapterChanged = chapterChanged;
      MainNavigator.navigateToRoute(ROUTE_READ_BOOK, param);
    };
    sinks.openToc = (): void => {
      // 阅读页自身就是目录底栏宿主：切到目录标签并把本屏展示序列填好
      this.tocSheetChapters = this.tocDisplayChapters();
      this.bookSheetTab = BookSheetTab.TOC;
      saveBookSheetLastTab(BookSheetTab.TOC);
      this.sheetType = SHEET_TOC;
      this.sheetVisible = true;
    };
    sinks.openBookInfoEdit = (bookUrl: string): void => {
      const param: BookInfoEditParam = new BookInfoEditParam();
      param.bookUrl = bookUrl;
      MainNavigator.navigateToRoute(ROUTE_BOOK_INFO_EDIT, param);
    };
    sinks.openSourceLogin = (sourceUrl: string): void => {
      const param: SourceLoginParam = new SourceLoginParam();
      param.sourceUrl = sourceUrl;
      MainNavigator.navigateToRoute(ROUTE_SOURCE_LOGIN, param);
    };
    sinks.openSearch = (keyword: string): void => {
      const param: SearchParam = new SearchParam();
      param.key = keyword;
      MainNavigator.navigateToRoute(ROUTE_SEARCH, param);
    };
    sinks.openKnowledge = (bookUrl: string): void => {
      const param: BookKnowledgeParam = new BookKnowledgeParam();
      param.bookUrl = bookUrl;
      MainNavigator.navigateToRoute(ROUTE_BOOK_KNOWLEDGE, param);
    };
    sinks.openBookInfo = (name: string, author: string, origin: string, coverPath: string): void => {
      const param: BookInfoParam = new BookInfoParam();
      param.name = name;
      param.author = author;
      param.origin = origin;
      param.coverPath = coverPath;
      MainNavigator.navigateToRoute(ROUTE_BOOK_INFO, param);
    };
    sinks.openExploreShow = (sourceUrl: string): void => {
      const param: ExploreShowParam = new ExploreShowParam();
      param.bookSourceUrl = sourceUrl;
      MainNavigator.navigateToRoute(ROUTE_EXPLORE_SHOW, param);
    };
    sinks.shelfChanged = (): void => {
      MainNavigator.requestShelfRefresh();
    };
    sinks.finish = (): void => {
      this.sheetVisible = false;
    };
    return sinks;
  }

  /** 装载详情 VM（幂等）后执行动作：把「面板动作」与「VM 是否已装载」解耦 */
  private ensureInfoHostThen(action: () => void): void {
    this.infoHost.load(this.book.bookUrl, this.book.name, this.book.author, this.book.origin, this.book.coverPath)
      .then((): void => {
        this.infoVersion = this.infoHost.version;
        action();
      })
      .catch((err: Error): void => {
        Logger.error('ReaderView info host load failed: ' + err.message);
      });
  }

  /** 面板动作统一入口：先收书籍底栏再分派意图（层级两层制，不做 sheet 叠 sheet） */
  private runInfoIntent(intent: BookInfoIntent): void {
    this.sheetVisible = false;
    this.ensureInfoHostThen((): void => {
      this.infoHost.dispatch(intent, this.infoSinks());
      this.infoVersion = this.infoHost.version;
    });
  }

  /** 「更多」菜单分派：目录刷新本屏可服务，其余按 detail/DetailOverlays 单源意图走 VM */
  private runInfoMenuKey(key: string): void {
    if (key === DetailMenuKeys.REFRESH) {
      this.refreshTocAction();
      return;
    }
    this.runInfoIntent(detailMenuIntentOf(key));
  }

  /** 菜单动作 → 既有半模态面板（芯内只有这一套面板，不重建第二套）。 */
  private openMenuPanel(actionId: string): void {
    if (actionId === ReaderMenuActionId.TOC) {
      this.openToc();
      return;
    }
    if (actionId === ReaderMenuActionId.SEARCH) {
      this.openSearch();
      return;
    }
    if (actionId === ReaderMenuActionId.BOOKMARK) {
      this.openBookmarks();
      return;
    }
    if (actionId === ReaderMenuActionId.MARKING) {
      this.openMarkings();
      return;
    }
    if (actionId === ReaderMenuActionId.SETTINGS || actionId === ReaderMenuActionId.INTERFACE) {
      this.sheetType = SHEET_SETTINGS;
      this.sheetVisible = true;
      return;
    }
  }

  /** 刷新目录后重载：重建底栏展示序 → 按库里进度重开（章节落点收敛可读章节，与 initReader 同口径）。 */
  private async reloadAfterTocRefresh(): Promise<void> {
    try {
      const list: BookChapter[] = await AppModule.chapters.getChapterList(this.book.bookUrl);
      this.chapters = list;
      this.prepareReadableIndexes(list);
      this.refreshToc();
      let index: number = this.book.durChapterIndex;
      if (index < 0 || index >= list.length) {
        index = 0;
      }
      this.chapterIndex = list.length === 0 ? 0 : this.normalizeReadableIndex(index);
      await this.loadChapter();
      this.notifyChapterContext();
    } catch (err) {
      Logger.error('reloadAfterTocRefresh failed: ' + (err as Error).message);
    }
  }

  /** 跨章翻页性能打点（hilog；分段毫秒落 PR，卡顿段按层归属）。 */
  private perfMark(stage: string, startMs: number): void {
    Logger.info('[ReaderPerf] ' + stage + '=' + (Date.now() - startMs).toString() + 'ms chapter=' + this.chapterIndex.toString());
  }

  /** #430：上栏尾入口信号 → 既有 openToc()（统一书籍底栏，默认标签=目录；复用唯一面板，不建第二套）。 */
  private onTailEntryTickChange(): void {
    if (this.tailEntryTick > 0) {
      this.openToc();
    }
  }

  /** #431 C3：下栏命令投递（壳→芯）。seq 触发 + 单槽载荷（形态同 SettingSearchTarget，见 ReaderMenuDefs 注释）。
   *  行1 走既有翻页动作 prevPage / nextPage；行2 走既有 onMenuAction 分支（BOOK_SHEET 为本卡新增分支）。 */
  private onBottomActionSeqChange(): void {
    const actionId: string = ReaderBottomActionJump.take();
    if (actionId.length === 0) {
      return;
    }
    if (actionId === ReaderActionId.PREV_PAGE) {
      this.prevPage();
      return;
    }
    if (actionId === ReaderActionId.NEXT_PAGE) {
      this.nextPage();
      return;
    }
    this.onMenuAction(actionId);
    this.notifyBottomState();
  }

  /** #431 C3：下栏数据上行唯一出口（进度读数走既有 progressText()，状态位走既有 autoReadActive / config.theme）。 */
  private notifyBottomState(): void {
    this.onBottomStateChange(this.progressText(), this.autoReadActive, this.config.theme);
  }

  /** 菜单的章节上下文镜像（@State 才驱动菜单重绘）。 */
  private notifyChapterContext(): void {
    this.menuChapterTitle = this.currentTitle();
    this.menuProgressText = this.progressText();
    this.menuChapterIndex = this.chapterIndex;
    // #430：章名上行给壳（标题栏 subTitle），换章后随数据更新
    this.onChapterChange(this.currentTitle());
    // #431 C3：下栏读数与阅读主题随章上下文一起上行（进度文本与菜单镜像同源）
    this.notifyBottomState();
  }

  /** #430：卸载时落进度与阅读时长（原 exitReader 持久化面随 topBar「返回」钮删除，收敛到此唯一出口；
   * 退出链路 = 壳 onBackPressed → onExit → 路由 pop → 本钩子）。跳章/翻页途中仍按既有 saveProgress 落库。 */
  private async persistOnExit(): Promise<void> {
    try {
      await this.saveProgress();
      if (this.enterTimeMs > 0) {
        await AppModule.books.addReadTime(this.book.bookUrl, Date.now() - this.enterTimeMs);
        this.enterTimeMs = 0;
      }
    } catch (err) {
      Logger.error('persistOnExit failed: ' + JSON.stringify(err));
    }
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
    // #431 C3：排版/主题变更后下栏读数与外观同步上行（主题跟 config.theme，进度跟新分页）
    this.notifyBottomState();
  }

  private async persistConfig(next: ReadBookConfig): Promise<void> {
    try {
      await AppModule.settings.saveReadConfig(next);
    } catch (err) {
      Logger.error('saveReadConfig failed: ' + JSON.stringify(err));
    }
  }

  /** 统一书籍底栏（issue #284）：目录/书籍信息/书签/笔记四标签，读写走既有仓储与跳章链 */
  @Builder
  bookSheetPanel() {
    BookSheet({
      tab: this.bookSheetTab,
      onTabChange: (tab: number): void => {
        this.bookSheetTab = tab;
        saveBookSheetLastTab(tab);
        if (tab === BookSheetTab.BOOKMARK) {
          this.loadBookmarks();
        } else if (tab === BookSheetTab.NOTE) {
          this.loadMarkings();
        } else if (tab === BookSheetTab.INFO) {
          this.bookSheetInfo = this.buildSheetInfo();
        }
      },
      chapters: this.tocSheetChapters,
      durIndex: this.chapterIndex,
      durTitle: this.currentTitle(),
      onChapterClick: (position: number): void => {
        if (position >= 0 && position < this.tocSheetChapters.length) {
          this.jumpTo(this.tocSheetChapters[position].index);
        }
      },
      onReverse: (): void => {
        this.tocReversed = !this.tocReversed;
        this.refreshToc();
      },
      onRefresh: (): void => {
        this.refreshTocAction();
      },
      onLocate: (): void => {
        this.jumpTo(this.chapterIndex);
      },
      bookInfo: this.bookSheetInfo,
      chapterCount: this.readableCount,
      inBookshelf: true,
      // 「更多」菜单条件位从 VM 快照取（与详情页同源；本地书无书源 -> 书源门控项隐藏）
      bookSourceUi: this.infoHost.snapshot().bookSourceUi,
      deleteAlertEnabled: this.infoHost.snapshot().deleteAlertEnabled,
      bookPrivate: this.infoHost.snapshot().bookPrivate,
      onInfoRead: (): void => {
        this.sheetVisible = false;
      },
      onInfoToc: (): void => {
        this.tocSheetChapters = this.tocDisplayChapters();
        this.bookSheetTab = BookSheetTab.TOC;
        saveBookSheetLastTab(BookSheetTab.TOC);
      },
      onInfoChangeSource: (): void => {
        // 真接线：收底栏后进换源面板（ui/book/info/detail/DetailSourceSheet，单源）
        this.runInfoIntent(BookInfoIntent.of(BookInfoIntentKind.CHANGE_SOURCE_CLICK));
      },
      onInfoGroup: (): void => {
        // 真接线：分组面板（DetailGroupSheet）确认落库由 VM SELECT_GROUP 负责
        this.runInfoIntent(BookInfoIntent.of(BookInfoIntentKind.SELECT_GROUP));
      },
      onInfoEditInfo: (): void => {
        // 真接线：编辑信息菜单动作 -> 详情 VM 的 EDIT 副作用 -> ROUTE_BOOK_INFO_EDIT
        this.runInfoIntent(BookInfoIntent.menu(BookInfoMenuAction.EDIT));
      },
      onInfoShare: (): void => {
        // 真接线：系统分享（与详情页动作行同一实现）
        this.sheetVisible = false;
        shareBookInfo(this.getUIContext(), this.bookSheetInfo);
      },
      onInfoMenuAction: (key: string): void => {
        // 「更多」键 -> 动作 = detail/DetailOverlays 单源映射
        this.runInfoMenuKey(key);
      },
      onOpenFullDetail: (): void => {
        this.openBookInfoForSheetAction();
      },
      onCacheAll: (): void => {
        // #446 M2 一键缓存：收底栏后整本入队（0 → total-1；本地书不缓存同 toggleBookDownload 判据，空区间 CacheBook.start 自守卫）
        this.sheetVisible = false;
        if (!Book.isLocal(this.book)) {
          CacheBook.start(this.book, 0, this.book.totalChapterNum - 1);
        }
      },
      onTxtTocRule: (): void => {
        // #446 M6 TXT 目录规则：收底栏后进规则管理页（并族出口）
        this.sheetVisible = false;
        MainNavigator.navigateToRoute(ROUTE_TXT_TOC_RULE, new TxtTocRuleParam());
      },
      bookmarks: this.bookmarks,
      markings: this.markings,
      onBookmarkJump: (bm: Bookmark): void => {
        this.jumpToBookmark(bm);
      },
      onBookmarkDelete: (bm: Bookmark): void => {
        this.deleteBookmark(bm);
      },
      onBookmarkAdd: (): void => {
        this.addBookmark();
      },
      onNoteJump: (marking: BookMarking): void => {
        this.jumpToMarking(marking);
      },
      onNoteDelete: (marking: BookMarking): void => {
        this.deleteMarking(marking);
      },
      onNoteAdd: (): void => {
        this.addChapterMarking();
      }
    })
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

  /** 半模态高度（目录/搜索走 SheetSize.LARGE 官方档位）：设置 380 */
  private sheetHeight(): number {
    return 380;
  }

  @Builder
  sheetContent() {
    if (this.sheetType === SHEET_TOC) {
      // issue #284：SHEET_TOC 分支即统一书籍底栏（默认标签=目录，四标签内切换不再换 sheetType）
      this.bookSheetPanel()
    } else if (this.sheetType === SHEET_SEARCH) {
      this.searchContent()
    } else {
      this.settingsContent()
    }
  }

  /**
   * 正文段渲染：Text + TextController.setStyledString（issue #362 ①，A′ 方案）。
   *
   * 字号 / 行高 / 字距 / 对齐不再走组件属性链 —— 它们全部由 StyledString 给，且是 W1 测量用的
   * 同一份 ReaderParagraphStyleFactory 产出（测量与渲染不得各造一份）；属性链只留颜色（颜色不进排版）。
   * onAreaChange 回读实测高度与实测行数，与分页行盒（rowTopPx / rowBottomPx / rowCount）对拍，
   * 读数打 [ReaderPerf] textMeasure（判据见卡 #362：本卡列未验证，交 device）。
   */
  @Builder
  textUnit(item: ReaderPageRenderItem) {
    Column() {
      Text('', { controller: item.textController() })
        .width('100%')
        .fontColor(this.textColor())
        .onAppear(() => {
          item.textController().setStyledString(item.styledValue());
        })
        .onAreaChange((oldValue: Area, newValue: Area) => {
          this.logTextMeasure(item, Number(newValue.height));
        })
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .margin({ top: this.pxToVp(item.gapTopPx) })
  }

  /**
   * 非文本单元渲染（issue #362 ②③）：图片 / 空行 / 分隔线与页下划线 / 段首装饰。
   * 线与装饰是叠在行上的部件，一律用 0 高容器 + clip(false) 画，不让线宽累积成行距。
   */
  @Builder
  nonTextUnit(item: ReaderPageRenderItem) {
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
      .margin({ top: this.pxToVp(item.gapTopPx) })
    } else if (item.kind === 'Spacer') {
      // ③ 空行渲染通道：分页给空行留的高按原值还给渲染（splitParagraphs 丢掉的空段在这里补回）
      Row()
        .width('100%')
        .height(this.pxToVp(item.heightPx))
        .margin({ top: this.pxToVp(item.gapTopPx) })
    } else if (item.kind === 'Rule') {
      // ② 分隔线 / 页下划线（0 高叠加物）
      Stack() {
        Column()
          .width(item.widthPx > 0 ? this.pxToVp(item.widthPx) : '100%')
          .height(this.pxToVp(item.thicknessPx > 0 ? item.thicknessPx : 1))
          .backgroundColor(this.argbToHex(item.colorArgb))
      }
      .width('100%')
      .height(0)
      .clip(false)
      .margin({ top: this.pxToVp(item.gapTopPx) })
    } else if (item.kind === 'ParagraphMarker') {
      // ② 段首装饰（QUOTE 竖条 / BULLET 圆点或序号），同样 0 高叠加
      Stack() {
        if (item.label.length > 0) {
          Text(item.label)
            .fontSize(this.pxToVp(item.heightPx > 0 ? item.heightPx : 14))
            .fontColor(this.argbToHex(item.colorArgb))
        } else {
          Column()
            .width(this.pxToVp(item.thicknessPx > 0 ? item.thicknessPx : 2))
            .height(this.pxToVp(item.heightPx > 0 ? item.heightPx : 1))
            .borderRadius(item.circular ? this.pxToVp(item.thicknessPx > 0 ? item.thicknessPx : 2) : 0)
            .backgroundColor(this.argbToHex(item.colorArgb))
        }
      }
      .width('100%')
      .height(0)
      .clip(false)
      .margin({ top: this.pxToVp(item.gapTopPx) })
    }
  }

  /** 分页正文：元素驱动的渲染单元（Text / Image / 空行 / 分隔线 / 段首装饰）。 */
  @Builder
  pageItems() {
    ForEach(this.pageRenderItems(), (item: ReaderPageRenderItem) => {
      if (item.kind === 'Text') {
        this.textUnit(item)
      } else {
        this.nonTextUnit(item)
      }
    }, (item: ReaderPageRenderItem) => item.key)
  }

  /** 滚动兜底正文（分页失败）：同一条 Text 渲染路径（含章首标题，样式同源）。 */
  @Builder
  fallbackItems() {
    ForEach(this.contentRenderItems(), (item: ReaderPageRenderItem) => {
      this.textUnit(item)
    }, (item: ReaderPageRenderItem) => item.key)
  }

  /**
   * 设备对拍读数（issue #362 未验证项，交 device）：Text 实测高 / 实测行数 vs 分页行盒。
   * 判据：|Σ(段实测高) − 行盒高| ≤ 1px、逐段行数相等、页面实测内容底落在 contentBottomPx 下界内。
   */
  private logTextMeasure(item: ReaderPageRenderItem, heightVp: number): void {
    const heightPx: number = ReaderParagraphStyleFactory.vpToPx(heightVp);
    const rowBoxPx: number = item.rowBottomPx - item.rowTopPx;
    let rendered: number = -1;
    try {
      rendered = item.textController().getLayoutManager().getLineCount();
    } catch (err) {
      rendered = -1;
    }
    Logger.info('[ReaderPerf] textMeasure page=' + this.pageIndex.toString() +
      ' para=' + item.paragraphIndex.toString() +
      ' h=' + heightPx.toFixed(1) + ' rowBox=' + rowBoxPx.toFixed(1) +
      ' delta=' + (heightPx - rowBoxPx).toFixed(1) +
      ' lines=' + rendered.toString() + ' expLines=' + item.rowCount.toString() +
      ' gap=' + this.pxToVp(item.gapTopPx).toFixed(1));
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        // #432 C4：自绘顶栏已随 #430 删除；上下栏本体在壳 ReaderChrome（层叠于主体上层），本页芯不再持有栏显隐状态。
        // 正文区只保留正文 + 页眉/页脚提示行。

        // 页眉提示行：正文区之外不占分页面积；上下栏在场时让位（#261/#277 机制；#432 C4 判据由菜单开合改为 chrome 显隐）
        if (!this.chromeVisible && this.tipRowVisible(true)) {
          this.tipRow(true)
        }

        Stack() {
          if (this.pages.length > 0) {
            Column() {
              // 正文：分页器元素驱动。章首标题块本身就在元素里（emphasized 段走标题样式），
              // 不再另画一遍标题（旧路径页 0 会把标题画两次，且第二次与分页几何不同源）。
              this.pageItems()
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
                .onClick(() => {
                  // #432 C4：正文中央 = 切换上下栏显隐（上游 ReadBookControllerTapAction.toggleMenu 的迁移形态）；唯一入口 = 壳 ReaderShell.toggleChrome()。
                  this.onChromeToggle();
                })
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
            // 滚动兜底模式同样走 Text + StyledString（与分页测量同一份样式产出），
            // 标题也是单元之一（同一条渲染路径，不再走属性链那套字号/行高）
            this.fallbackItems()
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
          // Area.width/height 单位是 vp（官方 onAreaChange 口径）；分页器与逐字测量全 px 口径，
          // 这里必须乘回 px：不乘会把视口缩小 density 倍，每页只装 1/density 的内容，正是「下半空白」形态。
          // 契约（#365 ⑨）：整数化只允许发生在这里（area→px 换算点），进入 ReaderPaginationConfig 后禁止再取整。
          const w: number = ReaderParagraphStyleFactory.vpToPx(Number(newValue.width));
          const h: number = ReaderParagraphStyleFactory.vpToPx(Number(newValue.height));
          const wPx: number = Math.round(w);
          const hPx: number = Math.round(h);
          if (wPx > 0 && hPx > 0 && (Math.abs(wPx - this.areaWidthPx) > 2 || Math.abs(hPx - this.areaHeightPx) > 2)) {
            Logger.info('[ReaderPerf] onAreaChange raw=' + Number(newValue.width).toFixed(1) + 'x' + Number(newValue.height).toFixed(1) + ' density=' + ReaderParagraphStyleFactory.densityPx().toFixed(2) + ' px=' + w.toFixed(0) + 'x' + h.toFixed(0));
            this.areaWidthPx = wPx;
            this.areaHeightPx = hPx;
            this.paginateChapter();
          }
        })

        // 页脚提示行：正文区之外；上下栏在场时整行让位（issue #261 教训 + #277；#432 C4 判据改 chrome 显隐）
        if (!this.chromeVisible && this.tipRowVisible(false)) {
          this.tipRow(false)
        }

        // #431 C3：底栏已迁到统一阅读壳下栏槽（ui/reader/ReaderBottomBar，壳常驻两行命令栏），
        // 本页芯不再自绘底栏（替换即删除，AGENTS.md §5.1）
      }
      .width('100%')
      .height('100%')

      if (this.toast.length > 0) {
        Text(this.toast)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .backgroundColor('#CC000000')
          .borderRadius(18)
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .margin({ bottom: 72 })
      }

      // issue #337：面板内详情动作的真落地层（分组/换源/编辑信息/分享/更多；一份实现两宿主共用）
      BookInfoPanels({
        vm: this.infoHost.vm,
        version: this.infoVersion,
        onIntent: (intent: BookInfoIntent): void => {
          this.infoHost.dispatch(intent, this.infoSinks());
          this.infoVersion = this.infoHost.version;
        },
        onSearchInSource: (sourceUrl: string, keyword: string): Promise<SearchBook[]> => {
          return this.infoHost.searchInSource(sourceUrl, keyword);
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.colors().background)
    .bindContentCover(this.menuVisible, this.menuCover(), {
      modalTransition: ModalTransition.DEFAULT,
      onDisappear: (): void => {
        this.menuVisible = false;
      }
    })
    .onKeyEvent((event: KeyEvent) => {
      // 上游 volumeKeyPage：音量键翻页（UP=上一页/DOWN=下一页），朗读中默认不翻（volumeKeyPageOnPlay）。
      // ArkUI 组件键事件是 UI KeyEvent：type/keyCode（非 multimodalInput 的 action/key.code）。
      if (event.type !== KeyType.Down) {
        return false;
      }
      if (event.keyCode !== KeyCode.KEYCODE_VOLUME_UP && event.keyCode !== KeyCode.KEYCODE_VOLUME_DOWN) {
        return false;
      }
      if (!this.readingSettings.volumeKeyPage) {
        return false;
      }
      if (!this.readingSettings.volumeKeyPageOnPlay && this.aloudRunning) {
        return false;
      }
      if (event.keyCode === KeyCode.KEYCODE_VOLUME_UP) {
        this.prevPage();
      } else {
        this.nextPage();
      }
      return true;
    })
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