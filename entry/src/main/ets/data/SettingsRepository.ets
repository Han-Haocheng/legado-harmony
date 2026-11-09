import { ReadConfig } from '../model/ReadConfig';

/**
 * 阅读设置存储契约。实现见 data/SettingsRepositoryImpl.ets。
 */
export interface SettingsRepository {
  loadReadConfig(): Promise<ReadConfig>;

  saveReadConfig(config: ReadConfig): Promise<void>;
}
