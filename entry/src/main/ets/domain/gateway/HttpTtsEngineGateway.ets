import { TtsEngineDescriptor } from '../model/readaloud/TtsCatalogModels';

/**
 * HttpTtsEngineGateway —— 上游 domain/gateway/HttpTtsEngineGateway.kt（8 行，1 个方法）逐项复刻。
 *
 * 形态差异：Flow<List<T>> -> Promise<T[]>（一次性快照，沿用本仓数据层约定）。
 */
export interface HttpTtsEngineGateway {
  /** 上游 fun observeAll(): Flow<List<TtsEngineDescriptor>> */
  observeAll(): Promise<TtsEngineDescriptor[]>;
}
