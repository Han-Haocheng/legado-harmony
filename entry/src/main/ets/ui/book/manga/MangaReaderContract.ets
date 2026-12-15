/**
 * 漫画阅读器状态模型 —— 上游 ui/book/manga/MangaReaderContract.kt（420 行）在 ArkUI 侧的等价物。
 *
 * 保留上游的形状：UiState 聚合「书籍/章节/页列表/当前页/菜单与弹层/设置快照」，
 * 页项区分 Page（正常页）与 ChapterEdge（章边界提示），设置按分类（阅读/页脚/菜单/滤镜/自动阅读）分组。
 * 折叠掉的：Intent sealed interface / Effect Flow / 翻译与缓存相关字段（本端不支持，见 PORTING.md）。
 *
 * 设置字段来自上游 MangaReaderSettings（Contract.kt:121-180），只保留本端渲染实际读取的项；
 * 未保留的项（menuTopBarLiquidGlass / clickActions / previousChapterPrefetchCount 等）在 PORTING.md
 * 的「未移植字段」里列明，不做假开关。
 */
import { MangaSettings } from '../../../help/config/settings/MangaSettings';
import { MangaDoublePageMode, MangaPageScaleType, MangaScrollMode, MangaWidePageMode, MangaZoomStartPosition } from './config/MangaReaderConfig';
import { MangaFooterConfig } from '../../../data/model/MangaFooterConfig';

/** 页加载状态（上游 MangaPageLoadState） */
export class MangaPageLoadState {
  static readonly QUEUED: number = 0;
  static readonly LOADING: number = 1;
  static readonly READY: number = 2;
  static readonly FAILED: number = 3;
}

/**
 * 弹层（上游 MangaReaderSheet）：本端已实现五种 —— NONE / CATALOG / SETTINGS / CHAPTER_ACTIONS，
 * 加 #353 PR2 的 SOURCE_ACTIONS / CACHE_ACTIONS（上游的 SourceActions 与 CacheActions）。
 * 上游另有 ChangeSource / PageActions / ClickActions 三个，见 PORTING.md「未实现」。
 */
export class MangaReaderSheet {
  static readonly NONE: number = 0;
  static readonly CATALOG: number = 1;
  static readonly SETTINGS: number = 2;
  static readonly CHAPTER_ACTIONS: number = 3;
  static readonly SOURCE_ACTIONS: number = 4;
  static readonly CACHE_ACTIONS: number = 5;
}

/**
 * 缓存范围（上游 enum class MangaCacheSelection { CURRENT, FOLLOWING, ALL }）—— 本体在
 * MangaCacheRangePolicy.ets（与区间算法同处单一实现），本文件不再重复声明。
 */

/** 换源面板的书源行（视图项；候选本体在模型内，见 MangaReaderModel.changeSourceTo） */
export class MangaSourceChoice {
  sourceUrl: string = '';
  sourceName: string = '';
}

/** 设置分类（上游 MangaReaderSettingsCategory） */
export class MangaReaderSettingsCategory {
  static readonly READING: number = 1;
  static readonly FOOTER: number = 2;
  static readonly MENU: number = 3;
  static readonly FILTER: number = 4;
  static readonly AUTO_READ: number = 5;
}

/** 设置键（上游 MangaReaderSettingKey 的字符串化，模型按它分发写回位置） */
export class MangaReaderSettingKey {
  static readonly SCROLL_MODE: string = 'scrollMode';
  static readonly SIDE_PADDING: string = 'sidePaddingPercent';
  static readonly BACKGROUND_COLOR: string = 'backgroundColor';
  static readonly AUTO_BACKGROUND: string = 'autoBackground';
  static readonly PAGE_SCALE_TYPE: string = 'pageScaleType';
  static readonly ZOOM_START_POSITION: string = 'zoomStartPosition';
  static readonly WIDE_PAGE_MODE: string = 'widePageMode';
  static readonly DOUBLE_PAGE_MODE: string = 'doublePageMode';
  static readonly DOUBLE_PAGE_COVER_SINGLE: string = 'doublePageCoverSingle';
  static readonly DOUBLE_PAGE_INVERT: string = 'doublePageInvert';
  static readonly DOUBLE_PAGE_SHIFT: string = 'doublePageShift';
  static readonly DISABLE_SCALE: string = 'disableScale';
  static readonly DISABLE_SCROLL_ANIMATION: string = 'disableScrollAnimation';
  static readonly DISABLE_CROSS_FADE: string = 'disableCrossFade';
  static readonly DISABLE_CLICK_SCROLL: string = 'disableClickScroll';
  static readonly LONG_PRESS: string = 'longPress';
  static readonly HIDE_TITLE: string = 'hideMangaTitle';
  static readonly ENABLE_GRAY: string = 'enableGray';
  static readonly ENABLE_EINK: string = 'enableEInk';
  static readonly EINK_THRESHOLD: string = 'eInkThreshold';
  static readonly FILTER_RED: string = 'filterRed';
  static readonly FILTER_GREEN: string = 'filterGreen';
  static readonly FILTER_BLUE: string = 'filterBlue';
  static readonly FILTER_ALPHA: string = 'filterAlpha';
  static readonly FILTER_LIGHT: string = 'filterLight';
  static readonly AUTO_READ_SPEED: string = 'autoReadSpeed';
  static readonly HIDE_FOOTER: string = 'hideFooter';
  static readonly HIDE_CHAPTER_NAME: string = 'hideChapterName';
  static readonly HIDE_PAGE_NUMBER: string = 'hidePageNumber';
  static readonly HIDE_PROGRESS: string = 'hideProgress';
  static readonly VOLUME_KEY_PAGE: string = 'volumeKeyPage';
}

/** 阅读器设置快照（上游 MangaReaderSettings 的可渲染子集） */
export class MangaReaderSettings {
  scrollMode: number = MangaScrollMode.WEBTOON;
  sidePaddingPercent: number = 0;
  /** 背景色 ARGB（0xFF000000 黑） */
  backgroundColor: number = 0xFF000000;
  autoBackground: boolean = false;
  pageScaleType: number = MangaPageScaleType.FIT_SCREEN;
  zoomStartPosition: number = MangaZoomStartPosition.AUTOMATIC;
  widePageMode: number = MangaWidePageMode.NORMAL;
  doublePageMode: number = MangaDoublePageMode.OFF;
  doublePageCoverSingle: boolean = true;
  doublePageInvert: boolean = false;
  doublePageShift: boolean = false;
  disableScale: boolean = true;
  disableScrollAnimation: boolean = false;
  disableCrossFade: boolean = false;
  disableClickScroll: boolean = false;
  longPressEnabled: boolean = true;
  hideMangaTitle: boolean = false;
  enableGray: boolean = false;
  enableEInk: boolean = false;
  eInkThreshold: number = 150;
  filterRed: number = 0;
  filterGreen: number = 0;
  filterBlue: number = 0;
  filterAlpha: number = 0;
  filterLight: number = 0;
  autoReadSpeed: number = 3;
  volumeKeyPage: boolean = false;
  /** 页脚开关：上游存在 footerConfig JSON 里（MangaFooterConfig）；本端已接线，读写见 MangaReaderSettings.from 与 MangaReaderModel.persistFooterBool */
  hideFooter: boolean = false;
  hideChapterName: boolean = false;
  hidePageNumber: boolean = false;
  hideProgress: boolean = false;

  /** 上游 MangaReaderSettings 由 MangaSettings + 书籍配置合成；这里同样以全局设置为底 */
  static from(settings: MangaSettings, bookScrollMode: number | null): MangaReaderSettings {
    const s: MangaReaderSettings = new MangaReaderSettings();
    s.scrollMode = bookScrollMode === null || bookScrollMode <= 0 ? settings.scrollMode : bookScrollMode;
    s.sidePaddingPercent = 0;
    s.backgroundColor = settings.background;
    s.autoBackground = settings.autoBackground;
    s.pageScaleType = settings.pageScaleType;
    s.zoomStartPosition = settings.zoomStartPosition;
    s.widePageMode = settings.widePageMode;
    s.doublePageMode = settings.doublePageMode;
    s.doublePageCoverSingle = settings.doublePageCoverSingle;
    s.doublePageInvert = settings.doublePageInvert;
    s.doublePageShift = settings.doublePageShift;
    s.disableScale = settings.disableMangaScale;
    s.disableScrollAnimation = settings.disableMangaScrollAnimation;
    s.disableCrossFade = settings.disableMangaCrossFade;
    s.disableClickScroll = settings.disableClickScroll;
    s.longPressEnabled = settings.longClick;
    s.hideMangaTitle = settings.hideTitle;
    s.enableGray = settings.enableGray;
    s.enableEInk = settings.enableEInk;
    s.eInkThreshold = settings.eInkThreshold;
    s.autoReadSpeed = settings.autoPageSpeed;
    s.volumeKeyPage = settings.volumeKeyPage;
    // 页脚：上游 readSettings 里 GSON.fromJsonObject<MangaFooterConfig>(settings.footerConfig)（MangaReaderViewModel.kt:1429）
    const footer: MangaFooterConfig = MangaFooterConfig.fromJson(settings.footerConfig);
    s.hideFooter = footer.hideFooter;
    s.hideChapterName = footer.hideChapterName;
    s.hidePageNumber = footer.hidePageNumber;
    s.hideProgress = footer.hideProgressRatio;
    return s;
  }
}

/** 目录项（上游 BookChapter 的最小投影） */
export class MangaChapterItem {
  index: number = 0;
  title: string = '';
  url: string = '';
  isVolume: boolean = false;
}

/** 页项（上游 MangaReaderItemUi.Page 的渲染子集） */
export class MangaPageItem {
  /** 跨章唯一键：bookUrl#chapterIndex#pageIndex */
  key: string = '';
  imageUrl: string = '';
  chapterIndex: number = 0;
  chapterName: string = '';
  pageIndex: number = 0;
  pageCount: number = 0;
  loadState: number = MangaPageLoadState.QUEUED;
  /** 下载进度 0..100；-1 = 未知（服务端没给 Content-Length） */
  progress: number = -1;
  errorMessage: string = '';
}

/** 章边界提示项（上游 ChapterEdge / ChapterTransition 的合并简化） */
export class MangaChapterEdge {
  kind: number = 0;
  text: string = '';
  chapterIndex: number = 0;
}

export class MangaReaderUiState {
  bookUrl: string = '';
  bookName: string = '';
  bookAuthor: string = '';
  sourceName: string = '';
  chapterName: string = '';
  chapterUrl: string = '';
  chapterIndex: number = 0;
  chapterCount: number = 0;
  pages: MangaPageItem[] = [];
  currentPage: number = 0;
  menuVisible: boolean = false;
  activeSheet: number = MangaReaderSheet.NONE;
  settingsCategory: number = MangaReaderSettingsCategory.READING;
  settings: MangaReaderSettings = new MangaReaderSettings();
  loading: boolean = true;
  chapterLoading: boolean = false;
  errorMessage: string = '';
  inBookshelf: boolean = true;
  autoReadEnabled: boolean = false;
  colorFilter: string = '';
  /** #353 PR2：换源面板状态（书源行 / 载入中 / 提示） */
  sourceChoices: MangaSourceChoice[] = [];
  changeSourceLoading: boolean = false;
  changeSourceMessage: string = '';
}

/** 页数组 → 每页 key（上游 item.key 口径） */
export function mangaPageKey(bookUrl: string, chapterIndex: number, pageIndex: number): string {
  return bookUrl + '#' + chapterIndex.toString() + '#' + pageIndex.toString();
}
