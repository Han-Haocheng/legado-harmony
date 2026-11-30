import { MangaVisionModelState } from '../model/manga/MangaVisionModelState';

/**
 * MangaVisionModelGateway —— 上游 domain/gateway/MangaVisionModelGateway.kt（18 行，4 个成员）逐项复刻。
 *
 * 上游注释（语义要保留，全部保留）：这是气泡检测权重（RT-DETR）的管理入口；这些权重不属于任何 OCR 引擎——
 * 本地排版分组与 AI 锚点都用它，ML Kit 与 Paddle 两条路径共享。缺失时只损失排版分组质量
 * （降级为按文字块分组），因此 refresh 必须静默，下载/删除才报错。
 * 形态差异同 MangaInpaintModelGateway。
 */
export interface MangaVisionModelGateway {
  /** 上游 val state: StateFlow<MangaVisionModelState> */
  readonly state: MangaVisionModelState;

  /** 上游 suspend fun refresh()：失败静默（只降级分组质量，不打断阅读） */
  refresh(): Promise<void>;

  /** 上游 suspend fun download()：失败要报错 */
  download(): Promise<void>;

  /** 上游 suspend fun delete()：失败要报错 */
  delete(): Promise<void>;

  /** 状态变化订阅（替代上游 StateFlow.collect；返回取消订阅函数） */
  subscribe(listener: () => void): () => void;
}
