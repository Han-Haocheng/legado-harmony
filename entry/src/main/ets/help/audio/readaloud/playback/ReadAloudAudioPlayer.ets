/**
 * 朗读音频播放器（AVPlayer 包装）。
 *
 * 上游对照：HttpReadAloudService 里的 ExoPlayer（连播队列 + 媒体时钟 + 音效轨）。
 * 本端只搬「播放/暂停/停止/播完回调/错误回调」这几件事，播放单元 = 一句合成好的缓存文件：
 *   ExoPlayer 的 MediaItem 队列 -> 这里由 HttpReadAloudService 逐句 load+play；
 *   媒体时钟定位（scheduleCueSounds）-> 未搬（音效轨 P3）。
 *
 * 平台事实（SDK 26 实测）：
 *  - AVPlayer 只吃 url（http/https）或 fd://（本地文件），不吃内存字节；所以合成必须先落盘；
 *  - audioRendererInfo 只能在 initialized 状态设置，且 usage 必须给 StreamUsage；
 *    听书用 STREAM_USAGE_AUDIOBOOK(12)，后台播放要求接入 AVSession + 长时任务（见 ReadAloudBackgroundTask）；
 *  - 状态机：idle -(url)-> initialized -(prepare)-> prepared -(play)-> playing -(自然播完)-> completed。
 *
 * 这里每句重建一个 AVPlayer 实例：AVPlayer 换源要走 reset() 回 idle，重建同样干净，
 * 而且句间本来就有合成等待。不持有跨句播放器状态，避免状态机残留导致「第二句不响」。
 */
import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../../../../utils/AppLog';

export interface ReadAloudAudioPlayerListener {
  /** 一句播完（自然结束）。 */
  onComplete: () => void;
  /** 播放失败（含文件打开失败、解码失败、状态机错误）。 */
  onError: (message: string) => void;
}

export class ReadAloudAudioPlayer {
  private static readonly TAG: string = 'ReadAloudAudioPlayer';

  private player: media.AVPlayer | null = null;
  private file: fs.File | null = null;
  private listener: ReadAloudAudioPlayerListener | null = null;
  private playing: boolean = false;
  /** 每次加载递增：旧实例迟到的回调按会话号丢弃。 */
  private generation: number = 0;

  setListener(listener: ReadAloudAudioPlayerListener): void {
    this.listener = listener;
  }

  isPlaying(): boolean {
    return this.playing;
  }

  getPositionMs(): number {
    const player = this.player;
    if (player === null) {
      return 0;
    }
    return player.currentTime;
  }

  /**
   * 播放一个本地音频文件；返回是否成功起播（失败时 listener.onError 已被调用）。
   * 用法：await player.playFile(path) -> 播完 listener.onComplete()。
   */
  async playFile(path: string): Promise<boolean> {
    await this.release();
    const generation: number = ++this.generation;
    try {
      const file: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
      this.file = file;
      const player: media.AVPlayer = await media.createAVPlayer();
      this.player = player;
      this.registerEvents(player, generation);
      // 设置 fd:// 触发 idle -> initialized；audioRendererInfo 必须在这之后、prepare 之前设。
      player.url = 'fd://' + file.fd.toString();
      return true;
    } catch (e) {
      const error = e as BusinessError;
      this.reportError('打开音频失败 code=' + error.code.toString() + ' message=' + error.message);
      await this.release();
      return false;
    }
  }

  /**
   * 直接播放网络音频 URL（流式直读，streamReadAloudAudio）。
   *
   * 上游走 ExoPlayer 的 InputStream；AVPlayer 只接受 URL/fd，正好能把「边下边播」这条路
   * 用 URL 表达出来：不落盘、秒起播。限制：只能 GET；需要自定义 header 时用
   * createMediaSourceWithUrl 带 headers；需要 POST/签名的源退回文件合成（见服务侧分支）。
   */
  async playUrl(url: string, headers: Record<string, string> | null): Promise<boolean> {
    await this.release();
    const generation: number = ++this.generation;
    try {
      const player: media.AVPlayer = await media.createAVPlayer();
      this.player = player;
      this.registerEvents(player, generation);
      if (headers !== null) {
        const mediaSource: media.MediaSource = media.createMediaSourceWithUrl(url, headers);
        await player.setMediaSource(mediaSource);
      } else {
        player.url = url;
      }
      return true;
    } catch (e) {
      const error = e as BusinessError;
      this.reportError('打开网络音频失败 code=' + error.code.toString() + ' message=' + error.message);
      await this.release();
      return false;
    }
  }

  private registerEvents(player: media.AVPlayer, generation: number): void {
    player.on('stateChange', (state: media.AVPlayerState, reason: media.StateChangeReason) => {
      if (generation !== this.generation) {
        return;
      }
      if (state === 'initialized') {
        this.applyRendererInfo(player);
        player.prepare().catch((e: BusinessError) => {
          this.reportError('prepare 失败 ' + e.message);
        });
        return;
      }
      if (state === 'prepared') {
        player.play().catch((e: BusinessError) => {
          this.reportError('play 失败 ' + e.message);
        });
        return;
      }
      if (state === 'playing') {
        this.playing = true;
        return;
      }
      if (state === 'paused') {
        this.playing = false;
        return;
      }
      if (state === 'completed') {
        this.playing = false;
        const listener = this.listener;
        if (listener !== null) {
          listener.onComplete();
        }
        return;
      }
      if (state === 'error') {
        this.playing = false;
        Logger.error(ReadAloudAudioPlayer.TAG + ': 状态机进入 error, reason=' + reason.toString());
        return;
      }
    });
    player.on('error', (error: BusinessError) => {
      if (generation !== this.generation) {
        return;
      }
      this.reportError('播放错误 code=' + error.code.toString() + ' message=' + error.message);
    });
  }

  /** 听书流类型：STREAM_USAGE_AUDIOBOOK（12）。后台播放还需 AVSession + 长时任务。 */
  private applyRendererInfo(player: media.AVPlayer): void {
    const info: audio.AudioRendererInfo = {
      usage: audio.StreamUsage.STREAM_USAGE_AUDIOBOOK,
      rendererFlags: 0
    };
    player.audioRendererInfo = info;
  }

  pause(): void {
    const player = this.player;
    if (player === null || !this.playing) {
      return;
    }
    player.pause().catch((e: BusinessError) => {
      Logger.error(ReadAloudAudioPlayer.TAG + ': pause 失败 ' + e.message);
    });
    this.playing = false;
  }

  resume(): void {
    const player = this.player;
    if (player === null || this.playing) {
      return;
    }
    player.play().catch((e: BusinessError) => {
      Logger.error(ReadAloudAudioPlayer.TAG + ': resume 失败 ' + e.message);
    });
  }
  
  /** 停止并释放当前句（换句/暂停/停止朗读都走这里）。 */
  /**
   * 定位（听书用）。AVPlayer.seek 是异步的，这里不等待：调用方只关心指令已发出，
   * 实际位置以 onProgress(seekDone) 与 getPositionMs() 为准。
   */
  seekTo(positionMs: number): void {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    try {
      // SDK 26：seek(timeMs, mode?): void（同步返回，进度回调里给 seekDone）
      player.seek(Math.max(0, Math.floor(positionMs)), media.SeekMode.SEEK_CLOSEST);
    } catch (e) {
      const error = e as BusinessError;
      Logger.error(ReadAloudAudioPlayer.TAG + ' seek 失败 code=' + error.code.toString());
    }
  }

  /**
   * 倍速（听书用，上游 AudioPlayService.upSpeed -> exoPlayer.setPlaybackSpeed）。
   * AVPlayer 只接受 PlaybackSpeed 枚举，这里做「最近档位」映射：0.5/0.75/1.0/1.25/1.75/2.0。
   * 上游接受任意 Float；本端受限：非这些档位会被吸附到最近档（可证=档位映射表；失效=任意倍速）。
   */
  setSpeed(speed: number): void {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    try {
      player.setSpeed(ReadAloudAudioPlayer.toPlaybackSpeed(speed));
    } catch (e) {
      const error = e as BusinessError;
      Logger.error(ReadAloudAudioPlayer.TAG + ' setSpeed 失败 code=' + error.code.toString());
    }
  }

  /**
   * 音量（听书增益的替身）。上游用 LoudnessEnhancer(mB 增益)；AVPlayer 只有 0..1 线性音量，
   * 故这里只做衰减方向：volume = clamp(1 + gainMb / 6000, 0, 1)。
   * 可证：负增益→音量下降、0→1.0、正增益→封顶 1.0。
   * 失效：正增益的实际放大量、频响曲线、与系统音量/音效的叠加。
   */
  setVolume(volume: number): void {
    const player: media.AVPlayer | null = this.player;
    if (player === null) {
      return;
    }
    const clamped: number = Math.min(1, Math.max(0, volume));
    try {
      player.setVolume(clamped);
    } catch (e) {
      const error = e as BusinessError;
      Logger.error(ReadAloudAudioPlayer.TAG + ' setVolume 失败 code=' + error.code.toString());
    }
  }

  /** 倍速档位映射（供 AudioPlayService 与单测复用；上游无此表，C 类替身） */
  static toPlaybackSpeed(speed: number): media.PlaybackSpeed {
    // SDK 26 的枚举名是大写下划线（@ohos.multimedia.media.d.ts:6243-6328），共 10 档
    if (speed <= 0.25) {
      return media.PlaybackSpeed.SPEED_FORWARD_0_25_X;
    }
    if (speed < 0.625) {
      return media.PlaybackSpeed.SPEED_FORWARD_0_50_X;
    }
    if (speed < 0.875) {
      return media.PlaybackSpeed.SPEED_FORWARD_0_75_X;
    }
    if (speed < 1.125) {
      return media.PlaybackSpeed.SPEED_FORWARD_1_00_X;
    }
    if (speed < 1.375) {
      return media.PlaybackSpeed.SPEED_FORWARD_1_25_X;
    }
    if (speed < 1.625) {
      return media.PlaybackSpeed.SPEED_FORWARD_1_50_X;
    }
    if (speed < 1.875) {
      return media.PlaybackSpeed.SPEED_FORWARD_1_75_X;
    }
    if (speed < 2.5) {
      return media.PlaybackSpeed.SPEED_FORWARD_2_00_X;
    }
    return media.PlaybackSpeed.SPEED_FORWARD_3_00_X;
  }

  async release(): Promise<void> {
    this.generation++;
    const player = this.player;
    const file = this.file;
    this.player = null;
    this.file = null;
    this.playing = false;
    if (player !== null) {
      try {
        player.off('stateChange');
        player.off('error');
        await player.release();
      } catch (e) {
        Logger.error(ReadAloudAudioPlayer.TAG + ': release 失败 ' + (e as Error).message);
      }
    }
    if (file !== null) {
      try {
        fs.closeSync(file);
      } catch (e) {
        Logger.error(ReadAloudAudioPlayer.TAG + ': 关闭文件失败 ' + (e as Error).message);
      }
    }
  }

  private reportError(message: string): void {
    Logger.error(ReadAloudAudioPlayer.TAG + ': ' + message);
    const listener = this.listener;
    if (listener !== null) {
      listener.onError(message);
    }
  }
}
