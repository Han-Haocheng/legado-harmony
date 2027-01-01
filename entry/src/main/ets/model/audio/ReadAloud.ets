import { common } from '@kit.AbilityKit';
import { Logger } from '../../utils/AppLog';
import { BaseReadAloudService, ReadAloudChapterLoader } from '../../service/audio/BaseReadAloudService';
import { TTSReadAloudService } from '../../service/audio/TTSReadAloudService';
import { HttpReadAloudService, HttpTtsSourceStore } from '../../service/audio/HttpReadAloudService';
import {
  mediaKeyFromKeyCode,
  ReadAloudBackgroundTask,
  ReadAloudMediaControlTarget,
} from '../../service/audio/ReadAloudBackgroundTask';
import {
  decideMediaButtonAction,
  mediaKeyToAction,
  notificationTitle,
  ReadAloudMediaAction,
  ReadAloudMediaButtonInput,
  ReadAloudMediaKey,
} from '../../service/audio/ReadAloudMediaControl';
import { ReadAloudSettingsAccess } from '../../help/audio/ReadAloudSettingsAccess';
import { SystemTtsEngine } from '../../help/audio/SystemTtsEngine';
import { TtsCapability } from '../../help/audio/TtsEnginePort';
import { ReadAloudSessionStore, readAloudSessionStore } from './ReadAloudSessionStore';
import { ReadAloudSessionStatus } from './ReadAloudTypes';
import { PlaybackTimer } from '../../help/config/settings/PlaybackTimer';
import {
  ReadAloudEngineSelection,
  ReadAloudVoice
} from '../../domain/model/readaloud/ReadAloudSpeechModels';


/** 一次起播请求（上游 play() 的参数 + 书籍/章节身份）。 */
export class ReadAloudPlayRequest {
  bookUrl: string = '';
  chapterIndex: number = 0;
  play: boolean = true;
  pageIndex: number = 0;
  startPos: number = 0;
  /** 章节内绝对位置；有值时优先于 pageIndex/startPos。 */
  chapterPosition: number | null = null;
}

/**
 * 朗读总入口（上游 model/ReadAloud.kt 的 ArkTS 等价物）。
 *
 * 上游是 object + Android Intent 派发到 Service；鸿蒙没有 Service 概念，这里退化成
 * 进程内单例 + 直接调用服务对象的方法。逐项对齐：
 *  - play()/playRequest()：同一本书且在跑就只切播放态，换书/停过就重开服务（上游要先
 *    stop 掉旧服务并等 isAlive 变 false，最多 2 秒）；
 *  - pause()/resume()/stop()/prevParagraph()/nextParagraph()/selectChapter()/
 *    previousChapter()/nextChapter()/upTtsSpeechRate()/setTimer()/setTimerChapters()：
 *    与上游同名同义；上游在 isRun 为 false 时直接 return，这里保持一致。
 *
 * 引擎选择（上游 getReadAloudClass()）：
 *  - ttsEngine 是 JSON 且 engineType = cloud_tts -> 云端朗读服务（本端未移植）；
 *  - ttsEngine 为空 -> 系统引擎；
 *  - ttsEngine 是数字 -> httpTTS 源（`HttpReadAloudService` 已移植：`service/audio/HttpReadAloudService.ets`
 *    296 行、已导出且已被本文件 import；本函数只做引擎判定，不查 http_tts 表）；
 *  - 其余 -> 系统引擎，engineId 取 SelectItem.value。
 * 未移植的云端引擎与仍不查库的 httpTTS 分支都不静默改语义：解析结果照记，起播时打一条明确的「退回系统引擎」日志，
 * 并在 resolveEngine() 的结果里如实返回 engineType，调用方可据此提示用户。
 */
export class ReadAloud {
  private static instance: ReadAloud | null = null;

  private service: BaseReadAloudService | null = null;
  private loader: ReadAloudChapterLoader | null = null;
  private bookUrl: string = '';
  /** HTTP TTS 源查询（数据层接线；未注入时 HTTP 引擎无法使用）。 */
  private httpStore: HttpTtsSourceStore | null = null;
  /** 合成缓存目录（context.cacheDir）。 */
  private httpCacheDir: string = '';
  /** 当前 HTTP TTS 音色（null = 源默认音色）。 */
  private httpVoice: ReadAloudVoice | null = null;
  /** 后台播放支撑（AVSession + 长时任务 + 播控中心媒体键回调）。 */
  private readonly backgroundTask: ReadAloudBackgroundTask = new ReadAloudBackgroundTask();
  /**
   * 播控中心媒体键消费者（上游 MediaSessionCompat.Callback :1464-1506 的等价物）。
   * 决策函数在 service/audio/ReadAloudMediaControl.ets，消费 mediaButtonPerNext /
   * readAloudByMediaButton / mediaButtonOnExit 三条偏好（逐条给上游行号见该文件头）。
   */
  private readonly mediaControl: ReadAloudMediaControlTarget = ReadAloud.buildMediaControl();
  /** 上游 ReadAloud.ttsEngine：当前生效的引擎设置串（书级优先，回落全局）。 */
  private engineSetting: string | null = null;
  /** 上游 getReadAloudClass() 的副产物：解析出的引擎身份。 */
  private selection: ReadAloudEngineSelection = new ReadAloudEngineSelection();
  /** 播控中心同步只挂一次。 */
  private backgroundSyncBound: boolean = false;
  /** 上游 coordinatorDefaultEngineType / Id / SpeakerId。 */
  private coordinatorEngineType: string = ReadAloudVoice.ENGINE_SYSTEM;
  private coordinatorEngineId: string = '';
  private coordinatorSpeakerId: string = '';

  /** 组装播控中心回调（ArkTS 不接受对象字面量赋接口类型，故用类 + setter）。 */
  private static buildMediaControl(): ReadAloudMediaControlTarget {
    const target = new ReadAloudMediaControlTarget();
    target.setPlay((): void => { ReadAloud.shared().onBgPlay(); });
    target.setPause((): void => { ReadAloud.shared().onBgPause(); });
    target.setStop((): void => { ReadAloud.shared().onBgStop(); });
    target.setNext((): void => { ReadAloud.shared().onBgNextMedia(); });
    target.setPrevious((): void => { ReadAloud.shared().onBgPreviousMedia(); });
    target.setMediaKey((keyCode: number): void => { ReadAloud.shared().onBgMediaKey(keyCode); });
    return target;
  }

  static shared(): ReadAloud {
    if (ReadAloud.instance === null) {
      ReadAloud.instance = new ReadAloud();
    }
    return ReadAloud.instance;
  }

  /**
   * 系统语音合成能力探测。
   *
   * 当前构建 SDK（OpenHarmony 26.0.0）不提供 TTS API，available 恒为 false，
   * reason 是完整原因；UI 应据此把「朗读」入口置灰并展示原因，而不是点下去没反应。
   */
  capability(): TtsCapability {
    return SystemTtsEngine.capability();
  }

  /**
   * 接线 HTTP TTS（P2 主路径）：源查询 + 合成缓存目录 + 音色 + 后台播放 context。
   *
   * 缺任何一项时 HTTP 引擎不会被启用（会退回系统 TTS 并记日志），不静默假跑。
   */
  configureHttpTts(store: HttpTtsSourceStore, cacheDir: string): void {
    this.httpStore = store;
    this.httpCacheDir = cacheDir;
  }

  /** 当前 HTTP TTS 音色：多角色路由未搬，本批整章一个音色。 */
  setHttpTtsVoice(voice: ReadAloudVoice | null): void {
    this.httpVoice = voice;
    const service = this.service;
    if (service instanceof HttpReadAloudService) {
      service.setVoice(voice);
    }
  }

  /** 后台播放 context（EntryAbility 启动时注入）。 */
  setBackgroundContext(context: common.UIAbilityContext): void {
    this.backgroundTask.setContext(context);
    // 顶部无状态表达式只能引用类，故媒体键消费者在这里用单例挂上（幂等）。
    this.backgroundTask.setMediaControlListener(this.mediaControl);
    this.bindBackgroundSync();
  }

  /**
   * 把会话进度/播放态推到播控中心（上游 upMediaMetadata :800-806 与
   * refreshMediaSessionPlaybackState 的等价物；挂载点对应上游 onCreate/initMediaSession）。
   */
  private bindBackgroundSync(): void {
    if (this.backgroundSyncBound) {
      return;
    }
    this.backgroundSyncBound = true;
    readAloudSessionStore.subscribe(() => {
      this.syncBackgroundNotification();
    });
  }

  /** 用会话真源刷新播控中心元数据与播放态（失败只记日志，不影响朗读）。 */
  private syncBackgroundNotification(): void {
    if (!this.backgroundTask.isActive()) {
      return;
    }
    const state = readAloudSessionStore.state;
    const playback = state.playback;
    // 书名：会话存储里只有 bookUrl（上游 bookSession.book.name 本端未带上），先按 bookUrl 展示。
    const paused: boolean = state.status === ReadAloudSessionStatus.Paused;
    const title: string = notificationTitle(paused, state.timerMinutes, this.bookUrl);
    this.backgroundTask.updateMetadata(title, playback.chapterTitle, playback.text);
    this.backgroundTask.updatePlaybackState(state.status === ReadAloudSessionStatus.Playing,
      playback.chapterPosition);
  }

  /** 后台能力状态（UI/自检用）。 */
  isBackgroundRunning(): boolean {
    return this.backgroundTask.isBackgroundRunning();
  }

  /**
   * 上游 MediaSessionCompat.Callback.onPlay -> resumeReadAloud（:1465-1467）。
   */
  onBgPlay(): void {
    this.resume();
  }

  /** 上游 onPause -> pauseReadAloud（:1469-1471）。 */
  onBgPause(): void {
    this.pause();
  }

  /** 上游 onStop -> stopReadAloudService（:1489-1491）。 */
  onBgStop(): void {
    this.stop();
  }

  /**
   * 上游 onSkipToNext（:1473-1479）：mediaButtonPerNext 决定章级还是段级。
   */
  onBgNextMedia(): void {
    const perNext: boolean = ReadAloudSettingsAccess.shared().currentSettings.mediaButtonPerNext;
    const action: string = mediaKeyToAction(ReadAloudMediaKey.NEXT, perNext);
    this.dispatchMediaAction(action);
  }

  /** 上游 onSkipToPrevious（:1481-1487）。 */
  onBgPreviousMedia(): void {
    const perNext: boolean = ReadAloudSettingsAccess.shared().currentSettings.mediaButtonPerNext;
    const action: string = mediaKeyToAction(ReadAloudMediaKey.PREVIOUS, perNext);
    this.dispatchMediaAction(action);
  }

  /**
   * 锁屏 / 蓝牙耳机 / 有线耳机键（上游 onMediaButtonEvent -> MediaButtonReceiver.handleIntent，
   * :1501-1505）。按键值在本文件内归一，再走与播控中心同一条决策链。
   */
  onBgMediaKey(keyCode: number): void {
    const key: string = mediaKeyFromKeyCode(keyCode);
    const input: ReadAloudMediaButtonInput = new ReadAloudMediaButtonInput();
    input.key = key;
    input.readAloudRunning = BaseReadAloudService.isRun;
    input.readAloudPlaying = BaseReadAloudService.isPlay();
    input.audioPlayRunning = false;
    input.hasActiveReadRoute = false;
    input.settings = ReadAloudSettingsAccess.shared().currentSettings;
    this.dispatchMediaAction(decideMediaButtonAction(input));
  }

  /** 把决策结果落到朗读服务；未在跑且需要「启动朗读」时交给上层选书（本端未接，见 known-deviations）。 */
  private dispatchMediaAction(action: string): void {
    if (action === ReadAloudMediaAction.PAUSE) {
      this.pause();
      return;
    }
    if (action === ReadAloudMediaAction.RESUME || action === ReadAloudMediaAction.PLAY) {
      this.resume();
      return;
    }
    if (action === ReadAloudMediaAction.STOP) {
      this.stop();
      return;
    }
    if (action === ReadAloudMediaAction.NEXT_PARAGRAPH) {
      this.nextParagraph();
      return;
    }
    if (action === ReadAloudMediaAction.PREVIOUS_PARAGRAPH) {
      this.prevParagraph();
      return;
    }
    if (action === ReadAloudMediaAction.NEXT_CHAPTER) {
      this.nextChapter();
      return;
    }
    if (action === ReadAloudMediaAction.PREVIOUS_CHAPTER) {
      this.previousChapter();
      return;
    }
    // START_READ_ALOUD / DELEGATE_AUDIO_PLAY / NONE：本端未接（需先选中书籍或交给听书服务），只记日志。
    Logger.info('ReadAloud: 媒体键动作 ' + action + ' 在本端无消费者（见 docs/known-deviations.md）');
  }

  /** 注入取正文能力（阅读器/内容管线接入点；不注入时朗读无法准备章节）。 */
  setChapterLoader(loader: ReadAloudChapterLoader): void {
    this.loader = loader;
    const service = this.service;
    if (service !== null) {
      service.setChapterLoader(loader);
    }
  }

  getSessionStore(): ReadAloudSessionStore {
    return readAloudSessionStore;
  }

  get isRun(): boolean {
    return BaseReadAloudService.isRun;
  }

  get isAlive(): boolean {
    return BaseReadAloudService.isAlive;
  }

  get paused(): boolean {
    return BaseReadAloudService.pause;
  }

  get currentChapterIndex(): number {
    return BaseReadAloudService.currentChapterIndex;
  }

  get currentProgress(): number {
    return BaseReadAloudService.currentProgress;
  }

  get timeMinute(): number {
    return BaseReadAloudService.timeMinute;
  }

  /** 上游 ReadAloud.ttsEngine：书的引擎设置优先，否则全局设置。 */
  get ttsEngine(): string | null {
    if (this.engineSetting !== null) {
      return this.engineSetting;
    }
    return ReadAloudSettingsAccess.shared().currentSettings.ttsEngine;
  }

  setTtsEngine(engine: string | null): void {
    this.engineSetting = engine;
  }

  /**
   * 上游 supportsSessionAudioEffect：只有文件合成（HTTP/云端）那条路才有我们持有的
   * 播放器会话，系统直读拿不到会话号。本端当前只有系统直读，所以恒为 false。
   */
  get supportsSessionAudioEffect(): boolean {
    return false;
  }

  /**
   * 上游 getReadAloudClass()：解析引擎设置。
   *
   * 返回值恒非空；engineType 为 http/cloud 时表示「用户想用那个引擎，但本端该服务未移植」。
   */
  resolveEngine(): ReadAloudEngineSelection {
    const engine: string | null = this.ttsEngine;
    const selection = new ReadAloudEngineSelection();
    const parsed: ReadAloudEngineSelection | null = ReadAloud.parseSelection(engine);
    if (parsed !== null && parsed.engineType === ReadAloudVoice.ENGINE_CLOUD) {
      this.coordinatorEngineType = parsed.engineType;
      this.coordinatorEngineId = parsed.engineId;
      this.coordinatorSpeakerId = parsed.speakerId;
      selection.engineType = parsed.engineType;
      selection.engineId = parsed.engineId;
      selection.speakerId = parsed.speakerId;
      selection.displayName = parsed.displayName;
      this.selection = selection;
      return selection;
    }
    if (engine === null || engine.length === 0) {
      this.setSystemCoordinatorDefault(null);
      selection.engineType = ReadAloudVoice.ENGINE_SYSTEM;
      selection.engineId = this.coordinatorEngineId;
      this.selection = selection;
      return selection;
    }
    if (ReadAloud.isNumeric(engine)) {
      // 上游在这里查 appDb.httpTTSDao.get(id)：查到就用 HttpReadAloudService。
      // 本端 `HttpReadAloudService` 已移植（`service/audio/HttpReadAloudService.ets`，296 行，已导出、
      // 已由本文件 import），但本分支仍不查库、只记 id，
      // 如实把 engineType 标成 http，由起播处决定退回系统引擎并提示。
      this.coordinatorEngineType = ReadAloudVoice.ENGINE_HTTP;
      this.coordinatorEngineId = engine;
      this.coordinatorSpeakerId = '';
      selection.engineType = ReadAloudVoice.ENGINE_HTTP;
      selection.engineId = engine;
      this.selection = selection;
      return selection;
    }
    this.setSystemCoordinatorDefault(engine);
    selection.engineType = ReadAloudVoice.ENGINE_SYSTEM;
    selection.engineId = this.coordinatorEngineId;
    this.selection = selection;
    return selection;
  }

  /** 上游 setSystemCoordinatorDefault：把 SelectItem JSON 里的 value 当引擎 id。 */
  private setSystemCoordinatorDefault(serializedEngine: string | null): void {
    this.coordinatorEngineType = ReadAloudVoice.ENGINE_SYSTEM;
    this.coordinatorEngineId = ReadAloud.parseSelectItemValue(serializedEngine);
    this.coordinatorSpeakerId = '';
  }

  private static parseSelection(engine: string | null): ReadAloudEngineSelection | null {
    if (engine === null || !engine.startsWith('{')) {
      return null;
    }
    try {
      const raw = JSON.parse(engine) as Record<string, Object>;
      const selection = new ReadAloudEngineSelection();
      const engineType: Object | undefined = raw['engineType'];
      const engineId: Object | undefined = raw['engineId'];
      const speakerId: Object | undefined = raw['speakerId'];
      const displayName: Object | undefined = raw['displayName'];
      selection.engineType = typeof engineType === 'string'
        ? engineType as string : ReadAloudVoice.ENGINE_SYSTEM;
      selection.engineId = typeof engineId === 'string' ? engineId as string : '';
      selection.speakerId = typeof speakerId === 'string' ? speakerId as string : '';
      selection.displayName = typeof displayName === 'string' ? displayName as string : '';
      return selection;
    } catch (e) {
      Logger.warn('ReadAloud: 引擎设置不是合法 JSON，按系统引擎处理: ' + engine);
      return null;
    }
  }

  /** 上游 SelectItem<String> JSON 取 value。 */
  private static parseSelectItemValue(serialized: string | null): string {
    if (serialized === null || serialized.length === 0) {
      return '';
    }
    if (!serialized.startsWith('{')) {
      return '';
    }
    try {
      const raw = JSON.parse(serialized) as Record<string, Object>;
      const value: Object | undefined = raw['value'];
      return typeof value === 'string' ? value as string : '';
    } catch (e) {
      return '';
    }
  }

  private static isNumeric(text: string): boolean {
    if (text.length === 0) {
      return false;
    }
    for (let i = 0; i < text.length; i++) {
      const code: number = text.charCodeAt(i);
      if (code < 48 || code > 57) {
        return false;
      }
    }
    return true;
  }

  /** 上游 getReadAloudClass() 之后必须做的检查：未移植的引擎显式退回并提示。 */
  private ensureService(): BaseReadAloudService | null {
    const selection: ReadAloudEngineSelection = this.resolveEngine();
    if (selection.engineType !== ReadAloudVoice.ENGINE_SYSTEM) {
      Logger.warn('ReadAloud: 引擎 ' + selection.engineType + ' 的朗读服务尚未移植，本次退回系统 TTS');
    }
    if (this.service !== null) {
      return this.service;
    }
    if (this.loader === null) {
      Logger.error('ReadAloud: 未注入章节正文来源，无法开始朗读');
      return null;
    }
    if (selection.engineType !== ReadAloudVoice.ENGINE_SYSTEM) {
      const store = this.httpStore;
      if (store !== null && this.httpCacheDir.length > 0) {
        const httpService = new HttpReadAloudService(this.loader);
        httpService.configure(store, this.httpCacheDir);
        httpService.setVoice(this.httpVoice);
        this.service = httpService;
        return httpService;
      }
      Logger.warn('ReadAloud: HTTP TTS 缺少 sourceStore/cacheDir 接线，退回系统 TTS');
    }
    const service = new TTSReadAloudService(this.loader);
    // 上游在 onCreate 里初始化引擎，这里用 init() 显式触发（不等它完成也能继续准备章节）。
    service.init();
    this.service = service;
    return service;
  }

  /** 起播（上游 play(context, play, pageIndex, startPos, chapterPosition)）。 */
  async play(request: ReadAloudPlayRequest): Promise<void> {
    const targetBook: string = request.bookUrl;
    if (targetBook.length === 0) {
      return;
    }
    // 上游：服务还活着但没在跑或换书了 -> 先停旧的，再等它真的死掉（最多 2 秒）。
    if (BaseReadAloudService.isAlive &&
      (!BaseReadAloudService.isRun || this.bookUrl !== targetBook)) {
      this.stopRunning();
      const stopped: boolean = await ReadAloud.waitUntilStopped(2000);
      if (!stopped) {
        return;
      }
    }
    const selection: ReadAloudEngineSelection = this.resolveEngine();
    const systemOnly: boolean = selection.engineType === ReadAloudVoice.ENGINE_SYSTEM;
    if (systemOnly) {
      const capability: TtsCapability = this.capability();
      if (!capability.available) {
        Logger.error('ReadAloud: 无法开始朗读 —— ' + capability.reason);
        return;
      }
    }
    this.bookUrl = targetBook;
    const service = this.ensureService();
    if (service === null) {
      return;
    }
    service.setBook(targetBook);
    if (service instanceof HttpReadAloudService) {
      const ready: boolean = await service.init();
      if (!ready) {
        Logger.error('ReadAloud: HTTP TTS 源未就绪，朗读未开始');
        return;
      }
    }
    if (BaseReadAloudService.isRun && service.getChapterIndex() === request.chapterIndex &&
      request.chapterPosition === null) {
      // 同一章：只切换播放态（上游同一条路径也是把 play 当开关）。
      if (request.play) {
        service.play();
      } else {
        service.pauseReadAloud();
      }
      return;
    }
    if (request.play) {
      // 长时任务失败只记日志（见 ReadAloudBackgroundTask 的失败语义），不阻塞前台朗读。
      this.backgroundTask.startBackgroundRunning();
    }
    await service.newReadAloud(request.play, request.chapterIndex, request.chapterPosition,
      request.pageIndex, request.startPos);
  }

  /** 上游 pause(context)：只在跑的时候发暂停。 */
  pause(): void {
    if (!BaseReadAloudService.isRun) {
      return;
    }
    const service = this.service;
    if (service !== null) {
      service.pauseReadAloud();
    }
  }

  /** 上游 resume(context)。 */
  resume(): void {
    if (!BaseReadAloudService.isRun) {
      return;
    }
    const service = this.service;
    if (service !== null) {
      service.resumeReadAloud();
    }
  }

  /** 上游 stop(context)：先 requestStop 再让服务自停。 */
  stop(): void {
    this.stopRunning();
  }

  private stopRunning(): void {
    // 上游用 requestStop() 决定要不要发 stopService；鸿蒙没有服务句柄，语义退化成
    // 「标记停止并把当前服务实例收掉」，对同一个实例重复调用是幂等的。
    BaseReadAloudService.requestStop();
    this.backgroundTask.stop();
    const service = this.service;
    if (service !== null) {
      service.stop();
      this.service = null;
    }
  }

  /** 上游 stop 之后要等 isAlive 变 false（每 20ms 轮询，最多 timeoutMs）。 */
  private static async waitUntilStopped(timeoutMs: number): Promise<boolean> {
    const deadline: number = Date.now() + timeoutMs;
    while (BaseReadAloudService.isAlive) {
      if (Date.now() > deadline) {
        return false;
      }
      await new Promise<void>((resolve: () => void) => {
        setTimeout(resolve, 20);
      });
    }
    return true;
  }

  /** 上游 prevParagraph(context)。 */
  async prevParagraph(): Promise<void> {
    if (!BaseReadAloudService.isRun) {
      return;
    }
    const service = this.service;
    if (service !== null) {
      await service.prevP();
    }
  }

  /** 上游 nextParagraph(context)。 */
  nextParagraph(): void {
    if (!BaseReadAloudService.isRun) {
      return;
    }
    const service = this.service;
    if (service !== null) {
      service.nextParagraph();
    }
  }

  /** 上游 selectChapter(index)：play 取「原本是不是在播」。 */
  async selectChapter(index: number): Promise<void> {
    const service = this.service;
    if (service === null || !BaseReadAloudService.isRun) {
      return;
    }
    await service.switchChapter(index, !BaseReadAloudService.pause);
  }

  async previousChapter(): Promise<void> {
    await this.selectChapter(this.currentChapterIndex - 1);
  }

  async nextChapter(): Promise<void> {
    await this.selectChapter(this.currentChapterIndex + 1);
  }

  /** 上游 upTtsSpeechRate(context)：语速改了按当前段重起。 */
  upTtsSpeechRate(): void {
    if (!BaseReadAloudService.isRun) {
      return;
    }
    const service = this.service;
    if (service !== null) {
      service.upSpeechRate(true);
    }
  }

  /** 上游 setTimer(minute)：分钟定时（0 关闭）。 */
  setTimer(minute: number): void {
    if (!BaseReadAloudService.isRun) {
      return;
    }
    const service = this.service;
    if (service !== null) {
      service.setTimer(PlaybackTimer.normalize(minute));
    }
  }

  /** 上游 setTimerChapters(chapters)：章节定时（0 关闭），走独立入口不清分钟倒计时。 */
  setTimerChapters(chapters: number): void {
    if (!BaseReadAloudService.isRun) {
      return;
    }
    const service = this.service;
    if (service !== null) {
      service.setTimerChapters(PlaybackTimer.normalizeChapters(chapters));
    }
  }

  /** 上游 addTimer()：分钟数 +10（界面上的「加时」按钮）。 */
  addTimer(): void {
    if (!BaseReadAloudService.isRun) {
      return;
    }
    const service = this.service;
    if (service !== null) {
      service.addTimer();
    }
  }

  /** 当前服务实例（调试/自检用；正常调用方走上面这些方法）。 */
  getService(): BaseReadAloudService | null {
    return this.service;
  }

  /** 最近一次 resolveEngine() 的结果（UI 提示「当前引擎不可用已退回」用）。 */
  getEngineSelection(): ReadAloudEngineSelection {
    return this.selection;
  }
}
