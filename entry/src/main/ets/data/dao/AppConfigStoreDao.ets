import { ReadBookConfig } from '../../help/config/ReadBookConfig';

/**
 * 阅读设置存储契约。实现见 data/AppConfigStoreDaoImpl.ets。
 */
export interface AppConfigStoreDao {
  loadReadConfig(): Promise<ReadBookConfig>;

  saveReadConfig(config: ReadBookConfig): Promise<void>;
}
