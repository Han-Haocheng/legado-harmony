/**
 * 主界面路由键。上游：ui/main/MainNavKey.kt
 *
 * 上游用 @Serializable sealed interface MainRoute : NavKey，Navigation 3 按类型寻址；
 * ArkTS 的 Navigation 按「路由名 + 参数对象」寻址，因此这里：
 *   - ROUTE_* 常量承载上游 MainRouteConst 的字符串（值逐字照抄）
 *   - *Param 类承载上游各 MainRouteXxx data class 的字段（字段名、默认值照抄）
 *   - 上游没有字符串常量的路由（Navigation 3 只用类型寻址），按 MainRouteConst
 *     的命名风格补，并在常量上方注明「上游无字符串常量」
 */

/** 上游 MainRouteConst.ROUTE_MAIN */
export const ROUTE_MAIN: string = 'main';
/** 上游 MainRouteConst.ROUTE_SOURCE_LOGIN */
export const ROUTE_SOURCE_LOGIN: string = 'source/login';
/** 上游 MainRouteConst.ROUTE_WEB_VIEW */
export const ROUTE_WEB_VIEW: string = 'web/view';
/** 上游 MainRouteConst.ROUTE_BOOK_SOURCE_MANAGE */
export const ROUTE_BOOK_SOURCE_MANAGE: string = 'source/book/manage';
/** 上游 MainRouteConst.ROUTE_BOOK_SOURCE_EDIT */
export const ROUTE_BOOK_SOURCE_EDIT: string = 'source/book/edit';
/** 上游 MainRouteConst.ROUTE_RSS_SOURCE_MANAGE */
export const ROUTE_RSS_SOURCE_MANAGE: string = 'source/rss/manage';
/** 上游 MainRouteConst.ROUTE_RSS_SOURCE_EDIT */
export const ROUTE_RSS_SOURCE_EDIT: string = 'source/rss/edit';
/** 上游 MainRouteConst.ROUTE_BOOK_SOURCE_DEBUG */
export const ROUTE_BOOK_SOURCE_DEBUG: string = 'source/book/debug';
/** 上游 MainRouteConst.ROUTE_SETTINGS */
export const ROUTE_SETTINGS: string = 'settings';
/** 上游 MainRouteConst.ROUTE_SETTINGS_OTHER */
export const ROUTE_SETTINGS_OTHER: string = 'settings/other';
/** 上游 MainRouteConst.ROUTE_SETTINGS_READ */
export const ROUTE_SETTINGS_READ: string = 'settings/read';
/** 上游 MainRouteConst.ROUTE_SETTINGS_THEME */
export const ROUTE_SETTINGS_THEME: string = 'settings/theme';
/** 上游 MainRouteConst.ROUTE_SETTINGS_BACKUP */
export const ROUTE_SETTINGS_BACKUP: string = 'settings/backup';
/** 上游 MainRouteConst.ROUTE_IMPORT_LOCAL */
export const ROUTE_IMPORT_LOCAL: string = 'import/local';
/** 上游 MainRouteConst.ROUTE_IMPORT_REMOTE */
export const ROUTE_IMPORT_REMOTE: string = 'import/remote';
/** 上游 MainRouteConst.ROUTE_CACHE */
export const ROUTE_CACHE: string = 'cache';
/** 上游 MainRouteConst.ROUTE_BOOK_CACHE_MANAGE */
export const ROUTE_BOOK_CACHE_MANAGE: string = 'book/cache/manage';
/** 上游 MainRouteConst.ROUTE_READ_BOOK */
export const ROUTE_READ_BOOK: string = 'book/read';
/** 上游 MainRouteConst.ROUTE_READ_MANGA（值逐字照抄 MainNavKey.kt:403） */
export const ROUTE_READ_MANGA: string = 'book/read/manga';
/**
 * 目录页。上游是 typed route MainRouteToc(bookUrl, initialPage)（Navigation 3 用数据类，
 * 没有字符串常量）；本端导航栈用字符串键，按既有命名惯例补一个。
 */
export const ROUTE_TOC: string = 'book/toc';
/** 朗读播放器。上游 MainRouteReadAloudPlayer（data object） */
export const ROUTE_READ_ALOUD: string = 'book/readaloud';

/**
 * 听书播放（上游无路由常量：由 MainNavGraph.kt:2031-2131 的 AudioPlayerMorphOverlay 形变 overlay 驱动；
 * 本端用 NavDestination 承载，属导航形态差异，见 ui/book/audio/PORTING.md）
 */
export const ROUTE_AUDIO_PLAY: string = 'book/audio/play';

/** 听书播放入参 */
export class AudioPlayParam {
  bookUrl: string = '';
}
/** 书籍管理（上游 MainRouteBookshelfManage 的等价物；上游是书架页内的选择态，本端独立成页） */
export const ROUTE_BOOK_MANAGE: string = 'book/manage';
/** 书籍知识/人物/事件。上游 MainRouteBookKnowledge */
export const ROUTE_BOOK_KNOWLEDGE: string = 'book/knowledge';
/** 朗读-角色列表。上游 cast 子页 */
export const ROUTE_CAST_ROLES: string = 'book/readaloud/cast/roles';
/** 朗读-音色池 */
export const ROUTE_CAST_VOICES: string = 'book/readaloud/cast/voices';
/** 朗读-正则角色规则 */
export const ROUTE_CAST_REGEX: string = 'book/readaloud/cast/regex';

/** 多角色识别（上游 MultiRoleRecognitionScreen.kt：本端新建的路由，上游是 cast 子页） */
export const ROUTE_CAST_RECOGNITION: string = 'book/readaloud/cast/recognition';
/** 朗读-变声器与 BGM */
export const ROUTE_CAST_EFFECTS: string = 'book/readaloud/cast/effects';
/**
 * 朗读-胶囊设置。上游 ui/book/readaloud/cast/CastCapsuleStyleScreen.kt（775 行）+ MainNavKey.kt:351
 * data object MainRouteCastCapsuleStyle；入口是朗读规则 hub 的「胶囊外观」一项（aloud.capsule_style_title）。
 */
export const ROUTE_CAST_CAPSULE_STYLE: string = 'book/readaloud/cast/capsule_style';
/** 上游 book/readaloud/cache/TtsCacheScreen.kt：朗读音频缓存与日志（本端缓存面未就绪，页内如实标注） */
export const ROUTE_TTS_CACHE: string = 'book/readaloud/cache';
/** 云端 TTS 引擎 */
export const ROUTE_CLOUD_TTS: string = 'book/readaloud/cloudtts';
/** 上游 MainRouteConst.ROUTE_SEARCH */
export const ROUTE_SEARCH: string = 'search';
/** 上游 MainRouteConst.ROUTE_SEARCH_CONTENT */
export const ROUTE_SEARCH_CONTENT: string = 'book/searchContent';
/** 上游 MainRouteConst.ROUTE_BOOK_INFO */
export const ROUTE_BOOK_INFO: string = 'book/info';
/** 上游 MainRouteBookInfoEdit（ui/book/info/edit/BookInfoEditScreen.kt） */
export const ROUTE_BOOK_INFO_EDIT: string = 'book/info/edit';
/** 上游 MainRouteCacheMaintenance（ui/book/cache/manage/CacheMaintenanceScreen.kt） */
export const ROUTE_CACHE_MAINTENANCE: string = 'book/cache/maintenance';
/** 上游 MainRouteConst.ROUTE_EXPLORE_SHOW */
export const ROUTE_EXPLORE_SHOW: string = 'explore/show';
/** 上游 MainRouteConst.ROUTE_READ_RECORD */
export const ROUTE_READ_RECORD: string = 'read_record';
/** 上游 MainRouteConst.ROUTE_ABOUT */
export const ROUTE_ABOUT: string = 'about';
/** 上游 MainRouteConst.RULE_SUB（ui/rss/subscription/RuleSubScreen.kt） */
export const ROUTE_RULE_SUB: string = 'rss/subscription';
/** 上游 MainRouteConst.RSS_SOURCE_DEBUG（ui/rss/source/debug/RssSourceDebugScreen.kt） */
export const ROUTE_RSS_SOURCE_DEBUG: string = 'rss/source/debug';
/** 上游 CrashReportActivity（ui/about/CrashReportScreen.kt）：本端无 CrashHandler，改为关于页手动入口 */
export const ROUTE_CRASH_REPORT: string = 'about/crashReport';

/** 上游 MainRouteReplaceRules，MainRouteConst 里没有对应字符串，按同风格补 */
export const ROUTE_REPLACE_RULES: string = 'replace/rules';
/** 上游 MainRouteReplaceEdit，MainRouteConst 里没有对应字符串，按同风格补 */
export const ROUTE_REPLACE_EDIT: string = 'replace/edit';
/** 上游 MainRouteTxtTocRule，MainRouteConst 里没有对应字符串，按同风格补 */
export const ROUTE_TXT_TOC_RULE: string = 'txt/toc/rule';
/** 上游 MainRouteTxtTocRulePreview（ui/book/toc/rule/preview/TxtTocRulePreviewScreen.kt） */
export const ROUTE_TXT_TOC_RULE_PREVIEW: string = 'txt/toc/rule/preview';
/** 上游 MainRouteDictRule，MainRouteConst 里没有对应字符串，按同风格补 */
export const ROUTE_DICT_RULE: string = 'dict/rule';
/** 上游 MainRouteHighlightTagRule，MainRouteConst 里没有对应字符串，按同风格补 */
export const ROUTE_HIGHLIGHT_TAG_RULE: string = 'highlight/tag/rule';
/** 上游 MainRouteAllBookmark，MainRouteConst 里没有对应字符串，按同风格补 */
export const ROUTE_ALL_BOOKMARK: string = 'bookmark';
/** 上游 MainRouteAiChat，MainRouteConst 里没有对应字符串，按同风格补 */
export const ROUTE_AI_CHAT: string = 'ai/chat';
/** 上游 MainRouteFileManage（文件管理走独立 Activity），按同风格补 */
export const ROUTE_FILE_MANAGE: string = 'file/manage';

/**
 * 鸿蒙侧独有：书架内搜索。
 *
 * 上游没有这条路由 —— BookshelfScreen 顶栏里内嵌 SearchBar（见
 * BookshelfScreen.kt:1389），搜索是书架页自己的一层 UI，不进导航栈。
 * 本移植的书架是 view/BookshelfView.ets（003 波次遗留的 View 层，现在允许小改，
 * 见 2026-11-21 agent-4 的「书架管理」入口），它的
 * 「搜索书架」是一个回调，没有内嵌搜索层，只能先做成独立路由；
 * 等 BookshelfView 归位到 ui/main/bookshelf/ 后应合并回内嵌搜索。
 */
export const ROUTE_SHELF_SEARCH: string = 'search/shelf';

/** 上游 MainRouteBookInfo 的字段 */
export class BookInfoParam {
  name: string = '';
  author: string = '';
  bookUrl: string = '';
  origin: string = '';
  coverPath: string = '';
  sharedCoverKey: string = '';
  openRequestId: number = 0;
}

/** 上游 MainRouteReadBook 的字段 */
/** 书籍管理：进入时的分组（-1 = 全部；0 = 未分组） */
export class BookManageParam {
  groupId: number = -1;
}

/** 知识页：所属书籍 */
export class BookKnowledgeParam {
  bookUrl: string = '';
}

/** 朗读子页共用参数：cast 页需要 bookUrl，效果页还要 chapterIndex */
/** 上游 ui/browser/WebViewRouteScreen.kt 的入参 */
/** 视频播放（上游 MainNavGraph.kt:1247 的 VideoPlayerScreen；本 pin 无 ROUTE_READ_VIDEO 常量，值按本仓命名） */
export const ROUTE_READ_VIDEO: string = 'book/read/video';

/** 视频播放入参 */
export class VideoPlayerParam {
  bookUrl: string = '';
}

/** 上游 TtsCacheScreen 无入参；本端路由要求 param 非空，给一个空壳 */
export class TtsCacheParam {
}

/** 上游 ReplaceEditRoute.kt 的入参：ruleId > 0 为编辑，0 为新增 */
export class ReplaceEditParam {
  ruleId: number = 0;
}

export class WebViewParam {
  url: string = '';
  /** 上游来源标记（书源登录 / 正文外链等），仅用于标题回显 */
  from: string = '';
}

export class CastPageParam {
  bookUrl: string = '';
  chapterIndex: number = -1;
  /** 同一页承载多个上游入口时区分焦点：'bgm' = 背景音乐池，'effect' = 变声器（默认空 = 两段都展示） */
  focus: string = '';
}

/** 上游 MainRouteToc 的字段 */
export class TocParam {
  bookUrl: string = '';
  initialPage: number = 0;
}

/** 上游 MainRouteReadAloudPlayer 的字段（上游只有 bookUrl，另两个是本端宿主补充） */
export class ReadAloudParam {
  bookUrl: string = '';
  bookTitle: string = '';
  autoPlay: boolean = false;
}

export class ReadBookParam {
  bookUrl: string = '';
  readAloud: boolean = false;
  inBookshelf: boolean = true;
  chapterChanged: boolean = false;
  sharedCoverKey: string = '';
  /**
   * 鸿蒙侧补充（上游没有）：目录里点某一章打开阅读页时的起始章节下标。
   * 上游阅读页自己持有目录，本移植的 view/ReaderView.ets 只有 book + config 两个入参，
   * 因此由宿主先把 durChapterIndex 改到目标章节。-1 表示按库里进度打开。
   */
  chapterIndex: number = -1;
}

/** 上游 MainRouteBookSourceManage 的字段 */
export class BookSourceManageParam {
  importUrl: string = '';
}

/** 上游 MainRouteBookSourceEdit 的字段 */
export class BookSourceEditParam {
  sourceUrl: string = '';
}

/** 上游 MainRouteSearch 的字段 */
export class SearchParam {
  key: string = '';
  scopeRaw: string = '';
}

/** 上游 MainRouteExploreShow 的字段：要展开的书源（上游 ExploreShow 只带 bookSourceUrl） */
export class ExploreShowParam {
  bookSourceUrl: string = '';
}

/** 上游 MainRouteReplaceRules 的字段 */
export class ReplaceRulesParam {
  bookUrl: string = '';
}

/** 上游 MainRouteTxtTocRule 的字段 */
export class TxtTocRuleParam {
  initialRule: string = '';
  pickForBookUrl: string = '';
}

/**
 * 鸿蒙独有：组件库自检页（开发调试用，正式版应移除）。
 * 上游没有对应页面 —— 这是本移植的「一次性视觉验收」页：每个组件各实例化一次。
 * 入口只在「我的 → 关于」下面，不占主 Tab。
 */
export const ROUTE_DEBUG_WIDGET_GALLERY: string = 'debug/widget_gallery';

/** 上游 MainRouteBookInfoEdit(bookUrl)（BookInfoEditScreen 的入口参数） */
export class BookInfoEditParam {
  bookUrl: string = '';
}

/** 上游 MainRouteSearchContent(bookUrl, searchWord) */
export class SearchContentParam {
  bookUrl: string = '';
  searchWord: string = '';
}

/** 上游 MainRouteTxtTocRulePreview(bookUrl, currentTocRegex) */
export class TxtTocRulePreviewParam {
  bookUrl: string = '';
  currentTocRegex: string = '';
}

/** 上游 MainRouteCacheMaintenance（无字段，占位对象满足 navigateToRoute(param: object)） */
export class CacheMaintenanceParam {
}

/** 上游 MainRouteBookSourceDebug(sourceUrl)：空串 = 无指定源 */
export class BookSourceDebugParam {
  sourceUrl: string = '';
}

/** 上游 MainRouteRssSourceDebug(sourceUrl) */
export class RssSourceDebugParam {
  sourceUrl: string = '';
}

/** 上游 MainRouteImportBook / MainRouteImportRemoteBook（无字段） */
export class ImportBookParam {
}

export class RemoteBookParam {
}

/** 上游 MainRouteConst.RULE_SUB（无字段） */
export class RuleSubParam {
}

/** 上游 CrashReportActivity 的 errorText（本端无崩溃捕获器，只能由调用方显式传入） */
export class CrashReportParam {
  errorText: string = '';
}

/**
 * 鸿蒙独有：CMP 试点页（调试用）。
 * 一次性验证 CPF-KMP-CMP 的 Compose 组件能否在我们 HAP / API26 设备上渲染，正式版应移除。
 */
export const ROUTE_DEBUG_CMP_PILOT: string = 'debug/cmp_pilot';

/** 鸿蒙独有（见 ROUTE_SHELF_SEARCH）：书架内搜索的初始关键词 */
export class ShelfSearchParam {
  keyword: string = '';
}

/**
 * 漫画阅读页参数。上游 MainRouteReadManga（MainNavKey.kt:185-193）有 5 个字段
 * （bookUrl / inBookshelf / chapterChanged / openRequestId / sharedCoverKey），
 * 但其中 4 个是 Android Activity 的请求簿记（结果回传、重复打开判定），鸿蒙侧没有对应机制。
 *
 * 本端以已交付页面的契约为主（MangaReaderRouteScreen.ets 文件头）：
 *   MangaReaderRouteScreen({ theme, bookUrl, chapterIndex, onExit })
 * 所以这里只保留页面真正消费的两个字段；-1 = 按库内进度继续，>=0 = 指定章。
 */
export class MangaReaderParam {
  bookUrl: string = '';
  /** -1 = 从书籍进度继续（上游阅读页自己读进度，本端由参数显式给） */
  chapterIndex: number = -1;
}
