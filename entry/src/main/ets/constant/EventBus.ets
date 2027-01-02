/**
 * 事件名常量（逻辑层 1:1）。上游：app/src/main/java/io/legado/app/constant/EventBus.kt（44 行，37 个 const val），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。名与值逐字照抄（含不是常量名大驼峰的取值，如
 * UP_BOOKSHELF = "upBookToc"、TTS_PROGRESS = "ttsStart"）。
 *
 * 上游是 `object EventBus` + 37 个 String 常量；ArkTS 无 object 单例常量语义，按本仓 constant/* 惯例
 * 落成类 + static readonly（见 constant/BookSourceType.ets）。
 *
 * 单源约定：本文件是 37 个事件名的唯一常量源。utils/AppEventBus.ets 保留 `APP_EVENT_*` 兼容别名
 * 并重导出（既有消费方 bridge/BusSubscriptions.ets 等不改 import），不再在别处写字面量。
 * 事件总线的 ArkTS 替身仍是 utils/AppEventBus.ets（同步投递，见 docs/known-deviations.md 产品树 C 类），
 * 本文件只承载常量表，不承载投递语义。
 */

/**
 * 本端事件总线（utils/AppEventBus.ets）实际投递的 14 类事件名。上游事件名均为 String；这里收窄成
 * 字面量联合只是本端给总线 payload 的 type 字段做类型约束，取值与 EventBus.kt 逐字一致。
 * 含 EventBus.kt:7 的 ALOUD_STATE 一类到 :19 的 NOTIFY_MAIN，以及 :27 的 SOURCE_CHANGED。
 */
export type AppEventType =
  | 'aloud_state'
  | 'ttsStart'
  | 'audioDs'
  | 'readAloudDs'
  | 'batteryChanged'
  | 'timeChanged'
  | 'audioSubTitle'
  | 'audioState'
  | 'audioProgress'
  | 'audioBufferProgress'
  | 'audioSize'
  | 'audioSpeed'
  | 'notifyMain'
  | 'sourceChanged';

export class EventBus {
  /** 媒体键（上游 EventBus.MEDIA_BUTTON） */
  static readonly MEDIA_BUTTON: string = 'mediaButton';
  /** 更新书架目录（上游 EventBus.UP_BOOKSHELF，值不是常量名） */
  static readonly UP_BOOKSHELF: string = 'upBookToc';
  /** 书架刷新（上游 EventBus.BOOKSHELF_REFRESH） */
  static readonly BOOKSHELF_REFRESH: string = 'bookshelfRefresh';
  /** 朗读状态（上游 EventBus.ALOUD_STATE；payload 是 Status 常量） */
  static readonly ALOUD_STATE: AppEventType = 'aloud_state';
  /** TTS 进度（上游 EventBus.TTS_PROGRESS，值不是常量名） */
  static readonly TTS_PROGRESS: AppEventType = 'ttsStart';
  /** 听书定时（上游 EventBus.AUDIO_DS） */
  static readonly AUDIO_DS: AppEventType = 'audioDs';
  /** 朗读定时（上游 EventBus.READ_ALOUD_DS） */
  static readonly READ_ALOUD_DS: AppEventType = 'readAloudDs';
  /** 电量变化（上游 EventBus.BATTERY_CHANGED） */
  static readonly BATTERY_CHANGED: AppEventType = 'batteryChanged';
  /** 时间变化（上游 EventBus.TIME_CHANGED） */
  static readonly TIME_CHANGED: AppEventType = 'timeChanged';
  /** 听书字幕标题（上游 EventBus.AUDIO_SUB_TITLE） */
  static readonly AUDIO_SUB_TITLE: AppEventType = 'audioSubTitle';
  /** 听书状态（上游 EventBus.AUDIO_STATE） */
  static readonly AUDIO_STATE: AppEventType = 'audioState';
  /** 听书进度（上游 EventBus.AUDIO_PROGRESS） */
  static readonly AUDIO_PROGRESS: AppEventType = 'audioProgress';
  /** 听书缓冲进度（上游 EventBus.AUDIO_BUFFER_PROGRESS） */
  static readonly AUDIO_BUFFER_PROGRESS: AppEventType = 'audioBufferProgress';
  /** 听书总时长（上游 EventBus.AUDIO_SIZE） */
  static readonly AUDIO_SIZE: AppEventType = 'audioSize';
  /** 听书倍速（上游 EventBus.AUDIO_SPEED） */
  static readonly AUDIO_SPEED: AppEventType = 'audioSpeed';
  /** 通知主界面（上游 EventBus.NOTIFY_MAIN） */
  static readonly NOTIFY_MAIN: AppEventType = 'notifyMain';
  /** 内置 Web 服务（上游 EventBus.WEB_SERVICE） */
  static readonly WEB_SERVICE: string = 'webService';
  /** 更新下载（上游 EventBus.UP_DOWNLOAD） */
  static readonly UP_DOWNLOAD: string = 'upDownload';
  /** 更新下载状态（上游 EventBus.UP_DOWNLOAD_STATE） */
  static readonly UP_DOWNLOAD_STATE: string = 'upDownloadState';
  /** 保存正文（上游 EventBus.SAVE_CONTENT） */
  static readonly SAVE_CONTENT: string = 'saveContent';
  /** 校验书源（上游 EventBus.CHECK_SOURCE） */
  static readonly CHECK_SOURCE: string = 'checkSource';
  /** 书源校验完成（上游 EventBus.CHECK_SOURCE_DONE） */
  static readonly CHECK_SOURCE_DONE: string = 'checkSourceDone';
  /** 提示颜色（上游 EventBus.TIP_COLOR） */
  static readonly TIP_COLOR: string = 'tipColor';
  /** 换源完成（上游 EventBus.SOURCE_CHANGED；payload 是书 URL） */
  static readonly SOURCE_CHANGED: AppEventType = 'sourceChanged';
  /** 搜索结果（上游 EventBus.SEARCH_RESULT） */
  static readonly SEARCH_RESULT: string = 'searchResult';
  /** 更新阅读操作栏（上游 EventBus.UPDATE_READ_ACTION_BAR） */
  static readonly UPDATE_READ_ACTION_BAR: string = 'updateReadActionBar';
  /** 更新进度条（上游 EventBus.UP_SEEK_BAR） */
  static readonly UP_SEEK_BAR: string = 'upSeekBar';
  /** 朗读播放（上游 EventBus.READ_ALOUD_PLAY） */
  static readonly READ_ALOUD_PLAY: string = 'readAloudPlay';
  /** 导出书籍（上游 EventBus.EXPORT_BOOK） */
  static readonly EXPORT_BOOK: string = 'exportBook';
  /** 更新漫画配置（上游 EventBus.UP_MANGA_CONFIG） */
  static readonly UP_MANGA_CONFIG: string = 'upMangaConfig';
  /** 播放模式变化（上游 EventBus.PLAY_MODE_CHANGED） */
  static readonly PLAY_MODE_CHANGED: string = 'playModeChanged';
  /** 刷新书籍信息（上游 EventBus.REFRESH_BOOK_INFO） */
  static readonly REFRESH_BOOK_INFO: string = 'refreshBookInfo';
  /** 刷新目录（上游 EventBus.REFRESH_BOOK_TOC） */
  static readonly REFRESH_BOOK_TOC: string = 'refreshBookToc';
  /** 刷新正文（上游 EventBus.REFRESH_BOOK_CONTENT） */
  static readonly REFRESH_BOOK_CONTENT: string = 'refreshBookContent';
  /** 更新目录（上游 EventBus.UP_TOC） */
  static readonly UP_TOC: string = 'upToc';
  /** 更新全部目录（上游 EventBus.UP_ALL_BOOK_TOC） */
  static readonly UP_ALL_BOOK_TOC: string = 'upAllBookToc';
  /** 局域网请求被本地网络保护拦下，宿主应申请本地网络权限（上游 EventBus.LOCAL_NETWORK_PERMISSION_REQUIRED） */
  static readonly LOCAL_NETWORK_PERMISSION_REQUIRED: string = 'localNetworkPermissionRequired';
}
