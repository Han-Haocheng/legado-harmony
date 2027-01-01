/**
 * MangaSettingsRelevance —— 上游 domain/model/manga/MangaSettingsRelevance.kt（192 行，4 个类型）逐项复刻。
 *
 * 形态差异：enum class -> enum；data class -> class；Map/groupBy -> Map 手工聚合（保持同序：按字段出现顺序）；
 * `fun of(settings, capabilities, stored = settings)` 的默认参数在 ArkTS 里用可选参数表达，未传时取 settings；
 * 上游 `inpaintEngine.usesModel` 属性 -> 同目录 MangaInpaintEngine.ets 的导出函数 mangaInpaintEngineUsesModel。
 */
import { MangaBubbleSource, MangaComposition, MangaLocator, MangaTranslationSettings } from './MangaTranslation';
import { mangaInpaintEngineUsesModel } from './MangaInpaintEngine';
import {
  MangaCompositionAiImage, MangaCompositionLocalLayout, MangaCompositionLocalOverlay,
  MangaRecognitionAiVision, MangaRecognitionCloudOcr, MangaRecognitionLocalOcr,
  MangaTranslationPipeline, MangaTranslationStepFollowSettings, MangaTranslationStepGoogle
} from './MangaTranslationPipeline';

/**
 * 产物能做什么：只回答"有没有"，不回答"怎么表现"。
 * 界面据此把本产物跑不了的档位列出来但置灰，并在显示名上标注来源。
 */
export class MangaProductCapabilities {
  readonly localEngine: boolean;

  constructor(localEngine: boolean = true) {
    this.localEngine = localEngine;
  }

  get onDeviceOcr(): boolean {
    return this.localEngine;
  }

  get onDeviceBubble(): boolean {
    return this.localEngine;
  }

  get modelDownload(): boolean {
    return this.localEngine;
  }
}

/** Settings that a different choice elsewhere can silence. */
export enum MangaSettingField {
  LOCATOR, SOURCE_LANGUAGE, TARGET_LANGUAGE, COMPOSITION,
  OCR_MODEL, LOCAL_OCR_ENGINE, CLOUD_OCR, OCR_OPTIONS,
  TEXT_ENGINE, TEXT_MODEL, REASONING_LEVEL, RETRY_COUNT,
  INPAINT_ENGINE, BUBBLE_SOURCE, IMAGE_MODEL, IMAGE_EDIT_PATH,
  FONT_SCALE, GEOMETRY_DIAGNOSTICS
}

/** Why a stored value currently has no effect, or cannot be honored by this product. */
export enum MangaSettingReason {
  /** Whole page is redrawn by an image model: recognition and text translation are skipped. */
  PAGE_EDIT_OWNS_PAGE,
  /** `PATCH` keeps the original lettering, so nothing is erased. */
  SOURCE_TEXT_KEPT,
  /** The composite is produced by an image model, so the local layout stage is skipped. */
  AI_IMAGE_OWNS_COMPOSITION,
  /** Local layout never asks an image model for an edit. */
  LOCAL_COMPOSITION,
  RECOGNITION_NOT_AI,
  RECOGNITION_NOT_LOCAL,
  RECOGNITION_NOT_CLOUD,
  /** AI vision reads the source image directly: no OCR preprocessing or thresholds. */
  RECOGNITION_IS_AI,
  TEXT_ENGINE_NOT_AI,
  /** Text engine follows the chapter preset; the per-book provider is not consulted. */
  TEXT_FOLLOWS_GLOBAL,
  /** The product has no local runtime: model inpaint falls back to built-in erasing. */
  PRODUCT_WITHOUT_LOCAL_ENGINE
}

/**
 * Field-level truth table shared by the settings sheet and the pipeline it configures.
 *
 * ignored 表示"存了但当前组合永远不读"；degraded 表示"用户选了本产物跑不了的档位"。
 */
export class MangaSettingsRelevance {
  readonly ignored: Map<MangaSettingField, MangaSettingReason>;
  readonly degraded: Map<MangaSettingField, MangaSettingReason>;

  constructor(ignored: Map<MangaSettingField, MangaSettingReason> = new Map<MangaSettingField, MangaSettingReason>(),
    degraded: Map<MangaSettingField, MangaSettingReason> = new Map<MangaSettingField, MangaSettingReason>()) {
    this.ignored = ignored;
    this.degraded = degraded;
  }

  isActive(field: MangaSettingField): boolean {
    return !this.ignored.has(field);
  }

  /** Inactive fields of one group, bucketed so the sheet can print one line per reason. */
  inactiveOf(fields: MangaSettingField[]): Map<MangaSettingReason, MangaSettingField[]> {
    return bucketByReason(fields, this.ignored);
  }

  degradedOf(fields: MangaSettingField[]): Map<MangaSettingReason, MangaSettingField[]> {
    return bucketByReason(fields, this.degraded);
  }

  /**
   * stored 是未经产物降级的存储值；与生效值不同即可说明"保存过的端侧选择被换掉了"。
   * 不传时视为一致，只报告当前组合内的失效项。
   */
  static of(settings: MangaTranslationSettings, capabilities: MangaProductCapabilities,
    stored: MangaTranslationSettings | null = null): MangaSettingsRelevance {
    const storedSettings = stored === null ? settings : stored;
    const pipeline = MangaTranslationPipeline.of(settings);
    const composition = pipeline.composition;
    const ignored = new Map<MangaSettingField, MangaSettingReason>();
    const degraded = new Map<MangaSettingField, MangaSettingReason>();
    const ignore = (fields: MangaSettingField[], reason: MangaSettingReason): void => {
      for (const field of fields) {
        ignored.set(field, reason);
      }
    };
    const aiImageOwnsPage = composition instanceof MangaCompositionAiImage &&
      (composition as MangaCompositionAiImage).mode === MangaComposition.AI_PAGE;
    if (aiImageOwnsPage) {
      ignore([
        MangaSettingField.LOCATOR, MangaSettingField.OCR_MODEL, MangaSettingField.LOCAL_OCR_ENGINE,
        MangaSettingField.CLOUD_OCR, MangaSettingField.OCR_OPTIONS, MangaSettingField.TEXT_ENGINE,
        MangaSettingField.TEXT_MODEL, MangaSettingField.REASONING_LEVEL,
        MangaSettingField.INPAINT_ENGINE, MangaSettingField.BUBBLE_SOURCE,
        MangaSettingField.FONT_SCALE, MangaSettingField.GEOMETRY_DIAGNOSTICS,
      ], MangaSettingReason.PAGE_EDIT_OWNS_PAGE);
    } else {
      if (pipeline.recognition instanceof MangaRecognitionAiVision) {
        ignore([MangaSettingField.LOCAL_OCR_ENGINE, MangaSettingField.CLOUD_OCR],
          MangaSettingReason.RECOGNITION_NOT_LOCAL);
        ignore([MangaSettingField.OCR_OPTIONS], MangaSettingReason.RECOGNITION_IS_AI);
      } else if (pipeline.recognition instanceof MangaRecognitionLocalOcr) {
        ignore([MangaSettingField.OCR_MODEL], MangaSettingReason.RECOGNITION_NOT_AI);
        ignore([MangaSettingField.CLOUD_OCR], MangaSettingReason.RECOGNITION_NOT_CLOUD);
      } else if (pipeline.recognition instanceof MangaRecognitionCloudOcr) {
        ignore([MangaSettingField.OCR_MODEL], MangaSettingReason.RECOGNITION_NOT_AI);
        ignore([MangaSettingField.LOCAL_OCR_ENGINE], MangaSettingReason.RECOGNITION_NOT_LOCAL);
      }
      // AI 视觉识别的请求由翻译模型发出：合并态下它就是识别模型，思考强度也照常生效。
      const aiVision = pipeline.recognition instanceof MangaRecognitionAiVision;
      if (pipeline.translation instanceof MangaTranslationStepGoogle) {
        if (!settings.fusedRecognition) {
          ignore([MangaSettingField.TEXT_MODEL], MangaSettingReason.TEXT_ENGINE_NOT_AI);
        }
        if (!aiVision) {
          ignore([MangaSettingField.REASONING_LEVEL], MangaSettingReason.TEXT_ENGINE_NOT_AI);
        }
      } else if (pipeline.translation instanceof MangaTranslationStepFollowSettings) {
        if (!settings.fusedRecognition) {
          ignore([MangaSettingField.TEXT_MODEL], MangaSettingReason.TEXT_FOLLOWS_GLOBAL);
        }
        if (!aiVision) {
          ignore([MangaSettingField.REASONING_LEVEL], MangaSettingReason.TEXT_FOLLOWS_GLOBAL);
        }
      }
      // 合并请求只是"当前没有独立文字阶段"：引擎仍可切换，识别改由翻译模型跑。
      if (composition instanceof MangaCompositionLocalLayout) {
        ignore([MangaSettingField.IMAGE_MODEL, MangaSettingField.IMAGE_EDIT_PATH],
          MangaSettingReason.LOCAL_COMPOSITION);
      } else if (composition instanceof MangaCompositionLocalOverlay) {
        ignore([MangaSettingField.INPAINT_ENGINE], MangaSettingReason.SOURCE_TEXT_KEPT);
        ignore([MangaSettingField.IMAGE_MODEL, MangaSettingField.IMAGE_EDIT_PATH],
          MangaSettingReason.LOCAL_COMPOSITION);
      } else if (composition instanceof MangaCompositionAiImage) {
        const aiImage = composition as MangaCompositionAiImage;
        ignore([MangaSettingField.INPAINT_ENGINE], MangaSettingReason.AI_IMAGE_OWNS_COMPOSITION);
        if (aiImage.mode !== MangaComposition.AI_REPAIR) {
          ignore([MangaSettingField.FONT_SCALE], MangaSettingReason.AI_IMAGE_OWNS_COMPOSITION);
        }
      }
    }
    if (!capabilities.localEngine) {
      // 存储值仍是端侧档位、而当前产物跑不了：把"你选过的东西被换掉了"说清楚。
      if (storedSettings.locator === MangaLocator.LOCAL) {
        degraded.set(MangaSettingField.LOCATOR, MangaSettingReason.PRODUCT_WITHOUT_LOCAL_ENGINE);
      }
      if (mangaInpaintEngineUsesModel(storedSettings.inpaintEngine)) {
        degraded.set(MangaSettingField.INPAINT_ENGINE, MangaSettingReason.PRODUCT_WITHOUT_LOCAL_ENGINE);
      }
      if (storedSettings.bubbleSource === MangaBubbleSource.DEVICE) {
        degraded.set(MangaSettingField.BUBBLE_SOURCE, MangaSettingReason.PRODUCT_WITHOUT_LOCAL_ENGINE);
      }
    }
    return new MangaSettingsRelevance(ignored, degraded);
  }
}

/** 上游 mapNotNull + groupBy：按字段顺序聚到各自原因下（保持首次出现顺序）。 */
function bucketByReason(fields: MangaSettingField[],
  table: Map<MangaSettingField, MangaSettingReason>): Map<MangaSettingReason, MangaSettingField[]> {
  const buckets = new Map<MangaSettingReason, MangaSettingField[]>();
  for (const field of fields) {
    const reason = table.get(field);
    if (reason === undefined) {
      continue;
    }
    const bucket = buckets.get(reason);
    if (bucket === undefined) {
      buckets.set(reason, [field]);
    } else {
      bucket.push(field);
    }
  }
  return buckets;
}
