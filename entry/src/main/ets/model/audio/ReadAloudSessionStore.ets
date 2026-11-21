import {
  ReadAloudPlaybackInfo,
  ReadAloudSessionState,
  ReadAloudSessionStatus,
} from './ReadAloudTypes';

/**
 * 朗读会话状态（进程内唯一真源）。
 *
 * 上游对照：model/ReadAloudSessionStore.kt（45 行，逐方法搬运）。
 *
 * 平台边界：上游用 MutableStateFlow<ReadAloudSessionState> + copy() 更新，ArkTS 没有那么
 * 一套 Flow；这里用「当前值 + 订阅回调」表达同一语义：
 *   - state            ↔ asStateFlow() 的当前值
 *   - subscribe(fn)    ↔ collect{ }（只有值真的变化才回调）
 *   - update*(...)     ↔ _state.update { it.copy(...) }
 * 读取方不持有副本，改状态只能走本类方法，这一点与上游一致。
 */
export type ReadAloudSessionListener = (state: ReadAloudSessionState) => void;

export class ReadAloudSessionStore {
  private stateValue: ReadAloudSessionState = new ReadAloudSessionState();
  private listeners: ReadAloudSessionListener[] = [];

  /** 上游 asStateFlow()：当前快照。 */
  get state(): ReadAloudSessionState {
    return this.stateValue;
  }

  /** 上游 collect{ }：订阅后续变化，返回取消订阅函数。 */
  subscribe(listener: ReadAloudSessionListener): () => void {
    this.listeners.push(listener);
    return () => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) {
        this.listeners.splice(index, 1);
      }
    };
  }

  private emit(): void {
    for (const listener of this.listeners) {
      listener(this.stateValue);
    }
  }

  setStatus(status: ReadAloudSessionStatus): void {
    if (this.stateValue.status === status) {
      return;
    }
    this.stateValue.status = status;
    this.emit();
  }

  updatePlayback(playback: ReadAloudPlaybackInfo): void {
    this.stateValue.playback = playback;
    this.emit();
  }

  updateTimer(minutes: number): void {
    if (this.stateValue.timerMinutes === minutes) {
      return;
    }
    this.stateValue.timerMinutes = minutes;
    this.emit();
  }

  updateTimerChapters(chapters: number): void {
    if (this.stateValue.timerChapters === chapters) {
      return;
    }
    this.stateValue.timerChapters = chapters;
    this.emit();
  }

  /** 用户手动导航（翻页/跳章/拖动进度）导致页面脱离朗读位置。 */
  detachReadAloudFollow(): void {
    if (!this.stateValue.followReadAloudPosition) {
      return;
    }
    this.stateValue.followReadAloudPosition = false;
    this.emit();
  }

  /** 回到朗读位置或新朗读会话开始时恢复跟随。 */
  restoreReadAloudFollow(): void {
    if (this.stateValue.followReadAloudPosition) {
      return;
    }
    this.stateValue.followReadAloudPosition = true;
    this.emit();
  }

  stop(): void {
    this.stateValue = new ReadAloudSessionState();
    this.emit();
  }
}

/** 上游：Service 生命周期里只建一份；ArkTS 侧同样进程内单例。 */
export const readAloudSessionStore: ReadAloudSessionStore = new ReadAloudSessionStore();
