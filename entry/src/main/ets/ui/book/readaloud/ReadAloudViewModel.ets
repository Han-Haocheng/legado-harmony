/**
 * 朗读页的 ViewModel（状态装载 + 意图分发）。
 *
 * 上游对照：
 *   ui/book/readaloud/ReadAloudPlayerViewModel.kt（335 行）
 *   数据来源：ReadAloudSessionStore（会话状态）、ReadAloudVoiceDao（音色）、
 *   CastCharacterDao（角色）、ReadAloudSettings（语速/定时）、HttpTTS（源）。
 *
 * ArkTS 侧没有 Flow，订阅用回调：ReadAloudSessionStore.subscribe / ReadAloudAudioStore.subscribe；
 * 每次回调把快照投影成 ReadAloudUiState，页面重新取 state 即可。
 *
 * 职责边界：本类只调用已实现的朗读能力（ReadAloud / HttpReadAloudService / 下载器），
 * 不自己实现合成或播放；拿不到能力时把原因写进 state（UI 显式呈现），不伪造成功。
 */
import { AppConfigStore } from '../../../help/config/AppConfigStore';
import { PreferKey } from '../../../constant/PreferKey';
import { ReadAloudSettingsAccess } from '../../../help/audio/ReadAloudSettingsAccess';
import { ReadAloudSettings } from '../../../help/config/settings/ReadAloudSettings';
import { ReadAloud, ReadAloudPlayRequest } from '../../../model/audio/ReadAloud';
import {
  ReadAloudPlaybackInfo,
  ReadAloudSessionState,
  ReadAloudSessionStatus,
  ReadAloudVoice,
} from '../../../model/audio/ReadAloudTypes';
import { ReadAloudSessionStore } from '../../../model/audio/ReadAloudSessionStore';
import { TtsCapability } from '../../../help/audio/TtsEnginePort';
import { HttpTtsSourceStore } from '../../../service/audio/HttpReadAloudService';
import { ReadAloudChapterLoader } from '../../../service/audio/BaseReadAloudService';
import { ReadAloudAudioDownloader } from '../../../help/audio/readaloud/playback/ReadAloudAudioDownloader';
import { HttpTtsAudioSynthesizer } from '../../../help/audio/readaloud/playback/HttpTtsAudioSynthesizer';
import { ReadAloudAudioProgress, ReadAloudAudioStore } from '../../../help/audio/readaloud/playback/ReadAloudAudioStore';
import { ReadAloudVoiceEntity } from '../../../data/entities/ReadAloudVoiceEntity';
import { CastCharacter } from '../../../data/entities/CastCharacter';
import { HttpTTS } from '../../../data/entities/HttpTTS';
import { ReadAloudDeps } from './ReadAloudDeps';
import {
  ReadAloudCastItem,
  ReadAloudEffect,
  ReadAloudIntent,
  ReadAloudIntentKind,
  ReadAloudSessionStatusKind,
  ReadAloudUiState,
  ReadAloudVoiceItem,
} from './ReadAloudContract';
import { Logger } from '../../../utils/AppLog';

export class ReadAloudViewModel {
  private static readonly TAG: string = 'ReadAloudViewModel';

  state: ReadAloudUiState = new ReadAloudUiState();
  /** 状态变化回调（页面在自己的 @State 上镜像，ArkUI 需要新引用才会重渲染）。 */
  private notifier: (() => void) | null = null;
  private sessionUnsubscribe: (() => void) | null = null;
  private downloadUnsubscribe: (() => void) | null = null;
  private downloader: ReadAloudAudioDownloader | null = null;
  private synthesizer: HttpTtsAudioSynthesizer | null = null;

  setNotifier(notifier: (() => void) | null): void {
    this.notifier = notifier;
  }

  private notify(): void {
    const notifier = this.notifier;
    if (notifier !== null) {
      notifier();
    }
  }

  /**
   * 给 UI 用的不可变快照。
   *
   * ArkUI 的 @State 只在引用变化时重渲染；直接回传同一个 state 对象，页面不会刷新。
   * 所以每次通知都拷贝一份（数组/下载对象按引用共享，它们的替换由本类负责）。
   */
  snapshot(): ReadAloudUiState {
    const next = new ReadAloudUiState();
    next.depsReady = this.state.depsReady;
    next.loading = this.state.loading;
    next.systemTtsAvailable = this.state.systemTtsAvailable;
    next.systemTtsReason = this.state.systemTtsReason;
    next.engineType = this.state.engineType;
    next.engineId = this.state.engineId;
    next.engineLabel = this.state.engineLabel;
    next.bookUrl = this.state.bookUrl;
    next.bookTitle = this.state.bookTitle;
    next.chapterTitle = this.state.chapterTitle;
    next.chapterIndex = this.state.chapterIndex;
    next.chapterPosition = this.state.chapterPosition;
    next.chapterLength = this.state.chapterLength;
    next.currentText = this.state.currentText;
    next.status = this.state.status;
    next.speechRate = this.state.speechRate;
    next.followSystemRate = this.state.followSystemRate;
    next.timerMinutes = this.state.timerMinutes;
    next.timerChapters = this.state.timerChapters;
    next.voices = this.state.voices;
    next.selectedVoiceId = this.state.selectedVoiceId;
    next.casts = this.state.casts;
    next.download = this.state.download;
    return next;
  }

  /** 页面进入时调用一次：接线朗读能力、读完状态、订阅变化。 */
  async load(bookUrl: string, bookTitle: string): Promise<void> {
    this.state.bookUrl = bookUrl;
    this.state.bookTitle = bookTitle;
    const deps: ReadAloudDeps = ReadAloudDeps.shared();
    this.state.depsReady = deps.isReady();
    this.wireReadAloud(deps);
    await this.reloadSettings();
    this.refreshCapability();
    this.refreshEngine();
    await this.reloadVoices();
    await this.reloadCasts();
    this.refreshSession();
    this.subscribeStores();
    this.notify();
  }

  /** 页面销毁时解订阅，避免回调打到已销毁页面。 */
  dispose(): void {
    if (this.sessionUnsubscribe !== null) {
      this.sessionUnsubscribe();
      this.sessionUnsubscribe = null;
    }
    if (this.downloadUnsubscribe !== null) {
      this.downloadUnsubscribe();
      this.downloadUnsubscribe = null;
    }
  }

  /** 把 UI 侧依赖交给朗读能力（幂等；Lead 已在 EntryAbility 接线时这里不会覆盖）。 */
  private wireReadAloud(deps: ReadAloudDeps): void {
    const aloud = ReadAloud.shared();
    if (deps.chapterLoader !== null) {
      aloud.setChapterLoader(deps.chapterLoader);
    }
    if (deps.httpSourceStore !== null && deps.cacheDir.length > 0) {
      aloud.configureHttpTts(deps.httpSourceStore, deps.cacheDir);
    }
    if (deps.context !== null) {
      aloud.setBackgroundContext(deps.context);
    }
  }

  private async reloadSettings(): Promise<void> {
    const settings: ReadAloudSettings = ReadAloudSettingsAccess.shared().currentSettings;
    this.state.speechRate = settings.ttsSpeechRate;
    this.state.followSystemRate = settings.ttsFollowSys;
    this.state.timerMinutes = settings.ttsTimer;
    this.state.timerChapters = settings.timerChapters;
  }

  private refreshCapability(): void {
    const capability: TtsCapability = ReadAloud.shared().capability();
    this.state.systemTtsAvailable = capability.available;
    this.state.systemTtsReason = capability.reason;
  }

  private refreshEngine(): void {
    const selection = ReadAloud.shared().resolveEngine();
    this.state.engineType = selection.engineType;
    this.state.engineId = selection.engineId;
    this.state.engineLabel = selection.displayName.length > 0
      ? selection.displayName
      : (selection.engineType === 'system' ? '系统语音合成' : 'HTTP TTS 源 ' + selection.engineId);
  }

  private async reloadVoices(): Promise<void> {
    const deps: ReadAloudDeps = ReadAloudDeps.shared();
    const dao = deps.voiceDao;
    if (dao === null) {
      this.state.voices = [];
      return;
    }
    try {
      const entities: ReadAloudVoiceEntity[] = await dao.getVoices();
      const items: ReadAloudVoiceItem[] = [];
      for (const entity of entities) {
        const item = new ReadAloudVoiceItem();
        item.id = entity.id;
        item.engineType = entity.engineType;
        item.engineId = entity.engineId;
        item.speakerId = entity.speakerId;
        item.displayName = entity.displayName.length > 0 ? entity.displayName : entity.id;
        item.enabled = entity.enabled;
        item.available = entity.available;
        item.excluded = entity.excluded;
        item.revision = entity.revision;
        items.push(item);
      }
      this.state.voices = items;
      if (this.state.selectedVoiceId.length === 0 && items.length > 0) {
        this.state.selectedVoiceId = items[0].id;
      }
    } catch (e) {
      Logger.error(ReadAloudViewModel.TAG + ': 读音色失败 ' + (e as Error).message);
    }
  }

  private async reloadCasts(): Promise<void> {
    const deps: ReadAloudDeps = ReadAloudDeps.shared();
    const dao = deps.castDao;
    if (dao === null || this.state.bookUrl.length === 0) {
      this.state.casts = [];
      return;
    }
    try {
      const rows: CastCharacter[] = await dao.getByBook(this.state.bookUrl);
      const items: ReadAloudCastItem[] = [];
      for (const row of rows) {
        const item = new ReadAloudCastItem();
        item.id = row.id;
        item.name = row.name;
        item.poolLabel = row.poolLabel;
        item.voiceId = row.voiceId;
        item.voiceEffect = row.voiceEffect;
        items.push(item);
      }
      this.state.casts = items;
    } catch (e) {
      Logger.error(ReadAloudViewModel.TAG + ': 读角色失败 ' + (e as Error).message);
    }
  }

  private refreshSession(): void {
    const session: ReadAloudSessionState = ReadAloud.shared().getSessionStore().state;
    this.applySession(session);
  }

  private applySession(session: ReadAloudSessionState): void {
    if (session.status === ReadAloudSessionStatus.Playing) {
      this.state.status = ReadAloudSessionStatusKind.Playing;
    } else if (session.status === ReadAloudSessionStatus.Paused) {
      this.state.status = ReadAloudSessionStatusKind.Paused;
    } else {
      this.state.status = ReadAloudSessionStatusKind.Idle;
    }
    const playback: ReadAloudPlaybackInfo = session.playback;
    if (playback.chapterTitle.length > 0) {
      this.state.chapterTitle = playback.chapterTitle;
    }
    if (playback.chapterIndex >= 0) {
      this.state.chapterIndex = playback.chapterIndex;
    }
    this.state.chapterPosition = playback.chapterPosition;
    this.state.chapterLength = playback.chapterLength;
    this.state.currentText = playback.text;
    if (session.timerMinutes !== this.state.timerMinutes) {
      this.state.timerMinutes = session.timerMinutes;
    }
    if (session.timerChapters !== this.state.timerChapters) {
      this.state.timerChapters = session.timerChapters;
    }
  }

  private subscribeStores(): void {
    if (this.sessionUnsubscribe === null) {
      const store: ReadAloudSessionStore = ReadAloud.shared().getSessionStore();
      this.sessionUnsubscribe = store.subscribe((session: ReadAloudSessionState): void => {
        this.applySession(session);
        this.notify();
      });
    }
    if (this.downloadUnsubscribe === null) {
      this.downloadUnsubscribe = ReadAloudAudioStore.shared().subscribe(
        (progress: ReadAloudAudioProgress): void => {
          this.state.download.running = progress.running;
          this.state.download.chapterTotal = progress.chapterTotal;
          this.state.download.chapterDone = progress.chapterDone;
          this.state.download.sentenceTotal = progress.sentenceTotal;
          this.state.download.sentenceDone = progress.sentenceDone;
          this.state.download.failed = progress.failed;
          this.state.download.currentChapter = progress.currentChapter;
          this.notify();
        });
    }
  }

  /** 意图分发（对应上游 onIntent）。返回一次性效果，页面负责弹 toast。 */
  async dispatch(intent: ReadAloudIntent): Promise<ReadAloudEffect[]> {
    const effects: ReadAloudEffect[] = [];
    switch (intent.kind) {
      case ReadAloudIntentKind.Load:
        this.state.loading = true;
        await this.load(intent.text, intent.text2);
        this.state.loading = false;
        break;
      case ReadAloudIntentKind.TogglePlay:
        await this.togglePlay(effects);
        break;
      case ReadAloudIntentKind.PrevParagraph:
        await ReadAloud.shared().prevParagraph();
        break;
      case ReadAloudIntentKind.NextParagraph:
        ReadAloud.shared().nextParagraph();
        break;
      case ReadAloudIntentKind.PrevChapter:
        await ReadAloud.shared().previousChapter();
        break;
      case ReadAloudIntentKind.NextChapter:
        await ReadAloud.shared().nextChapter();
        break;
      case ReadAloudIntentKind.SetSpeechRate:
        await this.setSpeechRate(intent.value);
        break;
      case ReadAloudIntentKind.SetFollowSystemRate:
        await this.setFollowSystemRate(intent.flag);
        break;
      case ReadAloudIntentKind.SetTimerMinutes:
        this.setTimerMinutes(intent.value);
        break;
      case ReadAloudIntentKind.SetTimerChapters:
        this.setTimerChapters(intent.value);
        break;
      case ReadAloudIntentKind.SelectVoice:
        await this.selectVoice(intent.text, effects);
        break;
      case ReadAloudIntentKind.BindCastVoice:
        await this.bindCastVoice(intent.text, intent.text2, effects);
        break;
      case ReadAloudIntentKind.StartDownload:
        await this.startDownload(effects);
        break;
      case ReadAloudIntentKind.CancelDownload:
        this.cancelDownload(effects);
        break;
      default:
        break;
    }
    this.notify();
    return effects;
  }

  private async togglePlay(effects: ReadAloudEffect[]): Promise<void> {
    const aloud = ReadAloud.shared();
    if (this.state.status === ReadAloudSessionStatusKind.Playing) {
      aloud.pause();
      return;
    }
    if (this.state.status === ReadAloudSessionStatusKind.Paused) {
      aloud.resume();
      return;
    }
    const deps: ReadAloudDeps = ReadAloudDeps.shared();
    if (deps.chapterLoader === null) {
      effects.push(ReadAloudEffect.toast('未接线章节正文来源，无法开始朗读'));
      return;
    }
    const request = new ReadAloudPlayRequest();
    request.bookUrl = this.state.bookUrl;
    request.chapterIndex = this.state.chapterIndex >= 0 ? this.state.chapterIndex : 0;
    request.play = true;
    request.chapterPosition = this.state.chapterPosition;
    await aloud.play(request);
    this.refreshSession();
  }

  private async setSpeechRate(value: number): Promise<void> {
    const next: number = Math.min(Math.max(Math.round(value), 0), 80);
    AppConfigStore.putInt(PreferKey.ttsSpeechRate, next);
    this.state.speechRate = next;
    ReadAloud.shared().upTtsSpeechRate();
  }

  private async setFollowSystemRate(flag: boolean): Promise<void> {
    AppConfigStore.putBoolean(PreferKey.ttsFollowSys, flag);
    this.state.followSystemRate = flag;
    ReadAloud.shared().upTtsSpeechRate();
  }

  private setTimerMinutes(minutes: number): void {
    const value: number = Math.min(Math.max(Math.round(minutes), 0), 180);
    AppConfigStore.putInt(PreferKey.ttsTimer, value);
    AppConfigStore.putString(PreferKey.readAloudTimerMode, 'minute');
    this.state.timerMinutes = value;
    ReadAloud.shared().setTimer(value);
  }

  private setTimerChapters(chapters: number): void {
    const value: number = Math.min(Math.max(Math.round(chapters), 0), 50);
    AppConfigStore.putInt(PreferKey.readAloudTimerChapters, value);
    AppConfigStore.putString(PreferKey.readAloudTimerMode, 'chapter');
    this.state.timerChapters = value;
    ReadAloud.shared().setTimerChapters(value);
  }

  /** 选音色：系统音色在本 SDK 不可用，选中也不让它假装能播（由 capability 决定）。 */
  private async selectVoice(voiceId: string, effects: ReadAloudEffect[]): Promise<void> {
    const found = this.findVoice(voiceId);
    if (found === null) {
      effects.push(ReadAloudEffect.toast('音色不存在'));
      return;
    }
    if (found.excluded) {
      effects.push(ReadAloudEffect.toast('该音色已被排除，不能选用'));
      return;
    }
    if (!found.available) {
      effects.push(ReadAloudEffect.toast('该音色当前不可用（模型未下载或源已删除）'));
      return;
    }
    this.state.selectedVoiceId = found.id;
    const voice = new ReadAloudVoice();
    voice.id = found.id;
    voice.engineType = found.engineType;
    voice.engineId = found.engineId;
    voice.speakerId = found.speakerId;
    voice.displayName = found.displayName;
    voice.revision = found.revision;
    ReadAloud.shared().setHttpTtsVoice(voice);
    // 引擎设置落盘：上游 ttsEngine 存 HTTP 源 id（数字串）或系统引擎的 SelectItem JSON。
    if (found.engineType === 'http') {
      AppConfigStore.putString(PreferKey.ttsEngine, found.engineId);
    }
    this.refreshEngine();
    effects.push(ReadAloudEffect.toast('已选音色：' + found.displayName));
  }

  private findVoice(voiceId: string): ReadAloudVoiceItem | null {
    for (const item of this.state.voices) {
      if (item.id === voiceId) {
        return item;
      }
    }
    return null;
  }

  /** 角色绑定：把角色指到某个音色（上游 BookVoiceBinding 的手动分配）。 */
  private async bindCastVoice(castId: string, voiceId: string,
    effects: ReadAloudEffect[]): Promise<void> {
    const deps: ReadAloudDeps = ReadAloudDeps.shared();
    const dao = deps.castDao;
    if (dao === null) {
      effects.push(ReadAloudEffect.toast('角色数据层未接线'));
      return;
    }
    try {
      const rows: CastCharacter[] = await dao.getByBook(this.state.bookUrl);
      let target: CastCharacter | null = null;
      for (const row of rows) {
        if (row.id === castId) {
          target = row;
          break;
        }
      }
      if (target === null) {
        effects.push(ReadAloudEffect.toast('角色不存在'));
        return;
      }
      target.voiceId = voiceId;
      target.updatedAt = Date.now();
      await dao.update(target);
      await this.reloadCasts();
      effects.push(ReadAloudEffect.toast('已绑定'));
    } catch (e) {
      Logger.error(ReadAloudViewModel.TAG + ': 绑定失败 ' + (e as Error).message);
      effects.push(ReadAloudEffect.toast('绑定失败'));
    }
  }

  /** 听书下载：当前一章（区间选择留给后续 UI）。 */
  private async startDownload(effects: ReadAloudEffect[]): Promise<void> {
    const deps: ReadAloudDeps = ReadAloudDeps.shared();
    if (deps.httpSourceStore === null) {
      effects.push(ReadAloudEffect.toast('HTTP TTS 源未接线，无法下载'));
      return;
    }
    if (deps.cacheDir.length === 0) {
      effects.push(ReadAloudEffect.toast('未拿到缓存目录，无法下载'));
      return;
    }
    if (this.state.engineType === 'system') {
      effects.push(ReadAloudEffect.toast('当前引擎是系统 TTS（本 SDK 不可用），无法下载'));
      return;
    }
    const engineId: number = Number.parseInt(this.state.engineId);
    if (Number.isNaN(engineId)) {
      effects.push(ReadAloudEffect.toast('HTTP TTS 引擎 id 非法：' + this.state.engineId));
      return;
    }
    const store: HttpTtsSourceStore = deps.httpSourceStore;
    const source: HttpTTS | null = await store.findById(engineId);
    if (source === null) {
      effects.push(ReadAloudEffect.toast('HTTP TTS 引擎不存在'));
      return;
    }
    const synthesizer = new HttpTtsAudioSynthesizer();
    synthesizer.setCacheDir(deps.cacheDir);
    this.synthesizer = synthesizer;
    const downloader = new ReadAloudAudioDownloader();
    const loader: ReadAloudChapterLoader | null = deps.chapterLoader;
    if (loader === null) {
      effects.push(ReadAloudEffect.toast('未接线章节正文来源，无法下载'));
      return;
    }
    downloader.configure(loader, synthesizer);
    this.downloader = downloader;
    const voice = this.currentVoiceModel();
    const chapterIndex: number = this.state.chapterIndex >= 0 ? this.state.chapterIndex : 0;
    effects.push(ReadAloudEffect.toast('开始下载本章音频'));
    const finished: boolean = await downloader.start(this.state.bookUrl, source, voice,
      chapterIndex, chapterIndex);
    if (!finished) {
      effects.push(ReadAloudEffect.toast('下载未完成（取消或失败）'));
    }
  }

  private cancelDownload(effects: ReadAloudEffect[]): void {
    const downloader = this.downloader;
    if (downloader === null) {
      effects.push(ReadAloudEffect.toast('当前没有下载任务'));
      return;
    }
    downloader.cancel();
    effects.push(ReadAloudEffect.toast('已请求取消下载'));
  }

  private currentVoiceModel(): ReadAloudVoice | null {
    const found = this.findVoice(this.state.selectedVoiceId);
    if (found === null) {
      return null;
    }
    const voice = new ReadAloudVoice();
    voice.id = found.id;
    voice.engineType = found.engineType;
    voice.engineId = found.engineId;
    voice.speakerId = found.speakerId;
    voice.displayName = found.displayName;
    voice.revision = found.revision;
    return voice;
  }
}
