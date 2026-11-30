import { CloudTtsEngine } from '../model/readaloud/CloudTtsModels';

/**
 * CloudTtsEngineGateway —— 上游 domain/gateway/CloudTtsEngineGateway.kt（12 行，5 个方法）逐项复刻。
 *
 * 形态差异：fun observeAll(): Flow<List<CloudTtsEngine>> -> Promise<CloudTtsEngine[]>（方法型 Flow 取快照）；
 * suspend -> async。引擎模型见 domain/model/readaloud/CloudTtsModels.ets（CloudTtsEngine）。
 */
export interface CloudTtsEngineGateway {
  /** 上游 fun observeAll(): Flow<List<CloudTtsEngine>> */
  observeAll(): Promise<CloudTtsEngine[]>;

  /** 上游 suspend fun getAll(): List<CloudTtsEngine> */
  getAll(): Promise<CloudTtsEngine[]>;

  /** 上游 suspend fun get(id: String): CloudTtsEngine? */
  get(id: string): Promise<CloudTtsEngine | null>;

  /** 上游 suspend fun upsert(engine: CloudTtsEngine) */
  upsert(engine: CloudTtsEngine): Promise<void>;

  /** 上游 suspend fun delete(engine: CloudTtsEngine) */
  delete(engine: CloudTtsEngine): Promise<void>;
}
