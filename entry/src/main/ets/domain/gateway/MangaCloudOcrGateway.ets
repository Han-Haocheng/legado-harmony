import { MangaCloudOcrConfig, MangaCloudOcrProvider } from '../model/manga/MangaCloudOcr';

/**
 * MangaCloudOcrGateway —— 上游 domain/gateway/MangaCloudOcrGateway.kt（12 行，3 个方法）逐项复刻。
 * 形态差异：fun observe(...): Flow<X> -> Promise<X>（一次性快照，Flow 方法与属性分开处理：
 * 方法与属性各自的映射口径见 MangaInpaintModelGateway 的说明）；suspend -> async。
 */
export interface MangaCloudOcrGateway {
  /** 上游 fun observe(provider): Flow<MangaCloudOcrConfig> */
  observe(provider: MangaCloudOcrProvider): Promise<MangaCloudOcrConfig>;

  /** 上游 suspend fun get(provider): MangaCloudOcrConfig */
  get(provider: MangaCloudOcrProvider): Promise<MangaCloudOcrConfig>;

  /** 上游 suspend fun update(provider, transform: (MangaCloudOcrConfig) -> MangaCloudOcrConfig) */
  update(provider: MangaCloudOcrProvider,
    transform: (config: MangaCloudOcrConfig) => MangaCloudOcrConfig): Promise<void>;
}
