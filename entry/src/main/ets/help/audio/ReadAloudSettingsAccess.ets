/**
 * 朗读设置的读取入口（薄适配层）。
 *
 * 设置模型与存储都归 W6：
 *   - 数据类与键名：help/config/settings/ReadAloudSettings.ets（36 字段，按 PreferKey 逐键读写）
 *   - 运行时快照与变更通知：help/config/AppConfigStore.ets（AppConfigStore.preferences / subscribe）
 *   - 定时换算：help/config/settings/PlaybackTimer.ets
 *
 * 这一层只做三件事，不复制任何模型：
 *   1. 把 ReadAloudSettings.read(prefs) 包成朗读侧习惯的 currentSettings 读取；
 *   2. 把 AppConfigStore.subscribe 的变化折算成「新设置对象」回调；
 *   3. 未初始化（headless/测试/启动早期）时给一份默认值兜底，并允许测试注入，
 *      避免朗读侧因为「设置还没 init」直接抛错。
 *
 * 上游对照：domain/gateway/ReadAloudSettingsGateway（currentSettings + settings Flow + update）。
 * 写入走 W6 的 AppConfigStore.put*（读侧立即生效、异步落盘），本层不提供 update(transform)，
 * 因为设置页归属 W6，朗读侧只读。
 */
import { AppConfigStore } from '../config/AppConfigStore';
import { ReadAloudSettings } from '../config/settings/ReadAloudSettings';

export type ReadAloudSettingsListener = (settings: ReadAloudSettings) => void;

export class ReadAloudSettingsAccess {
  private static instance: ReadAloudSettingsAccess | null = null;

  /** AppConfigStore 未初始化时的兜底值（默认值 = 上游构造默认值）。 */
  private fallback: ReadAloudSettings = new ReadAloudSettings();
  /** 未初始化期间的本地订阅者：init 之后由 AppConfigStore 接管。 */
  private offlineListeners: ReadAloudSettingsListener[] = [];
  private storeUnsubscribe: (() => void) | null = null;

  static shared(): ReadAloudSettingsAccess {
    if (ReadAloudSettingsAccess.instance === null) {
      ReadAloudSettingsAccess.instance = new ReadAloudSettingsAccess();
    }
    return ReadAloudSettingsAccess.instance;
  }

  /** 测试/headless 注入兜底值（不写存储）。 */
  setFallback(settings: ReadAloudSettings): void {
    this.fallback = settings;
  }

  get isStoreReady(): boolean {
    return AppConfigStore.initialized;
  }

  /** 上游 ReadAloudSettingsGateway.currentSettings。 */
  get currentSettings(): ReadAloudSettings {
    if (!AppConfigStore.initialized) {
      return this.fallback;
    }
    return ReadAloudSettings.read(AppConfigStore.preferences);
  }

  /**
   * 上游 ReadAloudSettingsGateway.settings（Flow）：设置变化后把「读出来的新对象」交给订阅者。
   * 返回取消订阅函数。
   */
  subscribe(listener: ReadAloudSettingsListener): () => void {
    if (!AppConfigStore.initialized) {
      this.offlineListeners.push(listener);
      return () => {
        const index: number = this.offlineListeners.indexOf(listener);
        if (index >= 0) {
          this.offlineListeners.splice(index, 1);
        }
      };
    }
    return AppConfigStore.subscribe(() => {
      listener(this.currentSettings);
    });
  }

  /** 设置存储就绪后调用一次：把离线期间的订阅者接到 AppConfigStore 上。 */
  attachStore(): void {
    if (!AppConfigStore.initialized || this.storeUnsubscribe !== null) {
      return;
    }
    const offline: ReadAloudSettingsListener[] = this.offlineListeners;
    this.offlineListeners = [];
    this.storeUnsubscribe = AppConfigStore.subscribe(() => {
      const current: ReadAloudSettings = this.currentSettings;
      for (const listener of offline) {
        listener(current);
      }
    });
  }
}