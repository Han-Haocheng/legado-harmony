/**
 * 播放胶囊网关的最小替身 —— 上游 domain/gateway/PlaybackCapsuleGateway.kt。
 *
 * 可证范围＝调用序列与时机与上游一致（Coordinator:169/172）
 * 失效范围＝无胶囊界面/无通知/无悬浮窗，用户看不到任何胶囊
 *
 * 上游接口（AudioPlayCoordinator.kt:169/172 调用点）：
 *  - prepareAudioBook(bookUrl)：进入播放页时预热胶囊
 *  - clearPreparedAudioBook(bookUrl)：停止播放/切书时清胶囊
 * 本端没有胶囊 UI（悬浮窗/通知栏胶囊都未移植），因此只保留调用序列与统一日志：
 * 调用方（Coordinator.prepareBook/stop）的调用时机与顺序与上游一致，便于后续接入真实胶囊时零改动。
 */
import { Logger } from '../../utils/AppLog';

export class PlaybackCapsuleGateway {
  private static readonly TAG: string = 'PlaybackCapsuleGateway';

  /** 上游 prepareAudioBook(bookUrl)：预热胶囊（本端仅记录调用） */
  prepareAudioBook(bookUrl: string): void {
    Logger.info(PlaybackCapsuleGateway.TAG + ': prepareAudioBook bookUrl=' + bookUrl);
  }

  /** 上游 clearPreparedAudioBook(bookUrl)：清理胶囊（本端仅记录调用） */
  clearPreparedAudioBook(bookUrl: string): void {
    Logger.info(PlaybackCapsuleGateway.TAG + ': clearPreparedAudioBook bookUrl=' + bookUrl);
  }
}
