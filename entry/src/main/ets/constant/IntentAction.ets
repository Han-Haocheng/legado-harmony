/**
 * 服务 / 播放器 Intent action 字符串常量（逻辑层 1:1）。上游：app/src/main/java/io/legado/app/constant/IntentAction.kt
 * （43 行，28 个 const val），pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游是 `object IntentAction` + 28 个 String 常量（常量名 == 值，@Suppress("ConstPropertyName") 允许小写常量名）；
 * ArkTS 按本仓 constant/* 惯例落成类 + static readonly，成员名与值逐字照抄。
 * 上游注释里的语义说明一并保留在对应成员上。
 */
export class IntentAction {
  /** 开始（上游 IntentAction.start） */
  static readonly start: string = 'start';
  /** 播放（上游 IntentAction.play） */
  static readonly play: string = 'play';
  /** 从头播放新章节（上游 IntentAction.playNew） */
  static readonly playNew: string = 'playNew';
  /** 停止（上游 IntentAction.stop） */
  static readonly stop: string = 'stop';
  /** 继续（上游 IntentAction.resume） */
  static readonly resume: string = 'resume';
  /** 仅清除全局暂停并继续调度，不解冻各书已单章暂停的章节（上游 IntentAction.continueDownload） */
  static readonly continueDownload: string = 'continueDownload';
  /** 暂停（上游 IntentAction.pause） */
  static readonly pause: string = 'pause';
  /** 增加定时（上游 IntentAction.addTimer） */
  static readonly addTimer: string = 'addTimer';
  /** 设置定时（上游 IntentAction.setTimer） */
  static readonly setTimer: string = 'setTimer';
  /** 章节定时剩余章数（不是分钟）；翻页/换章都不应清除它（上游 IntentAction.setTimerChapters） */
  static readonly setTimerChapters: string = 'setTimerChapters';
  /** 上一段（上游 IntentAction.prevParagraph） */
  static readonly prevParagraph: string = 'prevParagraph';
  /** 下一段（上游 IntentAction.nextParagraph） */
  static readonly nextParagraph: string = 'nextParagraph';
  /** 提高 TTS 语速（上游 IntentAction.upTtsSpeechRate） */
  static readonly upTtsSpeechRate: string = 'upTtsSpeechRate';
  /** 同步朗读布局（上游 IntentAction.syncReadAloudLayout） */
  static readonly syncReadAloudLayout: string = 'syncReadAloudLayout';
  /** 多角色分配变了：按当前朗读位置重新准备本章队列，正在听的那句不重写、之后的句子换新音色（上游 IntentAction.refreshReadAloudCast） */
  static readonly refreshReadAloudCast: string = 'refreshReadAloudCast';
  /** 更新 TTS 进度（上游 IntentAction.upTtsProgress） */
  static readonly upTtsProgress: string = 'upTtsProgress';
  /** 调整进度（上游 IntentAction.adjustProgress） */
  static readonly adjustProgress: string = 'adjustProgress';
  /** 调整语速（上游 IntentAction.adjustSpeed） */
  static readonly adjustSpeed: string = 'adjustSpeed';
  /** 调整增益（上游 IntentAction.adjustGain） */
  static readonly adjustGain: string = 'adjustGain';
  /** 上一章/上一项（上游 IntentAction.prev） */
  static readonly prev: string = 'prev';
  /** 下一章/下一项（上游 IntentAction.next） */
  static readonly next: string = 'next';
  /** 移动到指定位置（上游 IntentAction.moveTo） */
  static readonly moveTo: string = 'moveTo';
  /** 初始化（上游 IntentAction.init） */
  static readonly init: string = 'init';
  /** 移除（上游 IntentAction.remove） */
  static readonly remove: string = 'remove';
  /** 停止播放（上游 IntentAction.stopPlay） */
  static readonly stopPlay: string = 'stopPlay';
  /** 听书音频下载：把指定章节区间的朗读音频合成到下载区，之后朗读直接播本地文件（上游 IntentAction.downloadReadAloudAudio） */
  static readonly downloadReadAloudAudio: string = 'downloadReadAloudAudio';
  /** 取消正在跑的听书音频下载（上游 IntentAction.cancelDownloadReadAloudAudio） */
  static readonly cancelDownloadReadAloudAudio: string = 'cancelDownloadReadAloudAudio';
  /** 视频悬浮小窗：显示/隐藏切换（上游 IntentAction.toggleVideoFloating） */
  static readonly toggleVideoFloating: string = 'toggleVideoFloating';
}
