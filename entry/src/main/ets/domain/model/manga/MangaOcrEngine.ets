/**
 * MangaOcrEngine —— 上游 domain/model/manga/MangaOcrEngine.kt（30 行）逐项复刻。
 *
 * 形态差异：enum class 带属性 -> ArkTS enum 不允许带方法与属性，downloadable / sourceLanguages 落成同文件导出函数
 * （名字加前缀，语义 1:1）。
 */

export enum MangaLocalOcrEngine {
  ML_KIT, PADDLE_V5, PADDLE_V6_SMALL, PADDLE_V6_MEDIUM, PADDLE_V6_MANGA,
  PADDLE_V5_KOREAN, PADDLE_V5_ESLAV, PADDLE_V6_TINY
}

/** 上游 val downloadable: Boolean get() = this != ML_KIT */
export function mangaLocalOcrEngineDownloadable(engine: MangaLocalOcrEngine): boolean {
  return engine !== MangaLocalOcrEngine.ML_KIT;
}

/** 上游 val sourceLanguages: List<String> */
export function mangaLocalOcrEngineSourceLanguages(engine: MangaLocalOcrEngine): string[] {
  switch (engine) {
    case MangaLocalOcrEngine.ML_KIT: return ['ja', 'zh', 'ko', 'en'];
    case MangaLocalOcrEngine.PADDLE_V5_KOREAN: return ['ko', 'en'];
    case MangaLocalOcrEngine.PADDLE_V5_ESLAV: return ['ru', 'uk', 'be', 'bg', 'en'];
    case MangaLocalOcrEngine.PADDLE_V6_TINY: return ['zh', 'en'];
    case MangaLocalOcrEngine.PADDLE_V6_MANGA: return ['ja'];
    default: return ['ja', 'zh', 'en'];
  }
}

export enum MangaOcrModelPhase { CHECKING, MISSING, DOWNLOADING, READY, FAILED }

export class MangaOcrModelState {
  readonly phase: MangaOcrModelPhase;
  readonly downloadedBytes: number;
  readonly totalBytes: number;
  readonly error: string | null;

  constructor(phase: MangaOcrModelPhase = MangaOcrModelPhase.CHECKING, downloadedBytes: number = 0,
    totalBytes: number = 0, error: string | null = null) {
    this.phase = phase;
    this.downloadedBytes = downloadedBytes;
    this.totalBytes = totalBytes;
    this.error = error;
  }
}
