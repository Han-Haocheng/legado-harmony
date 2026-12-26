/**
 * ReadAloudSessionState —— 上游 domain/model/readaloud/ReadAloudSessionState.kt（16 行）逐项复刻。
 *
 * 形态差异：Kotlin enum ReadAloudSessionStatus -> ArkTS const 对象 + type；
 * data class -> ArkTS class（默认值与上游一致）。
 * 类型来源：ReadAloudPlaybackInfo 在 model/audio/ReadAloudTypes.ets（上游同文件族）。
 */
import { ReadAloudPlaybackInfo } from '../../../model/audio/ReadAloudTypes';

/** 上游 enum ReadAloudSessionStatus。 */
export const ReadAloudSessionStatus = {
  Idle: 'Idle',
  Playing: 'Playing',
  Paused: 'Paused',
} as const;
export type ReadAloudSessionStatus = typeof ReadAloudSessionStatus[keyof typeof ReadAloudSessionStatus];

/** 上游 data class ReadAloudSessionState（默认值逐字段一致）。 */
export class ReadAloudSessionState {
  status: ReadAloudSessionStatus = ReadAloudSessionStatus.Idle;
  playback: ReadAloudPlaybackInfo = new ReadAloudPlaybackInfo();
  timerMinutes: number = 0;
  timerChapters: number = 0;
  /** 朗读位置是否跟随当前显示页；用户手动翻页/跳章后脱离，回到朗读位置或新会话时恢复。 */
  followReadAloudPosition: boolean = true;
}
