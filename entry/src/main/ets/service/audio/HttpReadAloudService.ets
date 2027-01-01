/**
 * HTTP TTS 朗读服务（文件合成 + AVPlayer 连播）。
 *
 * 上游对照：service/HttpReadAloudService.kt（2149 行）。本批搬的是它的主干循环：
 *   每句 -> 合成到缓存文件 -> 播放 -> 播完推进 -> 章末决策（复用 BaseReadAloudService）；
 *   合成并发受源级配额约束（HttpTtsSynthesisLimiter），并向后预取一句。
 *
 * 未搬（逐项见 INVENTORY §5，不假装实现）：
 *   - ExoPlayer 的媒体时钟、音效轨 scheduleCueSounds、BGM；
 *   - 听书音频下载（downloadReadAloudAudio）与缓存清理策略；
 *   - 流式读取（streamReadAloudAudio）、多角色音色路由（本批单音色）；
 *   - 登录检查 loginCheckJs、CookieJar。
 *
 * 与系统 TTS 服务的关系：两者共用 BaseReadAloudService 的章节准备/进度/定时/章末决策，
 * 差异只在「怎么发声」这一层——这正是上游把 Base 与两个子类拆开的原因。
 */
import { HttpTTS } from '../../data/entities/HttpTTS';
import { Logger } from '../../utils/AppLog';

import { HttpTtsAudioSynthesizer, HttpTtsAudioResult } from '../../help/audio/readaloud/playback/HttpTtsAudioSynthesizer';
import { HttpTtsRequest } from '../../model/tts/HttpTtsRequest';
import { ReadAloudSettingsAccess } from '../../help/audio/ReadAloudSettingsAccess';
import { ReadAloudAudioPlayer, ReadAloudAudioPlayerListener } from '../../help/audio/readaloud/playback/ReadAloudAudioPlayer';
import { BaseReadAloudService, ReadAloudChapterLoader } from './BaseReadAloudService';
import { ReadAloudVoice } from '../../domain/model/readaloud/ReadAloudSpeechModels';


/**
 * HttpTTS 源查询端口。
 *
 * 数据层的 httpTTS 表与 DAO 还没落地（data/dao 下目前没有 HttpTTSDao），所以这里只声明
 * 朗读侧需要的一个方法，由数据层/Lead 接线时实现，避免在朗读域里越界建表。
 */
export interface HttpTtsSourceStore {
  findById(id: number): Promise<HttpTTS | null>;
}

export class HttpReadAloudService extends BaseReadAloudService {
  private static readonly TAG: string = 'HttpReadAloudService';
  /** 预取深度：只比当前句多合成一句（上游 audioPreDownloadNum 默认 10，先保守）。 */
  private static readonly PREFETCH_DEPTH: number = 1;

  private store: HttpTtsSourceStore | null = null;
  private source: HttpTTS | null = null;
  private voice: ReadAloudVoice | null = null;
  private readonly synthesizer: HttpTtsAudioSynthesizer = new HttpTtsAudioSynthesizer();
  private readonly player: ReadAloudAudioPlayer = new ReadAloudAudioPlayer();
  /** 播放会话号：停止/换章/换句时递增，旧回调按会话号丢弃。 */
  private session: number = 0;
  /** 已合成待播的缓存文件：朗读下标 -> 路径。 */
  private prepared: Map<number, string> = new Map<number, string>();
  /** 当前已装载到播放器的下标（-1 = 没有）。 */
  private loadedIndex: number = -1;

  constructor(loader: ReadAloudChapterLoader | null = null) {
    super();
    if (loader !== null) {
      this.setChapterLoader(loader);
    }
    this.player.setListener(this.buildPlayerListener());
  }

  /** 注入源查询与缓存目录（EntryAbility 启动时接线）。 */
  configure(store: HttpTtsSourceStore, cacheDir: string): void {
    this.store = store;
    this.synthesizer.setCacheDir(cacheDir);
  }

  /** 当前音色（多角色路由未搬，本批整章一个音色；null = 源默认音色）。 */
  setVoice(voice: ReadAloudVoice | null): void {
    this.voice = voice;
  }

  /** 上游 initTts 的等价物：解析源。失败时明确报错，不静默假播。 */
  async init(): Promise<boolean> {
    const engineId: string = this.voice === null ? '' : this.voice.engineId;
    if (engineId.length === 0) {
      Logger.error(HttpReadAloudService.TAG + ': 未指定 HTTP TTS 引擎');
      return false;
    }
    const store = this.store;
    if (store === null) {
      Logger.error(HttpReadAloudService.TAG + ': 未注入 HttpTtsSourceStore');
      return false;
    }
    const id: number = Number.parseInt(engineId);
    if (Number.isNaN(id)) {
      Logger.error(HttpReadAloudService.TAG + ': 引擎 id 不是数字: ' + engineId);
      return false;
    }
    this.source = await store.findById(id);
    if (this.source === null) {
      Logger.error(HttpReadAloudService.TAG + ': HTTP TTS 引擎不存在 id=' + engineId);
      return false;
    }
    return true;
  }

  /** 上游 speechRate：ttsFollowSys 时 5（即 10 = 倍速 1.0），否则 ttsSpeechRate（取值 0..80）。 */
  private speechRateValue(): number {
    const settings = ReadAloudSettingsAccess.shared().currentSettings;
    return settings.ttsFollowSys ? 10 : settings.ttsSpeechRate + 5;
  }

  /** 上游 play()：起播当前句。 */
  play(): void {
    if (this.getContentList().length === 0) {
      Logger.info(HttpReadAloudService.TAG + ': 朗读列表为空，重新准备');
      this.newReadAloud(!BaseReadAloudService.pause, Math.max(this.getChapterIndex(), 0),
        BaseReadAloudService.currentProgress);
      return;
    }
    super.play();
    const session: number = ++this.session;
    this.playIndex(this.getNowSpeak(), session);
  }

  /** 合成并播放第 index 句；同时向后预取。 */
  private playIndex(index: number, session: number): void {
    const source = this.source;
    if (source === null) {
      Logger.error(HttpReadAloudService.TAG + ': 源未初始化，无法合成');
      return;
    }
    const contentList: string[] = this.getContentList();
    if (index < 0 || index >= contentList.length) {
      this.completeCurrentChapter();
      return;
    }
    const start: number = index === this.getNowSpeak() ? this.getParagraphStartPos() : 0;
    const text: string = contentList[index].substring(start);
    if (text.trim().length === 0) {
      // 上游：空白/纯标点句不出声，直接推进。
      this.advance(index, session);
      return;
    }
    // 上游 useStreamPlayback() = streamReadAloudAudio && 没有必须文件合成的音色。
    // 本端判定：设置开启 + 请求是 GET（AVPlayer 只能 GET/带 header 的 URL）-> 直读，不落盘。
    if (ReadAloudSettingsAccess.shared().currentSettings.streamReadAloudAudio) {
      const streamRequest: HttpTtsRequest = this.synthesizer.buildRequest(source, text, this.voice, '');
      if (streamRequest.method === 'GET') {
        this.startStream(index, streamRequest, session);
        return;
      }
      Logger.info(HttpReadAloudService.TAG + ': 源需要 POST，直读退回文件合成');
    }
    const preparedPath: string | undefined = this.prepared.get(index);
    if (preparedPath !== undefined) {
      this.prepared.delete(index);
      this.startPlayback(index, preparedPath, session);
      return;
    }
    this.synthesizer.synthesize(source, text, this.voice, '', this.getChapterTitle(),
      this.speechRateValue()).then((result: HttpTtsAudioResult) => {
      if (session !== this.session) {
        return;
      }
      if (!result.ok) {
        Logger.error(HttpReadAloudService.TAG + ': 合成失败 ' + result.error);
        // 合成失败不能假装播完：停在这一句并进入暂停态，等用户重试（上游同样不跳过）。
        this.pauseReadAloud();
        return;
      }
      this.startPlayback(index, result.path, session);
    }).catch((e: Error) => {
      Logger.error(HttpReadAloudService.TAG + ': 合成异常 ' + e.message);
      if (session === this.session) {
        this.pauseReadAloud();
      }
    });
  }

  private startPlayback(index: number, path: string, session: number): void {
    if (session !== this.session) {
      return;
    }
    this.loadedIndex = index;
    this.player.playFile(path).then((ok: boolean) => {
      if (!ok || session !== this.session) {
        return;
      }
      this.prefetch(index + 1, session);
    }).catch((e: Error) => {
      Logger.error(HttpReadAloudService.TAG + ': 播放失败 ' + e.message);
    });
  }

  /** 流式直读：把合成 URL 直接交给 AVPlayer（不落盘、秒起播）。 */
  private startStream(index: number, request: HttpTtsRequest, session: number): void {
    if (session !== this.session) {
      return;
    }
    this.loadedIndex = index;
    const headers: Record<string, string> = request.headers;
    this.player.playUrl(request.url, headers).then((ok: boolean) => {
      if (!ok || session !== this.session) {
        Logger.error(HttpReadAloudService.TAG + ': 直读起播失败');
        this.pauseReadAloud();
      }
    }).catch((e: Error) => {
      Logger.error(HttpReadAloudService.TAG + ': 直读异常 ' + e.message);
    });
  }

  /** 预取下一句（深度 1）。失败只记日志：当前句还能播，预取失败不该拖停朗读。 */
  private prefetch(index: number, session: number): void {
    const source = this.source;
    if (source === null || index >= this.getContentList().length) {
      return;
    }
    if (index - this.getNowSpeak() > HttpReadAloudService.PREFETCH_DEPTH) {
      return;
    }
    if (this.prepared.has(index)) {
      return;
    }
    const text: string = this.getContentList()[index];
    if (text.trim().length === 0) {
      return;
    }
    this.synthesizer.synthesize(source, text, this.voice, '', this.getChapterTitle(),
      this.speechRateValue()).then((result: HttpTtsAudioResult) => {
      if (session !== this.session) {
        return;
      }
      if (result.ok) {
        this.prepared.set(index, result.path);
      } else {
        Logger.warn(HttpReadAloudService.TAG + ': 预取失败 ' + result.error);
      }
    }).catch((e: Error) => {
      Logger.warn(HttpReadAloudService.TAG + ': 预取异常 ' + e.message);
    });
  }

  /** 播完：推进游标并把下一句排上；章末交给 completeCurrentChapter。 */
  private advance(index: number, session: number): void {
    if (session !== this.session) {
      return;
    }
    if (index + 1 < this.getContentList().length) {
      this.setNowSpeak(index + 1);
      this.setParagraphStartPos(0);
      this.upTtsProgress(this.progressAtNowSpeak());
      this.playIndex(index + 1, session);
      return;
    }
    this.setNowSpeak(index);
    this.setParagraphStartPos(this.getContentList()[index].length);
    this.upTtsProgress(this.progressAtNowSpeak());
    this.completeCurrentChapter();
  }

  private buildPlayerListener(): ReadAloudAudioPlayerListener {
    const listener: ReadAloudAudioPlayerListener = {
      onComplete: (): void => {
        const index: number = this.loadedIndex;
        if (index < 0) {
          return;
        }
        this.advance(index, this.session);
      },
      onError: (message: string): void => {
        Logger.error(HttpReadAloudService.TAG + ': 播放器错误 ' + message);
        this.pauseReadAloud();
      }
    };
    return listener;
  }

  /** 上游 playStop()：作废会话 + 释放播放器 + 清预取。 */
  playStop(): void {
    this.session++;
    this.loadedIndex = -1;
    this.prepared.clear();
    this.player.release();
  }

  /** 上游 pauseReadAloud：先切暂停态，再停播放器（保留已合成的文件）。 */
  pauseReadAloud(abandonFocus: boolean = true): void {
    super.pauseReadAloud(abandonFocus);
    this.player.pause();
  }

  /** 上游 resumeReadAloud：已装载就续播，否则从当前句重新合成起播。 */
  resumeReadAloud(): void {
    super.resumeReadAloud();
    if (this.loadedIndex === this.getNowSpeak() && this.player.getPositionMs() > 0) {
      this.player.resume();
      return;
    }
    const session: number = ++this.session;
    this.playIndex(this.getNowSpeak(), session);
  }

  /** 上游 IntentAction.nextParagraph：手动下一段。 */
  nextParagraph(): void {
    if (this.getContentList().length === 0) {
      return;
    }
    if (this.getNowSpeak() + 1 >= this.getContentList().length) {
      this.completeCurrentChapter();
      return;
    }
    this.playStop();
    this.setNowSpeak(this.getNowSpeak() + 1);
    this.setParagraphStartPos(0);
    this.upTtsProgress(this.progressAtNowSpeak());
    this.play();
  }

  /**
   * 上游 upSpeechRate：语速是合成参数，改设置只影响「下一次合成」，已在播的这句不重合成。
   * reset=true 时（设置页改完立刻听）按当前句重起。
   */
  upSpeechRate(reset: boolean): void {
    if (reset && !BaseReadAloudService.pause) {
      this.playStop();
      this.play();
    }
  }

  /** 上游 playByEventBus / onDestroy 那条清理路径。 */
  async dispose(): Promise<void> {
    this.playStop();
    await this.player.release();
    this.prepared.clear();
    this.source = null;
  }

  /** 自检用：当前是否已解析到源。 */
  hasSource(): boolean {
    return this.source !== null;
  }
}
