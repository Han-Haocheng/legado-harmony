import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { ConfigPrefStore } from '../../help/config/ConfigPrefs';

/**
 * 设置存储契约。实现见 data/AppConfigStoreDaoImpl.ets（HarmonyOS Preferences）。
 *
 * 两套面：
 *  1. ConfigPrefStore —— W6 配置体系的通用键值端口（上游是 Preferences 任意 key），
 *     AppConfigStore.init(store) 拿的就是这两个方法；
 *  2. loadReadConfig / saveReadConfig —— 阅读设置的整份 JSON 读写（本端早期形态，保留）。
 */
export interface AppConfigStoreDao extends ConfigPrefStore {
  loadReadConfig(): Promise<ReadBookConfig>;

  saveReadConfig(config: ReadBookConfig): Promise<void>;
}
