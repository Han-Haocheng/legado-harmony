import { PlaybackCapsuleSource, PlaybackCapsuleState } from '../model/PlaybackCapsuleState';

/**
 * PlaybackCapsuleGateway —— 上游 domain/gateway/PlaybackCapsuleGateway.kt（16 行，6 个成员）逐项复刻。
 *
 * 形态差异：StateFlow<PlaybackCapsuleState> -> readonly 属性 + subscribe 回调；
 * 五个同步 fun -> Promise（与同批 gateway 一致）。
 * 上游注释（语义要保留）：prepareAudioBook 指「已加载但尚未启动服务」的有声书，
 * 作为可恢复的暂停会话；clearPreparedAudioBook 清掉这份预备态。
 */
export interface PlaybackCapsuleGateway {
  /** 上游 val state: StateFlow<PlaybackCapsuleState>（本端 getter + subscribe） */
  readonly state: PlaybackCapsuleState;

  /** 上游 fun setSessionAvailable(source: PlaybackCapsuleSource, available: Boolean) */
  setSessionAvailable(source: PlaybackCapsuleSource, available: boolean): Promise<void>;

  /** 上游 fun prepareAudioBook(bookUrl: String) */
  prepareAudioBook(bookUrl: string): Promise<void>;

  /** 上游 fun clearPreparedAudioBook(bookUrl: String) */
  clearPreparedAudioBook(bookUrl: string): Promise<void>;

  /** 上游 fun togglePause(source: PlaybackCapsuleSource) */
  togglePause(source: PlaybackCapsuleSource): Promise<void>;

  /** 上游 fun stop(source: PlaybackCapsuleSource) */
  stop(source: PlaybackCapsuleSource): Promise<void>;

  /** 状态变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void;
}
