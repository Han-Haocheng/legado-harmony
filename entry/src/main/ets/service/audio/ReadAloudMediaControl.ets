import { ReadAloudSettings } from '../../help/config/settings/ReadAloudSettings';

/**
 * 朗读的媒体键 / 锁屏键决策（纯函数，上游 receiver/MediaButtonReceiver.kt:42-118 的等价物）。
 *
 * 上游对照（judge 的三条偏好消费者，逐条给上游行号）：
 *   - mediaButtonPerNext（PreferKey.kt:385）：
 *     MediaButtonReceiver.kt:53-59/:61-67 决定「上一/下一」是章级还是段级；
 *     BaseReadAloudService.kt:1473-1487（媒体会话回调）、:1524-1526（设置变更重推通知）、
 *     :1703-1715（通知按钮标签与动作）同判据。
 *   - readAloudByMediaButton（PreferKey.kt:226）：
 *     MediaButtonReceiver.kt:96-98 —— 朗读未在跑、没有活跃阅读页时，媒体键不启动朗读。
 *   - mediaButtonOnExit（PreferKey.kt:146）：
 *     MediaButtonReceiver.kt:103-104 —— 朗读未在跑且没有活跃阅读页时，
 *     只有该键为 true 才继续启动朗读。
 *
 * 平台替身（登记见 docs/known-deviations.md「朗读后台通知/锁屏键」节）：
 *   上游用 KeyEvent.KEYCODE_*（Android keycode 13/12/10/11）；AVSession 的
 *   handleKeyEvent 给的是 KeyCode.KEYCODE_MEDIA_*（13/12/10/11 数值一致，见
 *   @ohos.multimodalInput.keyCode.d.ts:74-98），按键值可直接对齐。
 *   上游还有 AudioPlay（听书）分支（MediaButtonReceiver.kt:88-94），本端听书服务
 *   AudioPlayService 已移植但未接媒体键，故决策只做「存在则退回听书」，不驱动它。
 */

/** AVSession handleKeyEvent 的按键值（src/main 侧读到 event.keyCode 后归一到这里）。 */
export enum ReadAloudMediaKey {
  /** KeyCode.KEYCODE_MEDIA_PLAY_PAUSE = 10 / KEYCODE_MEDIA_PLAY = 2085 / KEYCODE_MEDIA_PAUSE */
  PLAY_PAUSE = 'PLAY_PAUSE',
  /** KEYCODE_MEDIA_STOP = 11 */
  STOP = 'STOP',
  /** KEYCODE_MEDIA_NEXT = 12 */
  NEXT = 'NEXT',
  /** KEYCODE_MEDIA_PREVIOUS = 13 */
  PREVIOUS = 'PREVIOUS',
  /** 其余按键（上游 else -> readAloud(context)） */
  OTHER = 'OTHER',
}

/** 上游 IntentAction 的朗读侧子集 + 判定用标记动作。 */
export enum ReadAloudMediaAction {
  PLAY = 'PLAY',
  PAUSE = 'PAUSE',
  RESUME = 'RESUME',
  NEXT_PARAGRAPH = 'NEXT_PARAGRAPH',
  PREVIOUS_PARAGRAPH = 'PREVIOUS_PARAGRAPH',
  NEXT_CHAPTER = 'NEXT_CHAPTER',
  PREVIOUS_CHAPTER = 'PREVIOUS_CHAPTER',
  STOP = 'STOP',
  START_READ_ALOUD = 'START_READ_ALOUD',
  /** 朗读未在跑、听书在跑：上游转交 AudioPlay，本端没有消费者，按「不动」处理。 */
  DELEGATE_AUDIO_PLAY = 'DELEGATE_AUDIO_PLAY',
  /** 播放暂停键落入上游 when 状态机（readAloud(context)）的标记，由 decide 展开。 */
  OTHER_KEY_BRANCH = 'OTHER_KEY_BRANCH',
  NONE = 'NONE',
}

/**
 * 决策输入（上游从 context prefs + 单例状态现取的那几项）。
 * settings 直接吃 ReadAloudSettings，消费点就是它的三个媒体键/退出字段。
 */
export class ReadAloudMediaButtonInput {
  key: string = ReadAloudMediaKey.OTHER;
  /** 上游 BaseReadAloudService.isRun */
  readAloudRunning: boolean = false;
  /** 上游 BaseReadAloudService.isPlay() */
  readAloudPlaying: boolean = false;
  /** 上游 AudioPlayService.isRun */
  audioPlayRunning: boolean = false;
  /** 上游 MainActivity.hasActiveReadBookRoute（本端由调用方注入） */
  hasActiveReadRoute: boolean = false;
  settings: ReadAloudSettings = new ReadAloudSettings();
}

/** 上游 MediaButtonReceiver.handleIntent 的按键分支（:52-70）；业务键之外返回 OTHER_KEY_BRANCH。 */
export function mediaKeyToAction(key: string, mediaButtonPerNext: boolean): string {
  if (key === ReadAloudMediaKey.NEXT) {
    return mediaButtonPerNext ? ReadAloudMediaAction.NEXT_CHAPTER
      : ReadAloudMediaAction.NEXT_PARAGRAPH;
  }
  if (key === ReadAloudMediaKey.PREVIOUS) {
    return mediaButtonPerNext ? ReadAloudMediaAction.PREVIOUS_CHAPTER
      : ReadAloudMediaAction.PREVIOUS_PARAGRAPH;
  }
  if (key === ReadAloudMediaKey.STOP) {
    return ReadAloudMediaAction.STOP;
  }
  // 上游 else 分支（含播放暂停键与未知键）统一走 readAloud(context)。
  return ReadAloudMediaAction.OTHER_KEY_BRANCH;
}

/**
 * 上游 MediaButtonReceiver.readAloud（:76-118）的状态机，返回本端要执行的动作。
 *
 * 逐支搬运：
 *   1. BaseReadAloudService.isRun -> isPlay() ? pause : resume（:78-86）；
 *   2. AudioPlayService.isRun -> 上游转交 AudioPlay（:88-94），本端标记 DELEGATE_AUDIO_PLAY；
 *   3. !readAloudByMediaButton -> NONE（:96-98）；
 *   4. hasActiveReadBookRoute -> 发事件给界面（:100-101），本端返回 NONE（事件由调用方发）；
 *   5. mediaButtonOnExit -> 启动朗读（:103-115），否则 NONE。
 */
export function decideMediaButtonAction(input: ReadAloudMediaButtonInput): string {
  if (input.key === ReadAloudMediaKey.NEXT || input.key === ReadAloudMediaKey.PREVIOUS ||
    input.key === ReadAloudMediaKey.STOP) {
    return mediaKeyToAction(input.key, input.settings.mediaButtonPerNext);
  }
  if (input.readAloudRunning) {
    return input.readAloudPlaying ? ReadAloudMediaAction.PAUSE : ReadAloudMediaAction.RESUME;
  }
  if (input.audioPlayRunning) {
    return ReadAloudMediaAction.DELEGATE_AUDIO_PLAY;
  }
  if (!input.settings.readAloudByMediaButton) {
    return ReadAloudMediaAction.NONE;
  }
  if (input.hasActiveReadRoute) {
    return ReadAloudMediaAction.NONE;
  }
  if (input.settings.mediaButtonOnExit) {
    return ReadAloudMediaAction.START_READ_ALOUD;
  }
  return ReadAloudMediaAction.NONE;
}

/**
 * 播控中心指令到动作的直译（上游 BaseReadAloudService.kt:1464-1506 的 MediaSessionCompat
 * Callback：onPlay/onPause/onSkipToNext/onSkipToPrevious/onStop）。
 * 「上一/下一」与 handleKeyEvent 同判据（:1473-1487 也用 mediaButtonPerNext），
 * 所以这里交给调用方再按偏好细分。
 */
export function sessionCommandAction(command: string): string {
  if (command === 'play') {
    return ReadAloudMediaAction.PLAY;
  }
  if (command === 'pause') {
    return ReadAloudMediaAction.PAUSE;
  }
  if (command === 'stop') {
    return ReadAloudMediaAction.STOP;
  }
  if (command === 'playNext') {
    return ReadAloudMediaAction.NEXT_PARAGRAPH;
  }
  if (command === 'playPrevious') {
    return ReadAloudMediaAction.PREVIOUS_PARAGRAPH;
  }
  return ReadAloudMediaAction.NONE;
}

/** 通知栏条目文案（上游 :1628-1637 createNotification 的 nTitle 语义）。 */
export function notificationTitle(paused: boolean, timeMinute: number, bookName: string): string {
  let prefix: string = '朗读';
  if (paused) {
    prefix = '朗读已暂停';
  } else if (timeMinute > 0) {
    prefix = '定时朗读 ' + timeMinute + ' 分钟';
  }
  return prefix + ': ' + bookName;
}
