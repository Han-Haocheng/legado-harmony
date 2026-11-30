import { MangaLocalOcrEngine, MangaOcrModelState } from '../model/manga/MangaOcrEngine';

/**
 * MangaOcrModelGateway —— 上游 domain/gateway/MangaOcrModelGateway.kt（14 行，4 个成员）逐项复刻。
 * 上游注释（语义要保留）：可选的端侧模型集；**翻译过程中不会隐式触发下载**。
 * 形态差异同 MangaInpaintModelGateway（属性型 StateFlow -> readonly + subscribe）。
 */
export interface MangaOcrModelGateway {
  /** 上游 val state: StateFlow<Map<MangaLocalOcrEngine, MangaOcrModelState>> */
  readonly state: Map<string, MangaOcrModelState>;

  /** 上游 suspend fun refresh() */
  refresh(): Promise<void>;

  /** 上游 suspend fun download(engine) */
  download(engine: MangaLocalOcrEngine): Promise<void>;

  /** 上游 suspend fun delete(engine) */
  delete(engine: MangaLocalOcrEngine): Promise<void>;

  /** 状态变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void;
}
