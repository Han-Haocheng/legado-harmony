import { MangaInpaintEngine, MangaInpaintModelState } from '../model/manga/MangaInpaintEngine';

/**
 * MangaInpaintModelGateway —— 上游 domain/gateway/MangaInpaintModelGateway.kt（14 行，4 个成员）逐项复刻。
 * 上游注释（语义要保留）：显式模型管理——选中某个引擎**不会**触发下载。
 *
 * 形态差异：val state: StateFlow<Map<K, V>> -> readonly 属性 + subscribe（与 settings 类 gateway 同构；
 * 结论性的规则：**属性型 Flow/StateFlow 映射为 readonly + subscribe，方法型 Flow 映射为 Promise 快照**）；
 * Map<K, V> -> Map<string, MangaInpaintModelState>（K 是引擎常量值）；suspend -> async。
 */
export interface MangaInpaintModelGateway {
  /** 上游 val state: StateFlow<Map<MangaInpaintEngine, MangaInpaintModelState>> */
  readonly state: Map<string, MangaInpaintModelState>;

  /** 上游 suspend fun refresh() */
  refresh(): Promise<void>;

  /** 上游 suspend fun download(engine) */
  download(engine: MangaInpaintEngine): Promise<void>;

  /** 上游 suspend fun delete(engine) */
  delete(engine: MangaInpaintEngine): Promise<void>;

  /** 状态变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void;
}
