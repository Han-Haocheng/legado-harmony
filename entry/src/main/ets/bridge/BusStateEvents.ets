/*
 * BusStateEvents.ets —— 长会话状态 topic 的桥侧上行（issue #571 批 4c）。
 *
 * 两个 bridge 原生 topic（ArkTS 状态 → Dart 事件）：
 *   - readaloud.state：订阅 readAloudSessionStore（朗读会话唯一真源）→ publishTopic('readaloud.state', …)；
 *   - audio.state：audio.control 持单一 AudioPlayViewModel，订阅 vm.subscribeState → publishTopic('audio.state', …)
 *     （订阅挂在 ControlMethods 建 VM 处）。
 * 帧复用 4a 的 {topic, seq, payload, done, error}：状态推送恒 done=false / error=null（无 run 终态）。
 */
import { ReadAloudSessionState } from '../model/audio/ReadAloudTypes';
import { readAloudSessionStore } from '../model/audio/ReadAloudSessionStore';
import { BusMap } from './BusSpec';
import { BusSubscriptions, READALOUD_STATE_TOPIC } from './BusSubscriptions';

/**
 * readaloud.state 帧载荷：会话真源可得字段。
 * status/chapterIndex/chapterPosition/paragraphText 为主字段（paragraphText = state.playback.text），
 * 另带章节标题/长度/定时/是否跟随阅读位置（同一 state 实体的其余字段）。
 */
export function readAloudStatePayload(state: ReadAloudSessionState): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('status', state.status);
  payload.set('chapterIndex', state.playback.chapterIndex);
  payload.set('chapterPosition', state.playback.chapterPosition);
  payload.set('paragraphText', state.playback.text);
  payload.set('chapterTitle', state.playback.chapterTitle);
  payload.set('chapterLength', state.playback.chapterLength);
  payload.set('timerMinutes', state.timerMinutes);
  payload.set('timerChapters', state.timerChapters);
  payload.set('followReadAloudPosition', state.followReadAloudPosition);
  return payload;
}

export class BusStateEvents {
  private static readAloudAttached: boolean = false;

  /** 幂等挂载：BusChannels.attach 调一次，readaloud.control 入口再调一次兜底 */
  static ensureAttached(): void {
    if (BusStateEvents.readAloudAttached) {
      return;
    }
    BusStateEvents.readAloudAttached = true;
    readAloudSessionStore.subscribe((state: ReadAloudSessionState): void => {
      BusSubscriptions.publishTopic(READALOUD_STATE_TOPIC, readAloudStatePayload(state));
    });
  }
}
