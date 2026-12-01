/**
 * MangaInpaintEngine —— 上游 domain/model/manga/MangaInpaintEngine.kt（37 行）逐项复刻。
 *
 * 上游枚举语义：BUILTIN 是内置纯像素擦字（core/full 都有）；MI_GAN / LAMA 是 ONNX 模型擦字（仅 full）。
 * 旧存档里写作 `LOCAL`，上游用 @JsonNames("LOCAL") 兼容；本端没有该注解（无反序列化层），迁移时由解码层负责。
 *
 * 形态差异：enum 属性 usesModel / downloadable / cacheIdentity -> 同文件导出函数。
 */

export enum MangaInpaintEngine { BUILTIN, MI_GAN, LAMA }

/** 上游 val usesModel: Boolean get() = this != BUILTIN */
export function mangaInpaintEngineUsesModel(engine: MangaInpaintEngine): boolean {
  return engine !== MangaInpaintEngine.BUILTIN;
}

/** 上游 val downloadable: Boolean get() = usesModel */
export function mangaInpaintEngineDownloadable(engine: MangaInpaintEngine): boolean {
  return mangaInpaintEngineUsesModel(engine);
}

/** 上游 val cacheIdentity: String get() = "$name-v1"（权重/张量契约/预处理变更时递增） */
export function mangaInpaintEngineCacheIdentity(engine: MangaInpaintEngine): string {
  return MangaInpaintEngine[engine] + '-v1';
}

export enum MangaInpaintModelPhase { CHECKING, MISSING, DOWNLOADING, READY, FAILED }

export class MangaInpaintModelState {
  readonly phase: MangaInpaintModelPhase;
  readonly downloadedBytes: number;
  readonly totalBytes: number;
  readonly error: string | null;

  constructor(phase: MangaInpaintModelPhase = MangaInpaintModelPhase.CHECKING, downloadedBytes: number = 0,
    totalBytes: number = 0, error: string | null = null) {
    this.phase = phase;
    this.downloadedBytes = downloadedBytes;
    this.totalBytes = totalBytes;
    this.error = error;
  }
}
