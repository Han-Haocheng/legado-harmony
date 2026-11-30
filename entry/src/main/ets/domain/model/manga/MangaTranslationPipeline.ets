/**
 * MangaTranslationPipeline —— 上游 domain/model/manga/MangaTranslationPipeline.kt（84 行）逐项复刻。
 *
 * 形态差异：Kotlin 嵌套 sealed interface + data object/data class -> 一组抽象基类 + 子类（ArkTS 无嵌套类、
 * 无 data object），命名映射如下（1:1 语义，名字加前缀是为了避开顶层重名）：
 *   Recognition.Unused               -> MangaRecognitionUnused
 *   Recognition.AiVision(modelId)    -> MangaRecognitionAiVision
 *   Recognition.LocalOcr(engine)     -> MangaRecognitionLocalOcr
 *   Recognition.CloudOcr(provider)   -> MangaRecognitionCloudOcr
 *   Translation.Unused               -> MangaTranslationStepUnused
 *   Translation.FusedWithRecognition -> MangaTranslationStepFused
 *   Translation.AiText(modelId)      -> MangaTranslationStepAiText
 *   Translation.GoogleText           -> MangaTranslationStepGoogle
 *   Translation.FollowSettings       -> MangaTranslationStepFollowSettings
 *   Composition.LocalLayout(inpaint) -> MangaCompositionLocalLayout
 *   Composition.LocalOverlay         -> MangaCompositionLocalOverlay
 *   Composition.AiImage(mode,modelId)-> MangaCompositionAiImage
 */
import { MangaComposition, MangaLocator, MangaTranslateEngine, MangaTranslationSettings } from './MangaTranslation';
import { MangaInpaintEngine } from './MangaInpaintEngine';
import { MangaLocalOcrEngine } from './MangaOcrEngine';
import { MangaCloudOcrProvider } from './MangaCloudOcr';

export abstract class MangaRecognition {}

/** No recognition request: the whole page is redrawn by an image model. */
export class MangaRecognitionUnused extends MangaRecognition {}

/** Empty modelId means recognition follows the translation model in one fused request. */
export class MangaRecognitionAiVision extends MangaRecognition {
  readonly modelId: string;

  constructor(modelId: string) {
    super();
    this.modelId = modelId;
  }
}

export class MangaRecognitionLocalOcr extends MangaRecognition {
  readonly engine: MangaLocalOcrEngine;

  constructor(engine: MangaLocalOcrEngine) {
    super();
    this.engine = engine;
  }
}

export class MangaRecognitionCloudOcr extends MangaRecognition {
  readonly provider: MangaCloudOcrProvider;

  constructor(provider: MangaCloudOcrProvider) {
    super();
    this.provider = provider;
  }
}

export abstract class MangaTranslationStep {}

/** Translation happens inside the whole-page image edit. */
export class MangaTranslationStepUnused extends MangaTranslationStep {}

/** Recognition, translation and layout share a single request. */
export class MangaTranslationStepFused extends MangaTranslationStep {}

/** Pure-text translation; empty modelId follows the chapter translation preset. */
export class MangaTranslationStepAiText extends MangaTranslationStep {
  readonly modelId: string;

  constructor(modelId: string) {
    super();
    this.modelId = modelId;
  }
}

/** Pure-text translation by the free Google gtx endpoint; no glossary or context. */
export class MangaTranslationStepGoogle extends MangaTranslationStep {}

/** Resolved at run time from the global chapter translation settings. */
export class MangaTranslationStepFollowSettings extends MangaTranslationStep {}

export abstract class MangaCompositionStep {}

/** Local erase (optionally by an inpaint model) plus local typesetting. */
export class MangaCompositionLocalLayout extends MangaCompositionStep {
  readonly inpaint: MangaInpaintEngine;

  constructor(inpaint: MangaInpaintEngine) {
    super();
    this.inpaint = inpaint;
  }
}

/** Local typesetting over the original lettering, without erasing it. */
export class MangaCompositionLocalOverlay extends MangaCompositionStep {}

/** The image model owns erase/redraw for mode. */
export class MangaCompositionAiImage extends MangaCompositionStep {
  readonly mode: MangaComposition;
  readonly modelId: string;

  constructor(mode: MangaComposition, modelId: string) {
    super();
    this.mode = mode;
    this.modelId = modelId;
  }
}

export class MangaTranslationPipeline {
  readonly recognition: MangaRecognition;
  readonly translation: MangaTranslationStep;
  readonly composition: MangaCompositionStep;

  constructor(recognition: MangaRecognition, translation: MangaTranslationStep,
    composition: MangaCompositionStep) {
    this.recognition = recognition;
    this.translation = translation;
    this.composition = composition;
  }

  static of(settings: MangaTranslationSettings): MangaTranslationPipeline {
    const pageEdit = settings.composition === MangaComposition.AI_PAGE;
    let recognition: MangaRecognition;
    if (pageEdit) {
      recognition = new MangaRecognitionUnused();
    } else if (settings.locator === MangaLocator.AI) {
      recognition = new MangaRecognitionAiVision(settings.ocrModelId);
    } else if (settings.locator === MangaLocator.LOCAL) {
      recognition = new MangaRecognitionLocalOcr(settings.localOcrEngine);
    } else {
      recognition = new MangaRecognitionCloudOcr(settings.cloudOcrProvider);
    }
    // Identical vision/translation model configs are still coalesced into one request by the
    // repository at call time; this view reports the configured intent, not that optimization.
    let translation: MangaTranslationStep;
    if (pageEdit) {
      translation = new MangaTranslationStepUnused();
    } else if (settings.textEngine === MangaTranslateEngine.GOOGLE) {
      translation = new MangaTranslationStepGoogle();
    } else if (settings.textEngine === MangaTranslateEngine.FOLLOW_SETTINGS) {
      translation = new MangaTranslationStepFollowSettings();
    } else if (settings.fusedRecognition) {
      translation = new MangaTranslationStepFused();
    } else {
      translation = new MangaTranslationStepAiText(settings.modelId);
    }
    let composition: MangaCompositionStep;
    if (settings.composition === MangaComposition.SMART) {
      composition = new MangaCompositionLocalLayout(settings.inpaintEngine);
    } else if (settings.composition === MangaComposition.PATCH) {
      // PATCH covers the original lettering; the selected inpaint model does not run.
      composition = new MangaCompositionLocalOverlay();
    } else {
      composition = new MangaCompositionAiImage(settings.composition, settings.imageModelId);
    }
    return new MangaTranslationPipeline(recognition, translation, composition);
  }
}
