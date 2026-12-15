import { Logger } from '../../utils/AppLog';
import {
  ContentSplitPolicy,
  ReadAloudPlaybackInfo,
  ReadAloudSplitUnit,
  ReadAloudSessionStatus,
} from '../../model/audio/ReadAloudTypes';
import { readAloudSessionStore } from '../../model/audio/ReadAloudSessionStore';
import { ReadAloudSettingsAccess } from '../../help/audio/ReadAloudSettingsAccess';
import { PlaybackTimer } from '../../help/config/settings/PlaybackTimer';
import { ReadAloudContentSplitMode } from '../../help/config/settings/SettingsEnums';
import { ContentSplitPolicies, ReadAloudContentSplitter } from '../../help/audio/readaloud/speech/ContentSplitter';
import {
  buildChapterTitleCue,
  isChapterTitleAt,
  ReadAloudTitleCuePlan,
} from '../../help/audio/readaloud/speech/ReadAloudChapterTitleCue';

/** 章节正文来源：朗读只吃「语义正文 + 标题 + 章节号」，取正文那条链路由调用方注入。 */
export class ReadAloudChapterContent {
  title: string = '';
  index: number = 0;
  /** 章节语义正文（已过替换规则/净化，含换行）；朗读划分与切分都基于它。 */
  semanticContent: string = '';
}

export type ReadAloudChapterLoader =
  (bookUrl: string, chapterIndex: number) => Promise<ReadAloudChapterContent | null>;

export enum ChapterCompletionAction {
  STOP = 'STOP',
  ADVANCE = 'ADVANCE',
  SKIP = 'SKIP',
}

export class ChapterCompletionDecision {
  action: ChapterCompletionAction = ChapterCompletionAction.SKIP;
  clearTimer: boolean = false;
  remainingChapters: number | null = null;
}

/** 上游 BaseReadAloudService.NO_FINISH_CHAPTER（Int.MIN_VALUE）。 */
export const NO_FINISH_CHAPTER: number = -2147483648;

/**
 * 章末决策（纯函数）。
 *
 * 上游对照：service/BaseReadAloudService.kt 末尾 internal fun decideChapterCompletion（42 行），
 * 逐分支搬运；两者都在 finishChapterTimerLock 下读写，ArkTS 单线程模型下无需加锁，语义不变：
 *  - durChapterIndex != finishedChapterIndex 且臂标不指向本章 -> SKIP（并发已翻章，别动别人的臂标）；
 *  - 章节配额减到 0 -> STOP 且清定时；
 *  - 没有章末臂标 -> ADVANCE；
 *  - 臂标指向别章 -> ADVANCE 且清定时；
 *  - 否则 STOP。
 */
export function decideChapterCompletion(
  durChapterIndex: number,
  finishedChapterIndex: number,
  finishChapterAtIndex: number,
  chapterQuota: number | null,
): ChapterCompletionDecision {
  const decision = new ChapterCompletionDecision();
  if (durChapterIndex !== finishedChapterIndex &&
    finishChapterAtIndex !== finishedChapterIndex) {
    decision.action = ChapterCompletionAction.SKIP;
    decision.clearTimer = false;
    return decision;
  }
  const remaining: number | null =
    chapterQuota === null ? null : PlaybackTimer.consumeChapter(chapterQuota);
  if (remaining === 0) {
    decision.action = ChapterCompletionAction.STOP;
    decision.clearTimer = true;
    decision.remainingChapters = remaining;
    return decision;
  }
  if (finishChapterAtIndex === NO_FINISH_CHAPTER) {
    decision.action = ChapterCompletionAction.ADVANCE;
    decision.clearTimer = false;
    decision.remainingChapters = remaining;
    return decision;
  }
  if (finishChapterAtIndex !== finishedChapterIndex) {
    decision.action = ChapterCompletionAction.ADVANCE;
    decision.clearTimer = true;
    decision.remainingChapters = remaining;
    return decision;
  }
  decision.action = ChapterCompletionAction.STOP;
  decision.clearTimer = true;
  decision.remainingChapters = remaining;
  return decision;
}

/** 进度/状态事件（上游 EventBus 的等价物，只保留朗读侧用到的两类）。 */
export type ReadAloudProgressListener = (progress: number) => void;
export type ReadAloudStatusListener = (status: ReadAloudSessionStatus) => void;

/**
 * 进度落盘端口。
 *
 * 上游 service/readaloud/ReadAloudBookSession.kt:213-223 在 globalExecutor 里直接调
 * appDb.bookDao.upReadAloudProgress(bookUrl, durChapterIndex, durChapterPos, durChapterTitle, durChapterTime)；
 * 本端 service 层不依赖 data 层，改由组合根把端口实现注入进来（实现见
 * service/audio/ReadAloudWiring.ets 的 WriteFunctionProgressSink，装配点 di/AppModule.init）。
 * 方法签名与上游 BookDao.upReadAloudProgress 逐项同形。
 */
export interface ReadAloudProgressSink {
  upReadAloudProgress(bookUrl: string, chapterIndex: number, chapterPosition: number,
    chapterTitle: string, updatedAt: number): Promise<void>;
}

/**
 * 朗读服务基类（Android Service 的 ArkTS 等价物：进程内单例对象 + 显式生命周期）。
 *
 * 上游对照：service/BaseReadAloudService.kt（2149 行）。本批只搬「读书 -> 切分 -> 逐段念 ->
 * 章末决策 -> 定时」这条主干；媒体会话/通知/胶囊/焦点/电话/锁屏/BGM/音效这些 Android 侧
 * 能力全部留空并显式记录在 INVENTORY.md 的未移植清单里，不写假实现。
 *
 * 已搬（逐行为准）：
 *   play() / pauseReadAloud() / resumeReadAloud() / playStop() / upSpeechRate() 的骨架；
 *   newReadAloud() 的章节准备与起始位置换算；
 *   switchChapter() / nextChapter() / previousChapter() / completeCurrentChapter()（含
 *   decideChapterCompletion）；setTimer/addTimer/setTimerChapters/doDs 的分钟与章节两条定时；
 *   updateReadAloudProgressSnapshot 的进度语义（只保留 sessionStore + 监听者）；
 *   prevP()/nextParagraph() 的段落级回退与前进。
 */
export abstract class BaseReadAloudService {
  /** 上游 companion：是否在跑（服务已起）。 */
  static isRun: boolean = false;
  /** 上游 companion：进程里是否还有这个服务实例。 */
  static isAlive: boolean = false;
  /** 上游 companion：是否暂停。 */
  static pause: boolean = true;
  /** 上游 companion：分钟定时剩余。 */
  static timeMinute: number = 0;
  /** 上游 companion：当前朗读章节号。 */
  static currentChapterIndex: number = -1;
  /** 上游 companion：当前朗读进度（章节内绝对位置）。 */
  static currentProgress: number = 0;
  private static stopRequested: boolean = false;
  /** 进度落盘端口（组合根注入；未注入时进度只在内存里，明确记日志，不静默假落盘）。 */
  private static progressSink: ReadAloudProgressSink | null = null;

  /** 组合根（di/AppModule.init）注入一次；传 null 可撤销（测试用）。 */
  static setProgressSink(sink: ReadAloudProgressSink | null): void {
    BaseReadAloudService.progressSink = sink;
  }

  static isPlay(): boolean {
    return BaseReadAloudService.isRun && !BaseReadAloudService.pause;
  }

  static requestStop(): boolean {
    if (BaseReadAloudService.isRun && !BaseReadAloudService.stopRequested) {
      BaseReadAloudService.stopRequested = true;
      return true;
    }
    return false;
  }

  /** 章节正文内容列表（上游 contentList：每个元素是一个朗读单位）。 */
  /** 上次成功落库的墙钟时刻（上游 ReadAloudBookSession.lastSavedAt，用于 1 秒节流）。 */
  private lastSavedAt: number = 0;

  protected contentList: string[] = [];
  /** 正在念的下标。 */
  protected nowSpeak: number = 0;
  /** 章节内累计已念字数（含换行，用于进度与上一段回退）。 */
  protected readAloudNumber: number = 0;
  /** 当前段落内偏移（半句续念）。 */
  protected paragraphStartPos: number = 0;
  /** 每个朗读单位在章节内的起始位置（上游 contentChapterPositions）。 */
  protected paragraphPositions: number[] = [];
  /** 章节标题（上游 readerReadAloudChapter.title）。 */
  protected chapterTitle: string = '';
  /**
   * 章首标题条的条数（0 或 1）。
   *
   * 上游对照：BaseReadAloudService.kt:557/:561 把 preparedContentChapterPositions 首项置 null
   * 标记「这一条是标题、没有章节坐标」；ArkTS 不支持元素级可空数字数组，改用同形计数表达
   * （见 help/audio/readaloud/speech/ReadAloudChapterTitleCue.ets 的平台替身说明）。
   */
  protected titleCueCount: number = 0;
  /** 章节号（上游 readerReadAloudChapter.chapterIndex）。 */
  protected chapterIndex: number = -1;
  /** 章节正文长度（上游 readerReadAloudChapter.chapterLength）。 */
  protected chapterLength: number = 0;
  protected bookUrl: string = '';
  protected pageIndex: number = 0;
  /** 章节定时剩余章数；null = 未开启。 */
  protected chapterQuota: number | null = null;
  protected finishChapterAtIndex: number = NO_FINISH_CHAPTER;
  private dsTimer: number = -1;
  private prepareGeneration: number = 0;
  private chapterLoader: ReadAloudChapterLoader | null = null;
  private progressListeners: ReadAloudProgressListener[] = [];
  private statusListeners: ReadAloudStatusListener[] = [];

  protected constructor() {
    BaseReadAloudService.isAlive = true;
  }

  /** 上游 bookSession.book.bookUrl：本次朗读所属的书。 */
  setBook(bookUrl: string): void {
    this.bookUrl = bookUrl;
  }

  getBookUrl(): string {
    return this.bookUrl;
  }

  /** 调用方注入取正文能力（见 model/audio/ReadAloud.setChapterLoader）。 */
  setChapterLoader(loader: ReadAloudChapterLoader): void {
    this.chapterLoader = loader;
  }

  addProgressListener(listener: ReadAloudProgressListener): void {
    this.progressListeners.push(listener);
  }

  removeProgressListener(listener: ReadAloudProgressListener): void {
    const index: number = this.progressListeners.indexOf(listener);
    if (index >= 0) {
      this.progressListeners.splice(index, 1);
    }
  }

  addStatusListener(listener: ReadAloudStatusListener): void {
    this.statusListeners.push(listener);
  }

  /** 上游 play()：进入播放态并广播。子类负责真正发声。 */
  play(): void {
    if (BaseReadAloudService.stopRequested) {
      return;
    }
    BaseReadAloudService.isRun = true;
    BaseReadAloudService.pause = false;
    readAloudSessionStore.setStatus(ReadAloudSessionStatus.Playing);
    this.emitStatus(ReadAloudSessionStatus.Playing);
  }

  abstract playStop(): void;

  /** 上游 pauseReadAloud(abandonFocus)：保存进度、切暂停态。 */
  pauseReadAloud(abandonFocus: boolean = true): void {
    this.saveProgress();
    BaseReadAloudService.pause = true;
    readAloudSessionStore.setStatus(ReadAloudSessionStatus.Paused);
    this.emitStatus(ReadAloudSessionStatus.Paused);
  }

  /** 上游 resumeReadAloud()：恢复播放态；子类接着发声。 */
  resumeReadAloud(): void {
    BaseReadAloudService.pause = false;
    readAloudSessionStore.setStatus(ReadAloudSessionStatus.Playing);
    this.emitStatus(ReadAloudSessionStatus.Playing);
  }

  abstract upSpeechRate(reset: boolean): void;

  /** 上游 abstract fun nextParagraph()：手动下一段，由具体服务实现。 */
  abstract nextParagraph(): void;

  protected emitStatus(status: ReadAloudSessionStatus): void {
    for (const listener of this.statusListeners) {
      listener(status);
    }
  }

  /** 上游 updateReadAloudProgressSnapshot + upTtsProgress 的并集（去掉媒体会话那部分）。 */
  protected upTtsProgress(progress: number): void {
    const chapterPosition: number = Math.max(progress, 0);
    const info = new ReadAloudPlaybackInfo();
    info.chapterTitle = this.chapterTitle;
    info.chapterIndex = this.chapterIndex;
    info.chapterPosition = chapterPosition;
    info.chapterLength = Math.max(this.chapterLength, 1);
    info.text = this.nowSpeak >= 0 && this.nowSpeak < this.contentList.length
      ? this.contentList[this.nowSpeak] : '';
    readAloudSessionStore.updatePlayback(info);
    BaseReadAloudService.currentProgress = chapterPosition;
    BaseReadAloudService.currentChapterIndex = this.chapterIndex;
    for (const listener of this.progressListeners) {
      listener(chapterPosition);
    }
    // 上游 service/BaseReadAloudService.kt:874-886 updateReadAloudProgressSnapshot：
    // 更新内存进度后无条件调 bookSession.updateProgress(newProgress, expectedChapterIndex = currentChapterIndex)
    // （非 forceSave，走 1 秒节流）；本端内存进度已由上面三行承担，这里补上同一处落库调用。
    this.updateProgress(chapterPosition);
  }

  /**
   * 进度落盘：上游 service/readaloud/ReadAloudBookSession.kt:192-224
   * updateProgress(position, forceSave = false, expectedChapterIndex = chapterIndex)，逐分支对齐：
   *   - 章节号对不上/没有书 -> 直接返回（上游 :195-196；本端没有第二个章号参数，只判 chapterIndex >= 0 与 bookUrl 非空）；
   *   - 位置 clamp 到 >= 0（上游 :199 position.coerceAtLeast(0)）；
   *   - 非 forceSave 时 1 秒节流（上游 :208 now - lastSavedAt < 1000L）；
   *   - 写库失败只记日志，不打断朗读（上游 :213-223 runCatching{} + AppLog.put）。
   * 上游还把新进度写回内存中的 book 实体（:198-203），本端内存态由 currentProgress +
   * readAloudSessionStore.updatePlayback 承担（见 upTtsProgress），故本方法只落库。
   * 未注入端口时记一条警告：不静默，也不假装已经落库。
   */
  protected updateProgress(position: number, forceSave: boolean = false): void {
    if (this.chapterIndex < 0 || this.bookUrl.length === 0) {
      return;
    }
    const now: number = Date.now();
    if (!forceSave && now - this.lastSavedAt < 1000) {
      return;
    }
    this.lastSavedAt = now;
    const sink: ReadAloudProgressSink | null = BaseReadAloudService.progressSink;
    if (sink === null) {
      Logger.warn('ReadAloud: 未注入进度落盘端口，本次进度不落库 bookUrl=' + this.bookUrl);
      return;
    }
    sink.upReadAloudProgress(this.bookUrl, this.chapterIndex, Math.max(position, 0),
      this.chapterTitle, now).catch((err: Error) => {
      Logger.error('ReadAloud: 保存朗读进度失败 ' + err.message);
    });
  }

  /**
   * 强制落盘（上游 forceSave = true 的四处：pauseReadAloud :753、stopReadAloudService :918、
   * 章末 :1851、换章前 :371）。本端调用点：pauseReadAloud、switchChapter、stop、completeCurrentChapter。
   */
  protected saveProgress(): void {
    const progress: number = Math.max(BaseReadAloudService.currentProgress, 0);
    this.updateProgress(progress, true);
  }

  /** 上游 contentSplitPolicy(mode)：把设置里的划分方式解析成切分策略。 */
  protected contentSplitPolicy(): ContentSplitPolicy {
    const settings = ReadAloudSettingsAccess.shared().currentSettings;
    const mode: string = ReadAloudContentSplitMode.fromStorage(settings.contentSplitMode);
    const resolved: string = ContentSplitPolicies.resolve(mode, settings.useMultiSpeaker);
    // W6 的设置里标点是 string[]（上游是 Set<String>），朗读侧内部按 Set 处理。
    return ContentSplitPolicies.forMode(resolved, new Set<string>(settings.contentSplitSymbols));
  }

  /**
   * 上游 newReadAloud(play, pageIndex, startPos, chapterPosition)：准备本章并（可选）起播。
   *
   * 起始位置按章节内绝对位置换算：chapterPosition 优先，否则 pageIndex/startPos。
   */
  async newReadAloud(play: boolean, chapterIndex: number, chapterPosition: number | null,
    pageIndex: number = 0, startPos: number = 0): Promise<void> {
    const loader = this.chapterLoader;
    if (loader === null) {
      Logger.error('ReadAloud: 未注入章节正文来源，无法准备朗读');
      return;
    }
    if (this.bookUrl.length === 0) {
      Logger.error('ReadAloud: 未设置 bookUrl');
      return;
    }
    const generation: number = ++this.prepareGeneration;
    const content: ReadAloudChapterContent | null =
      await loader(this.bookUrl, chapterIndex);
    if (generation !== this.prepareGeneration) {
      return;
    }
    if (content === null) {
      Logger.error('ReadAloud: 章节正文为空 index=' + chapterIndex);
      this.pauseReadAloud();
      return;
    }
    this.chapterTitle = content.title;
    this.chapterIndex = content.index;
    this.chapterLength = content.semanticContent.length;
    const policy: ContentSplitPolicy = this.contentSplitPolicy();
    const units: ReadAloudSplitUnit[] = ReadAloudContentSplitter.splitLines(content.semanticContent, policy);
    const list: string[] = [];
    const starts: number[] = [];
    for (const unit of units) {
      if (unit.text.length === 0) {
        continue;
      }
      list.push(unit.text);
      starts.push(unit.chapterPosition);
    }
    let position: number = 0;
    if (chapterPosition !== null) {
      position = Math.max(chapterPosition, 0);
    } else {
      // 无分页信息时 pageIndex/startPos 退化为章内偏移；阅读器侧接好后传 chapterPosition。
      position = Math.max(pageIndex + startPos, 0);
    }
    this.pageIndex = pageIndex;
    // 上游 :548-565 shouldReadChapterTitle：章首起播且标题非空时，标题作为第一条朗读单元。
    // 上游用 toLast（点「跳到章末」）屏蔽该分支；本端 newReadAloud 没有 toLast 入参，
    // 传入常量 false（上游 moveToLast = toLast，本端调用点从不置 true）。
    const cuePlan: ReadAloudTitleCuePlan =
      buildChapterTitleCue(list, starts, this.chapterTitle, position, false);
    this.contentList = cuePlan.contentList;
    this.paragraphPositions = cuePlan.paragraphPositions;
    this.titleCueCount = cuePlan.titleCueCount;
    let speakIndex: number = 0;
    for (let i = 0; i < starts.length; i++) {
      if (starts[i] <= position) {
        speakIndex = i;
      } else {
        break;
      }
    }
    this.nowSpeak = speakIndex;
    this.paragraphStartPos = Math.max(position - starts[speakIndex], 0);
    this.readAloudNumber = starts[speakIndex];
    if (cuePlan.titleCueCount > 0 && position === 0) {
      // 上游 :563-565：念标题时游标归零，正文条目的坐标数组整体后移一位。
      this.nowSpeak = 0;
      this.paragraphStartPos = 0;
      this.readAloudNumber = 0;
    }
    Logger.info('ReadAloud: 章节准备完成 title=' + this.chapterTitle + ' units=' +
      this.contentList.length + ' start=' + position);
    this.upTtsProgress(this.readAloudNumber + this.paragraphStartPos);
    if (play) {
      this.play();
    }
  }

  /** 上游 switchChapter(index, play)：换章后重新准备；章节不存在则停服。 */
  async switchChapter(index: number, play: boolean): Promise<void> {
    if (index < 0) {
      return;
    }
    this.playStop();
    this.saveProgress();
    await this.newReadAloud(play, index, 0, 0, 0);
  }

  async nextChapter(): Promise<void> {
    await this.switchChapter(this.chapterIndex + 1, !BaseReadAloudService.pause);
  }

  async previousChapter(): Promise<void> {
    await this.switchChapter(this.chapterIndex - 1, !BaseReadAloudService.pause);
  }

  /**
   * 上游 completeCurrentChapter()：章末与定时到期原子处理。
   *
   * 上游 STOP 分支还要落库末页进度、同步阅读器页面、stopSelf；本批保留 requestStop + 进度定位，
   * 阅读器同步留给 UI 层（进度事件已经发出）。
   */
  protected completeCurrentChapter(): void {
    const chapterIndex: number = this.chapterIndex >= 0
      ? this.chapterIndex : BaseReadAloudService.currentChapterIndex;
    const decision: ChapterCompletionDecision = decideChapterCompletion(
      this.chapterIndex, chapterIndex, this.finishChapterAtIndex, this.chapterQuota);
    if (decision.clearTimer) {
      this.finishChapterAtIndex = NO_FINISH_CHAPTER;
    }
    if (decision.remainingChapters !== null) {
      this.chapterQuota = decision.remainingChapters;
      readAloudSessionStore.updateTimerChapters(decision.remainingChapters);
    }
    if (decision.action === ChapterCompletionAction.STOP) {
      BaseReadAloudService.requestStop();
      // 上游 :1851 bookSession.updateProgress(end, forceSave = true)：章末把末页位置强制落库。
      // upTtsProgress 里那次是节流的普通保存，这里再补一次强制保存，避免「1 秒内读完末章」漏写章末位置。
      this.upTtsProgress(Math.max(this.chapterLength - 1, 0));
      this.saveProgress();
      this.stop();
      return;
    }
    if (decision.action === ChapterCompletionAction.ADVANCE) {
      this.nextChapter();
    }
  }

  /** 上游 setTimer(minute)：只清章节配额（两种模式互斥），不碰章末臂标。 */
  setTimer(minute: number): void {
    this.chapterQuota = null;
    readAloudSessionStore.updateTimerChapters(0);
    BaseReadAloudService.timeMinute = PlaybackTimer.normalize(minute);
    this.doDs();
  }

  /** 上游 addTimer()：分钟数按 10 递增（到头回 0）。 */
  addTimer(): void {
    this.chapterQuota = null;
    readAloudSessionStore.updateTimerChapters(0);
    BaseReadAloudService.timeMinute = PlaybackTimer.addIncrement(BaseReadAloudService.timeMinute);
    this.doDs();
  }

  /** 上游 setTimerChapters(chapters)：只动配额，不清章末臂标。 */
  setTimerChapters(chapters: number): void {
    const quota: number = PlaybackTimer.normalizeChapters(chapters);
    this.chapterQuota = quota > 0 ? quota : null;
    readAloudSessionStore.updateTimerChapters(quota);
  }

  /**
   * 上游 doDs()：分钟倒计时。暂停期间不扣分钟；到点时若勾了「读完本章再停」就装臂标，
   * 由 completeCurrentChapter 在章末停；否则立刻停。
   */
  private doDs(): void {
    readAloudSessionStore.updateTimer(BaseReadAloudService.timeMinute);
    if (this.dsTimer >= 0) {
      clearInterval(this.dsTimer);
      this.dsTimer = -1;
    }
    if (BaseReadAloudService.timeMinute === PlaybackTimer.MIN_MINUTES) {
      return;
    }
    this.dsTimer = setInterval(() => {
      if (BaseReadAloudService.timeMinute === PlaybackTimer.MIN_MINUTES) {
        return;
      }
      if (!BaseReadAloudService.pause) {
        BaseReadAloudService.timeMinute--;
        let finishChapter: boolean = false;
        if (BaseReadAloudService.timeMinute === PlaybackTimer.MIN_MINUTES) {
          const settings = ReadAloudSettingsAccess.shared().currentSettings;
          if (settings.finishCurrentChapterAfterTimer) {
            const anchor: number = BaseReadAloudService.currentChapterIndex;
            if (anchor >= 0) {
              this.finishChapterAtIndex = anchor;
              finishChapter = true;
            }
          }
          if (!finishChapter) {
            this.stop();
          }
          readAloudSessionStore.updateTimer(BaseReadAloudService.timeMinute);
          if (this.dsTimer >= 0) {
            clearInterval(this.dsTimer);
            this.dsTimer = -1;
          }
          return;
        }
      }
      readAloudSessionStore.updateTimer(BaseReadAloudService.timeMinute);
    }, 60000);
  }

  /** 上游 prevP()：上一段；已在首段则回退到上一章末段。 */
  async prevP(): Promise<void> {
    if (this.nowSpeak > 0) {
      this.playStop();
      let foundPrevious: boolean = false;
      do {
        this.nowSpeak--;
        this.readAloudNumber -= this.contentList[this.nowSpeak].length + 1 + this.paragraphStartPos;
        this.paragraphStartPos = 0;
        foundPrevious = this.contentList[this.nowSpeak].trim().length > 0;
      } while (!foundPrevious && this.nowSpeak > 0);
      this.upTtsProgress(this.readAloudNumber);
      this.play();
      return;
    }
    await this.previousChapter();
  }

  /** 上游 stopReadAloudService()：停服并清理（上游 :918 先强制落盘再停）。 */
  stop(): void {
    this.saveProgress();
    if (this.dsTimer >= 0) {
      clearInterval(this.dsTimer);
      this.dsTimer = -1;
    }
    this.playStop();
    BaseReadAloudService.isRun = false;
    BaseReadAloudService.isAlive = false;
    BaseReadAloudService.pause = true;
    BaseReadAloudService.stopRequested = false;
    readAloudSessionStore.stop();
    this.emitStatus(ReadAloudSessionStatus.Idle);
  }

  getContentList(): string[] {
    return this.contentList;
  }

  getNowSpeak(): number {
    return this.nowSpeak;
  }

  getChapterTitle(): string {
    return this.chapterTitle;
  }

  getChapterIndex(): number {
    return this.chapterIndex;
  }

  getParagraphStartPos(): number {
    return this.paragraphStartPos;
  }

  setParagraphStartPos(position: number): void {
    this.paragraphStartPos = Math.max(position, 0);
  }

  setNowSpeak(index: number): void {
    this.nowSpeak = index;
  }

  /** 章首标题条条数（0 或 1）；上游 contentChapterPositions 里首个 null 的等价物。 */
  getTitleCueCount(): number {
    return this.titleCueCount;
  }

  /** 上游 isChapterTitleAt(nowSpeak)（BaseReadAloudService.kt:278-279）。 */
  isCurrentCueChapterTitle(): boolean {
    return isChapterTitleAt(this.nowSpeak, this.titleCueCount);
  }

  /**
   * 上游 paragraphChapterPositionAt(index)（BaseReadAloudService.kt:275-276）：条目在章节语义
   * 文本里的绝对起始位置；标题条返回 null（上游 contentChapterPositions[index] == null）。
   */
  paragraphChapterPositionAt(index: number): number | null {
    if (isChapterTitleAt(index, this.titleCueCount)) {
      return null;
    }
    const bodyIndex: number = index - this.titleCueCount;
    if (bodyIndex < 0 || bodyIndex >= this.paragraphPositions.length) {
      return null;
    }
    return this.paragraphPositions[bodyIndex];
  }

  /** 章节内绝对进度：段落起点 + 段内偏移（上游 currentProgress 的口径）。 */
  protected progressAtNowSpeak(): number {
    if (this.isCurrentCueChapterTitle()) {
      // 标题条没有正文坐标：上游 :1137-1138 对标题条走 updateReadAloudProgressSnapshot(0)。
      return 0;
    }
    const bodyIndex: number = this.nowSpeak - this.titleCueCount;
    const start: number = bodyIndex >= 0 && bodyIndex < this.paragraphPositions.length
      ? this.paragraphPositions[bodyIndex] : 0;
    return start + this.paragraphStartPos;
  }
}