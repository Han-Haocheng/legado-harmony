/**
 * MangaOcrOptions —— 上游 domain/model/manga/MangaOcrOptions.kt（50 行）逐项复刻。
 *
 * 形态差异：enum class MangaOcrDetectionProfile(val maxSide) -> enum + 导出函数 maxSide；
 * 计算属性 hasPreprocessing / customDetection -> getter；detectionThresholds 的 `?:` 回落保留。
 * 语义要点：null 阈值表示跟随所选模型自带 inference.yml 的默认值，不在此硬编码。
 */
import { MangaLocalOcrEngine, mangaLocalOcrEngineDownloadable } from './MangaOcrEngine';

export enum MangaOcrDetectionProfile { FAST, ACCURATE }

/** 上游 MangaOcrDetectionProfile.maxSide：FAST(960) / ACCURATE(1920) */
export function mangaOcrDetectionProfileMaxSide(profile: MangaOcrDetectionProfile): number {
  return profile === MangaOcrDetectionProfile.FAST ? 960 : 1920;
}

export class MangaOcrDetectionThresholds {
  readonly probability: number;
  readonly score: number;
  readonly unclip: number;

  constructor(probability: number, score: number, unclip: number) {
    this.probability = probability;
    this.score = score;
    this.unclip = unclip;
  }
}

export class MangaOcrOptions {
  readonly detectionProfile: MangaOcrDetectionProfile;
  readonly probabilityThreshold: number | null;
  readonly boxScoreThreshold: number | null;
  readonly unclipRatio: number | null;
  readonly upscale2x: boolean;
  readonly invert: boolean;
  readonly binarize: boolean;

  constructor(detectionProfile: MangaOcrDetectionProfile = MangaOcrDetectionProfile.FAST,
    probabilityThreshold: number | null = null, boxScoreThreshold: number | null = null,
    unclipRatio: number | null = null, upscale2x: boolean = false, invert: boolean = false,
    binarize: boolean = false) {
    this.detectionProfile = detectionProfile;
    this.probabilityThreshold = probabilityThreshold;
    this.boxScoreThreshold = boxScoreThreshold;
    this.unclipRatio = unclipRatio;
    this.upscale2x = upscale2x;
    this.invert = invert;
    this.binarize = binarize;
  }

  get hasPreprocessing(): boolean {
    return this.upscale2x || this.invert || this.binarize;
  }

  get customDetection(): boolean {
    return this.probabilityThreshold !== null || this.boxScoreThreshold !== null || this.unclipRatio !== null;
  }

  validate(): void {
    if (!(this.probabilityThreshold === null ||
      (this.probabilityThreshold >= 0.05 && this.probabilityThreshold <= 0.95))) {
      throw new Error('Invalid OCR probability threshold');
    }
    if (!(this.boxScoreThreshold === null || (this.boxScoreThreshold >= 0.05 && this.boxScoreThreshold <= 1))) {
      throw new Error('Invalid OCR component score threshold');
    }
    if (!(this.unclipRatio === null || (this.unclipRatio >= 0.5 && this.unclipRatio <= 3))) {
      throw new Error('Invalid OCR unclip ratio');
    }
  }

  detectionThresholds(engine: MangaLocalOcrEngine): MangaOcrDetectionThresholds {
    if (!mangaLocalOcrEngineDownloadable(engine)) {
      throw new Error('Detector thresholds require Paddle OCR');
    }
    this.validate();
    let defaults: MangaOcrDetectionThresholds;
    if (engine === MangaLocalOcrEngine.PADDLE_V5 || engine === MangaLocalOcrEngine.PADDLE_V5_KOREAN ||
      engine === MangaLocalOcrEngine.PADDLE_V5_ESLAV) {
      defaults = new MangaOcrDetectionThresholds(0.3, 0.6, 1.5);
    } else if (engine === MangaLocalOcrEngine.PADDLE_V6_TINY) {
      defaults = new MangaOcrDetectionThresholds(0.2, 0.4, 1.4);
    } else {
      defaults = new MangaOcrDetectionThresholds(0.2, 0.45, 1.4);
    }
    return new MangaOcrDetectionThresholds(
      this.probabilityThreshold === null ? defaults.probability : this.probabilityThreshold,
      this.boxScoreThreshold === null ? defaults.score : this.boxScoreThreshold,
      this.unclipRatio === null ? defaults.unclip : this.unclipRatio);
  }

  /** Preserve old cache identities when all effective options are unchanged. */
  analysisIdentity(paddle: boolean): string {
    let identity = '';
    if (this.hasPreprocessing) {
      identity += '|ocr-input-v1:' + this.upscale2x + ':' + this.invert + ':' + this.binarize;
    }
    if (paddle && (this.detectionProfile !== MangaOcrDetectionProfile.FAST || this.customDetection)) {
      identity += '|ocr-det-v1:' + MangaOcrDetectionProfile[this.detectionProfile] + ':' +
        this.probabilityThreshold + ':' + this.boxScoreThreshold + ':' + this.unclipRatio;
    }
    return identity;
  }
}
