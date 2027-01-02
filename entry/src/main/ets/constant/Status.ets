/**
 * 播放状态常量（逻辑层 1:1）。上游：app/src/main/java/io/legado/app/constant/Status.kt（6 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游 `object Status`：STOP=0、PLAY=1、PAUSE=3（上游没有 2，原样保留）。
 * 同 PR 收口：原先内联在 service/audio/AudioPlayService.ets 的 AudioPlayStatus 类删除，改为统一引用本文件。
 */
export class Status {
  /** 停止（上游 Status.STOP） */
  static readonly STOP: number = 0;
  /** 播放中（上游 Status.PLAY） */
  static readonly PLAY: number = 1;
  /** 暂停（上游 Status.PAUSE；上游取值是 3） */
  static readonly PAUSE: number = 3;
}
