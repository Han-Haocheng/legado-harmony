/**
 * 通知 ID 统一分配（逻辑层 1:1）。上游：app/src/main/java/io/legado/app/constant/NotificationId.kt
 * （22 行，11 个 const val），pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游 `object NotificationId` + 11 个 Int 常量；通知 ID 不能重复，统一在这里规划。
 * ArkTS 按本仓 constant/* 惯例落成类 + static readonly，成员名与值逐字照抄。
 */
export class NotificationId {
  /** 朗读服务（上游 NotificationId.ReadAloudService = 101） */
  static readonly ReadAloudService: number = 101;
  /** 听书播放服务（上游 NotificationId.AudioPlayService = 102） */
  static readonly AudioPlayService: number = 102;
  /** 缓存书服务（上游 NotificationId.CacheBookService = 103） */
  static readonly CacheBookService: number = 103;
  /** 导出书服务（上游 NotificationId.ExportBookService = 104） */
  static readonly ExportBookService: number = 104;
  /** Web 服务（上游 NotificationId.WebService = 105） */
  static readonly WebService: number = 105;
  /** 下载服务（上游 NotificationId.DownloadService = 106） */
  static readonly DownloadService: number = 106;
  /** 书源校验服务（上游 NotificationId.BookSourceCheckService = 107） */
  static readonly BookSourceCheckService: number = 107;
  /** 听书音频下载：章节 + 句子两条进度都发在这条通知上（上游 NotificationId.ReadAloudAudioDownload = 108） */
  static readonly ReadAloudAudioDownload: number = 108;
  /** 视频播放服务（上游 NotificationId.VideoPlayService = 109） */
  static readonly VideoPlayService: number = 109;
  /** 下载（上游 NotificationId.Download = 10000） */
  static readonly Download: number = 10000;
  /** 导出书（上游 NotificationId.ExportBook = 201） */
  static readonly ExportBook: number = 201;
}
