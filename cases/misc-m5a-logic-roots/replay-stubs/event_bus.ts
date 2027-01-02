// 边界替身：utils/AppEventBus（6 个事件名 + 同步订阅表；对应 Kotlin LiveEventBus 桩）。
export const APP_EVENT_ALOUD_STATE = 'aloud_state';
export const APP_EVENT_AUDIO_STATE = 'audioState';
export const APP_EVENT_AUDIO_PROGRESS = 'audioProgress';
export const APP_EVENT_AUDIO_SIZE = 'audioSize';
export const APP_EVENT_AUDIO_SUB_TITLE = 'audioSubTitle';
export const APP_EVENT_TTS_PROGRESS = 'ttsStart';

export class AppEventBus {
  private static listeners: Map<string, Array<() => void>> = new Map();

  static subscribe(type: string, listener: () => void): () => void {
    const list = AppEventBus.listeners.get(type);
    if (list === undefined) {
      AppEventBus.listeners.set(type, [listener]);
    } else {
      list.push(listener);
    }
    return (): void => {
      const current = AppEventBus.listeners.get(type);
      if (current !== undefined) {
        const index = current.indexOf(listener);
        if (index >= 0) {
          current.splice(index, 1);
        }
      }
    };
  }

  static post(type: string): void {
    const list = AppEventBus.listeners.get(type);
    if (list !== undefined) {
      for (const listener of list.slice()) {
        listener();
      }
    }
  }

  static clear(): void {
    AppEventBus.listeners.clear();
  }
}
