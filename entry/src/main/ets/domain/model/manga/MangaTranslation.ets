/**
 * MangaTranslation —— 上游 domain/model/manga/MangaTranslation.kt（333 行）逐项复刻。
 *
 * 形态差异：
 *  - @Serializable data class -> 普通 class（字段全 readonly）+ 构造器默认值；
 *  - enum class -> ArkTS enum（值名与顺序一致）；
 *  - `require(...)` -> throw new Error(...)（消息保留原文）；
 *  - companion object { json, parse, translateDetected } 依赖 kotlinx.serialization Json（ignoreUnknownKeys /
 *    encodeDefaults / decodeFromString），本端没有该库的宽松解码语义 -> 两个入口留 TODO，不造替身；
 *  - `fun MangaTextBox.contains()` 扩展 -> 同文件导出函数 mangaTextBoxContains（等价）。
 *
 * 依赖（同批或后续批）：MangaAiGeometry / MangaAiTypesetting / MangaOcrOptions / MangaInpaintEngine /
 * MangaOcrEngine(MangaLocalOcrEngine) / MangaCloudOcr(MangaCloudOcrProvider) / AiReasoningLevel / TranslationConstants。
 */
import { MangaAiGeometry, MangaDialogueFlow, MangaFontMeasurement } from './MangaAiGeometry';
import { MangaAiTypesetting } from './MangaAiTypesetting';
import { MangaOcrOptions } from './MangaOcrOptions';
import { MangaInpaintEngine } from './MangaInpaintEngine';
import { MangaLocalOcrEngine } from './MangaOcrEngine';
import { MangaCloudOcrProvider } from './MangaCloudOcr';
import { AiReasoningLevel, aiReasoningLevelStorageValue } from './MangaTranslationDeps';
import { TranslationConstants } from '../TranslationConstants';

export enum MangaLocator { AI, LOCAL, CLOUD }

export enum MangaComposition { SMART, PATCH, AI_REPAIR, AI_REGION, AI_PAGE }

/**
 * 气泡几何的来源。每个值都按实际实现描述：
 * DEVICE 默认，只采信端侧检测；AI 不跑端侧检测，要求识别模型返回气泡框；OUTLINE 只从原图像素推断轮廓；
 * OFF 不需要气泡几何；AUTO 已停用，仅为读旧存档保留，读取时迁移为 DEVICE，缺端侧能力时再落到 AI。
 */
export enum MangaBubbleSource { DEVICE, AI, OUTLINE, OFF, AUTO }

/** Text-only translation engine. Only meaningful when recognition and translation are separate. */
export enum MangaTranslateEngine { AI, GOOGLE, FOLLOW_SETTINGS }

export enum MangaTranslationStage { PREPARING, ANALYZING, PLANNING, EDITING, COMPOSING }

export class MangaTranslationProgress {
  readonly stage: MangaTranslationStage;
  readonly completed: number;
  readonly total: number;
  readonly ai: MangaTranslationAiProgress | null;
  readonly diagnosticPath: string | null;

  constructor(stage: MangaTranslationStage = MangaTranslationStage.PREPARING, completed: number = 0,
    total: number = 0, ai: MangaTranslationAiProgress | null = null, diagnosticPath: string | null = null) {
    this.stage = stage;
    this.completed = completed;
    this.total = total;
    this.ai = ai;
    this.diagnosticPath = diagnosticPath;
  }
}

/** Only provider-returned reasoning is displayed. Transient; never stores image payloads or keys. */
export class MangaTranslationAiProgress {
  readonly requestId: string;
  readonly modelName: string;
  readonly reasoningCapabilityDeclared: boolean;
  /** Public control fields only, built by the same policy as the actual request body. */
  readonly reasoningParameters: string | null;
  readonly reasoningDisabledRequested: boolean;
  readonly reasoning: string;
  readonly reasoningTruncated: boolean;
  readonly outputCharacters: number;
  readonly elapsedMillis: number;
  readonly thinkingMillis: number;
  readonly running: boolean;
  readonly thinking: boolean;

  constructor(requestId: string, modelName: string, reasoningCapabilityDeclared: boolean = false,
    reasoningParameters: string | null = null, reasoningDisabledRequested: boolean = false, reasoning: string = '',
    reasoningTruncated: boolean = false, outputCharacters: number = 0, elapsedMillis: number = 0,
    thinkingMillis: number = 0, running: boolean = true, thinking: boolean = false) {
    this.requestId = requestId;
    this.modelName = modelName;
    this.reasoningCapabilityDeclared = reasoningCapabilityDeclared;
    this.reasoningParameters = reasoningParameters;
    this.reasoningDisabledRequested = reasoningDisabledRequested;
    this.reasoning = reasoning;
    this.reasoningTruncated = reasoningTruncated;
    this.outputCharacters = outputCharacters;
    this.elapsedMillis = elapsedMillis;
    this.thinkingMillis = thinkingMillis;
    this.running = running;
    this.thinking = thinking;
  }
}

export class MangaTranslationGlobalSettings {
  readonly automatic: boolean;
  readonly defaults: MangaTranslationSettings;

  constructor(automatic: boolean = false, defaults: MangaTranslationSettings = new MangaTranslationSettings()) {
    this.automatic = automatic;
    this.defaults = defaults;
  }
}

export class MangaTranslationSettings {
  readonly automatic: boolean;
  readonly retryCount: number;
  readonly sourceLanguage: string;
  readonly targetLanguage: string;
  readonly locator: MangaLocator;
  readonly composition: MangaComposition;
  readonly textEngine: MangaTranslateEngine;
  readonly modelId: string;
  readonly imageModelId: string;
  readonly imageEditPath: string;
  readonly fontScale: number;
  readonly reasoningLevel: string;
  readonly localOcrEngine: MangaLocalOcrEngine;
  /** Empty follows the translation model and preserves the legacy combined AI request. */
  readonly ocrModelId: string;
  readonly cloudOcrProvider: MangaCloudOcrProvider;
  readonly ocrOptions: MangaOcrOptions;
  readonly geometryDiagnostics: boolean;
  readonly inpaintEngine: MangaInpaintEngine;
  /** 气泡几何来源：影响擦除遮罩与排版约束，不影响识别与翻译本身。 */
  readonly bubbleSource: MangaBubbleSource;

  constructor(automatic: boolean = false, retryCount: number = 3, sourceLanguage: string = 'ja',
    targetLanguage: string = 'zh-CN', locator: MangaLocator = MangaLocator.AI,
    composition: MangaComposition = MangaComposition.SMART, textEngine: MangaTranslateEngine = MangaTranslateEngine.AI,
    modelId: string = '', imageModelId: string = '', imageEditPath: string = '/images/edits', fontScale: number = 1,
    reasoningLevel: string = aiReasoningLevelStorageValue(AiReasoningLevel.OFF), localOcrEngine: MangaLocalOcrEngine = MangaLocalOcrEngine.ML_KIT,
    ocrModelId: string = '', cloudOcrProvider: MangaCloudOcrProvider = MangaCloudOcrProvider.BAIDU,
    ocrOptions: MangaOcrOptions = new MangaOcrOptions(), geometryDiagnostics: boolean = false,
    inpaintEngine: MangaInpaintEngine = MangaInpaintEngine.BUILTIN,
    bubbleSource: MangaBubbleSource = MangaBubbleSource.DEVICE) {
    this.automatic = automatic;
    this.retryCount = retryCount;
    this.sourceLanguage = sourceLanguage;
    this.targetLanguage = targetLanguage;
    this.locator = locator;
    this.composition = composition;
    this.textEngine = textEngine;
    this.modelId = modelId;
    this.imageModelId = imageModelId;
    this.imageEditPath = imageEditPath;
    this.fontScale = fontScale;
    this.reasoningLevel = reasoningLevel;
    this.localOcrEngine = localOcrEngine;
    this.ocrModelId = ocrModelId;
    this.cloudOcrProvider = cloudOcrProvider;
    this.ocrOptions = ocrOptions;
    this.geometryDiagnostics = geometryDiagnostics;
    this.inpaintEngine = inpaintEngine;
    this.bubbleSource = bubbleSource;
  }

  get usesAiTypesetting(): boolean {
    return this.locator === MangaLocator.AI && this.composition !== MangaComposition.AI_PAGE;
  }

  /** 空 ocrModelId 表示识别由翻译模型兼任；非 AI 引擎下它需要单独跑一次识别。 */
  get fusedRecognition(): boolean {
    return this.usesAiTypesetting && this.ocrModelId.trim().length === 0;
  }
}

/** Resolves MangaTranslateEngine.FOLLOW_SETTINGS against the global translation provider. */
export function mangaTranslationResolvedEngine(settings: MangaTranslationSettings, globalProvider: string): MangaTranslateEngine {
  if (settings.textEngine === MangaTranslateEngine.FOLLOW_SETTINGS) {
    return globalProvider === TranslationConstants.PROVIDER_GOOGLE ? MangaTranslateEngine.GOOGLE : MangaTranslateEngine.AI;
  }
  return settings.textEngine;
}

/** Original transport identity is retained when the host displays a derived image. */
export class MangaTranslationPage {
  readonly key: string;
  readonly bookUrl: string;
  readonly imageUrl: string;
  readonly chapterSubject: string;
  readonly sourceOrigin: string | null;
  readonly sourceRevision: number;

  constructor(key: string, bookUrl: string, imageUrl: string, chapterSubject: string,
    sourceOrigin: string | null, sourceRevision: number = 0) {
    this.key = key;
    this.bookUrl = bookUrl;
    this.imageUrl = imageUrl;
    this.chapterSubject = chapterSubject;
    this.sourceOrigin = sourceOrigin;
    this.sourceRevision = sourceRevision;
  }
}

/** Coordinates normalized to 0..1000 in an EXIF-corrected analysis tile. */
export class MangaTextBox {
  readonly left: number;
  readonly top: number;
  readonly right: number;
  readonly bottom: number;

  constructor(left: number, top: number, right: number, bottom: number) {
    this.left = left;
    this.top = top;
    this.right = right;
    this.bottom = bottom;
  }

  validate(): void {
    const values: number[] = [this.left, this.top, this.right, this.bottom];
    if (!values.every((v: number) => Number.isFinite(v) && v >= 0 && v <= 1000)) {
      throw new Error('Invalid region coordinates (left=' + this.left + ', top=' + this.top +
        ', right=' + this.right + ', bottom=' + this.bottom + '; expected 0..1000)');
    }
    if (!(this.right > this.left && this.bottom > this.top)) {
      throw new Error('Empty text region (left=' + this.left + ', top=' + this.top +
        ', right=' + this.right + ', bottom=' + this.bottom + ')');
    }
  }
}

/** MangaTextBox.contains(other, tolerance) —— 上游同文件扩展函数。 */
export function mangaTextBoxContains(outer: MangaTextBox, other: MangaTextBox, tolerance: number = 0): boolean {
  return other.left >= outer.left - tolerance && other.top >= outer.top - tolerance &&
    other.right <= outer.right + tolerance && other.bottom <= outer.bottom + tolerance;
}

export class MangaBubbleShape {
  readonly id: string;
  readonly bounds: MangaTextBox;
  readonly width: number;
  readonly height: number;
  /** Alternating start/count runs in the analysis-resolution mask, never an erased image. */
  readonly runs: number[];

  constructor(id: string, bounds: MangaTextBox, width: number, height: number, runs: number[]) {
    this.id = id;
    this.bounds = bounds;
    this.width = width;
    this.height = height;
    this.runs = runs;
  }

  validate(): void {
    this.bounds.validate();
    if (!(this.id.trim().length > 0 && this.id.length <= 80 && this.width >= 1 && this.width <= 3072 &&
      this.height >= 1 && this.height <= 3072 && this.width * this.height <= 1024 * 1024)) {
      throw new Error('Invalid bubble shape geometry');
    }
    if (!(this.runs.length > 0 && this.runs.length <= 65536 && this.runs.length % 2 === 0)) {
      throw new Error('Invalid bubble mask runs');
    }
    let end = 0;
    for (let i = 0; i < this.runs.length; i += 2) {
      if (!(this.runs[i] >= end && this.runs[i + 1] > 0 && this.runs[i] + this.runs[i + 1] <= this.width * this.height)) {
        throw new Error('Bubble mask run out of range');
      }
      end = this.runs[i] + this.runs[i + 1];
    }
  }
}

export class MangaTextPoint {
  readonly x: number;
  readonly y: number;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }
}

/** Clockwise TL/TR/BR/BL source corners; recognition padding is never stored here. */
export class MangaTextQuad {
  readonly points: MangaTextPoint[];

  constructor(points: MangaTextPoint[]) {
    this.points = points;
  }

  validate(): void {
    if (!(this.points.length === 4 && this.points.every((p: MangaTextPoint) => Number.isFinite(p.x) &&
      Number.isFinite(p.y) && p.x >= 0 && p.x <= 1000 && p.y >= 0 && p.y <= 1000))) {
      throw new Error('Invalid source quad');
    }
    for (let i = 0; i < this.points.length; i++) {
      const a = this.points[i];
      const b = this.points[(i + 1) % 4];
      const c = this.points[(i + 2) % 4];
      const cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
      if (!(cross > 0.0001)) {
        throw new Error('Degenerate or unordered source quad');
      }
    }
  }
}

export class MangaSourceLine {
  readonly text: string;
  readonly bounds: MangaTextBox;
  readonly quad: MangaTextQuad | null;

  constructor(text: string, bounds: MangaTextBox, quad: MangaTextQuad | null = null) {
    this.text = text;
    this.bounds = bounds;
    this.quad = quad;
  }
}

export class MangaTranslatedRegion {
  readonly id: string;
  readonly original: string;
  readonly translation: string;
  readonly textBox: MangaTextBox;
  readonly layoutBox: MangaTextBox;
  readonly eraseBoxes: MangaTextBox[];
  readonly vertical: boolean;
  /** Source line/glyph thickness ceiling for the overlay policy, normalized by analysis height. */
  readonly sourceFontSize: number | null;
  /** Original recognition anchor, retained when local balloon recovery adjusts textBox. */
  readonly recognitionBox: MangaTextBox | null;
  /** Trusted local container mask. Model responses cannot supply this field. */
  readonly bubbleShape: MangaBubbleShape | null;
  readonly sourceLines: MangaSourceLine[];
  readonly aiGeometry: MangaAiGeometry | null;
  readonly fontMeasurement: MangaFontMeasurement | null;
  readonly typesetting: MangaAiTypesetting | null;
  readonly sourceColumnCount: number | null;

  constructor(id: string, original: string, translation: string, textBox: MangaTextBox,
    layoutBox: MangaTextBox | null = null, eraseBoxes: MangaTextBox[] | null = null, vertical: boolean = false,
    sourceFontSize: number | null = null, recognitionBox: MangaTextBox | null = null,
    bubbleShape: MangaBubbleShape | null = null, sourceLines: MangaSourceLine[] = [],
    aiGeometry: MangaAiGeometry | null = null, fontMeasurement: MangaFontMeasurement | null = null,
    typesetting: MangaAiTypesetting | null = null, sourceColumnCount: number | null = null) {
    this.id = id;
    this.original = original;
    this.translation = translation;
    this.textBox = textBox;
    this.layoutBox = layoutBox === null ? textBox : layoutBox;
    this.eraseBoxes = eraseBoxes === null ? [textBox] : eraseBoxes;
    this.vertical = vertical;
    this.sourceFontSize = sourceFontSize;
    this.recognitionBox = recognitionBox;
    this.bubbleShape = bubbleShape;
    this.sourceLines = sourceLines;
    this.aiGeometry = aiGeometry;
    this.fontMeasurement = fontMeasurement;
    this.typesetting = typesetting;
    this.sourceColumnCount = sourceColumnCount;
  }
}

export class MangaTranslationPlan {
  readonly regions: MangaTranslatedRegion[];
  readonly terms: Map<string, string>;
  readonly noText: boolean;
  /** Version of client preparation/validation; authored AI geometry is retained, never claimed as locally measured. */
  readonly localGeometryVersion: number;
  /** 生成这份本地几何时采信的气泡来源；来源变了就必须重算几何，不能跨来源复用遮罩。 */
  readonly geometrySource: string;
  readonly flows: MangaDialogueFlow[];

  constructor(regions: MangaTranslatedRegion[], terms: Map<string, string> = new Map<string, string>(),
    noText: boolean = false, localGeometryVersion: number = 0, geometrySource: string = '',
    flows: MangaDialogueFlow[] = []) {
    this.regions = regions;
    this.terms = terms;
    this.noText = noText;
    this.localGeometryVersion = localGeometryVersion;
    this.geometrySource = geometrySource;
    this.flows = flows;
  }

  validate(expectedIds: Set<string> | null = null): MangaTranslationPlan {
    if (!(this.regions.length <= 256)) {
      throw new Error('Too many text regions');
    }
    let maskRuns = 0;
    for (const region of this.regions) {
      if (region.bubbleShape !== null) {
        maskRuns += region.bubbleShape.runs.length;
      }
    }
    if (!(maskRuns <= 262144)) {
      throw new Error('Container masks exceed the page budget');
    }
    if (!(this.regions.length > 0 || this.noText)) {
      throw new Error('Missing translation regions');
    }
    if (!(!this.noText || this.regions.length === 0)) {
      throw new Error('Conflicting no-text result');
    }
    const regionIds = new Set<string>();
    for (const region of this.regions) {
      regionIds.add(region.id);
    }
    if (!(regionIds.size === this.regions.length)) {
      throw new Error('Duplicate region IDs');
    }
    if (expectedIds !== null) {
      const same = regionIds.size === expectedIds.size && Array.from(expectedIds).every((id: string) => regionIds.has(id));
      if (!same) {
        throw new Error('Missing or unexpected region IDs');
      }
    }
    const flowIds = new Set<string>();
    for (const flow of this.flows) {
      flowIds.add(flow.id);
    }
    if (!(this.flows.length <= 256 && flowIds.size === this.flows.length)) {
      throw new Error('Invalid dialogue flows');
    }
    // 同一 containerId 的 AI 容器边界必须唯一（上游按 groupBy 后比对 distinct 数量）
    const containerBoxes = new Map<string, Set<string>>();
    for (const region of this.regions) {
      const geometry = region.aiGeometry;
      if (geometry !== null && geometry.containerId !== null && geometry.containerBox !== null) {
        const signature = this.boxSignature(geometry.containerBox);
        const bucket = containerBoxes.get(geometry.containerId);
        if (bucket === undefined) {
          containerBoxes.set(geometry.containerId, new Set<string>([signature]));
        } else {
          bucket.add(signature);
        }
      }
    }
    containerBoxes.forEach((bucket: Set<string>) => {
      if (bucket.size !== 1) {
        throw new Error('Conflicting AI container bounds');
      }
    });
    const assigned = new Set<string>();
    for (const flow of this.flows) {
      if (!(flow.id.trim().length > 0 && flow.id.length <= 80 && flow.regionIds.length > 0 && flow.regionIds.length <= 256)) {
        throw new Error('Invalid dialogue flow';)
      }
      for (const regionId of flow.regionIds) {
        const known = regionIds.has(regionId);
        const fresh = !assigned.has(regionId);
        assigned.add(regionId);
        if (!(known && fresh)) {
          throw new Error('Duplicate or unknown flow region';)
        }
      }
    }
    for (const region of this.regions) {
      if (!(region.id.trim().length > 0 && region.id.length <= 80 &&
        region.original.trim().length > 0 && region.translation.trim().length > 0)) {
        throw new Error('Incomplete translation';)
      }
      if (!(region.original.length <= 8000 && region.translation.length <= 8000)) {
        throw new Error('Text region is too long';)
      }
      region.textBox.validate();
      if (region.recognitionBox !== null) {
        region.recognitionBox.validate();
      }
      region.layoutBox.validate();
      if (region.bubbleShape !== null) {
        region.bubbleShape.validate();
      }
      this.validateAiGeometry(region);
      if (region.typesetting !== null) {
        region.typesetting.validate(region.translation);
      }
      if (region.sourceColumnCount !== null && !(region.sourceColumnCount >= 1 && region.sourceColumnCount <= 64)) {
        throw new Error('Invalid source column count';)
      }
      if (!(region.sourceLines.length <= 128)) {
        throw new Error('Too many source lines';)
      }
      for (const line of region.sourceLines) {
        if (!(line.text.trim().length > 0 && line.text.length <= 8000)) {
          throw new Error('Invalid source line text';)
        }
        line.bounds.validate();
        if (line.quad !== null) {
          line.quad.validate();
        }
        if (!mangaTextBoxContains(region.textBox, line.bounds, 5)) {
          throw new Error('Source line outside text block';)
        }
      }
      if (region.sourceFontSize !== null && !(Number.isFinite(region.sourceFontSize) &&
        region.sourceFontSize > 0 && region.sourceFontSize <= 1000)) {
        throw new Error('Invalid source font size';)
      }
      if (!(region.eraseBoxes.length > 0 && region.eraseBoxes.length <= 128)) {
        throw new Error('Invalid erase regions';)
      }
      for (const box of region.eraseBoxes) {
        box.validate();
      }
      for (const box of region.eraseBoxes) {
        const inside = box.left >= region.textBox.left - 5 && box.top >= region.textBox.top - 5 &&
          box.right <= region.textBox.right + 5 && box.bottom <= region.textBox.bottom + 5;
        if (!inside) {
          throw new Error('Erase region extends outside source lettering';)
        }
      }
    }
    return this.withTerms(this.filterTerms());
  }

  /** 上游 copy(terms = terms.filter{...}.entries.take(256))：只保留非空且长度 <= 80 的词条，最多 256 条。 */
  private filterTerms(): Map<string, string> {
    const filtered = new Map<string, string>();
    this.terms.forEach((target: string, source: string) => {
      if (source.trim().length > 0 && target.trim().length > 0 && source.length <= 80 &&
        target.length <= 80 && filtered.size < 256) {
        filtered.set(source, target);
      }
    });
    return filtered;
  }

  withTerms(terms: Map<string, string>): MangaTranslationPlan {
    return new MangaTranslationPlan(this.regions, terms, this.noText, this.localGeometryVersion,
      this.geometrySource, this.flows);
  }

  withGeometryReset(): MangaTranslationPlan {
    return new MangaTranslationPlan(this.regions, this.terms, this.noText,
      this.localGeometryVersion, this.geometrySource, this.flows);
  }

  private boxSignature(box: MangaTextBox): string {
    return box.left + ',' + box.top + ',' + box.right + ',' + box.bottom;
  }

  /** 上游 internal fun MangaTranslatedRegion.validateAiGeometry()，见 MangaAiGeometry.ets；此处内联调用。 */
  private validateAiGeometry(region: MangaTranslatedRegion): void {
    const geometry = region.aiGeometry;
    if (geometry === null) {
      return;
    }
    if (!(geometry.containerId === null || (geometry.containerId.trim().length > 0 && geometry.containerId.length <= 80))) {
      throw new Error('Invalid AI container id';)
    }
    if (!((geometry.containerId === null) === (geometry.containerBox === null))) {
      throw new Error('Incomplete AI container';)
    }
    if (geometry.containerBox !== null) {
      geometry.containerBox.validate();
      if (!mangaTextBoxContains(geometry.containerBox, region.textBox, 5)) {
        throw new Error('Source outside AI container';)
      }
    }
    if (geometry.safeBox !== null) {
      geometry.safeBox.validate();
      if (geometry.containerBox !== null && !mangaTextBoxContains(geometry.containerBox, geometry.safeBox, 0)) {
        throw new Error('Safe area outside container';)
      }
    }
    if (!(geometry.glyphSamples.length <= 8)) {
      throw new Error('Too many glyph samples';)
    }
    for (const glyph of geometry.glyphSamples) {
      if (!(glyph.text.trim().length > 0 && glyph.text.length <= 16)) {
        throw new Error('Invalid glyph sample text';)
      }
      glyph.bounds.validate();
      if (!mangaTextBoxContains(region.textBox, glyph.bounds, 5)) {
        throw new Error('Glyph sample outside source';)
      }
    }
    if (region.fontMeasurement !== null) {
      const m = region.fontMeasurement;
      if (!(Number.isFinite(m.glyphHeight) && m.glyphHeight > 0 && m.glyphHeight <= 1000 &&
        m.samples >= 1 && m.samples <= 128 && m.version === 1)) {
        throw new Error('Invalid font measurement';)
      }
    }
  }

  /**
   * TODO(依赖 kotlinx.serialization Json)：上游 companion.parse 先 unwrap 代码围栏，再用 Json { ignoreUnknownKeys =
   * true; encodeDefaults = true } 反序列化 MangaTranslationPlan，然后清零 localGeometryVersion、丢弃
   * recognitionBox/bubbleShape/sourceFontSize/fontMeasurement/typesetting，最后 validate(expectedIds)。
   * 本端没有 Gson/kotlinx 的宽松解码语义，且未确定 ArkTS 侧映射层，故不实现；不要用 JSON.parse + 手写映射冒充。
   */
  static parse(response: string, expectedIds: Set<string> | null = null): MangaTranslationPlan {
    throw new Error('TODO: MangaTranslationPlan.parse 依赖 kotlinx.serialization Json，尚未落地');
  }

  /**
   * TODO(依赖 kotlinx.serialization Json)：上游 translateDetected 用同一 Json 解出 TextTranslations，校验 ID 集合与
   * 去重后把译文贴回 detected 的副本，再带上 flows 走 validate。解码层未落地，先抛 TODO。
   */
  static translateDetected(response: string, detected: MangaTranslatedRegion[],
    flows: MangaDialogueFlow[] = []): MangaTranslationPlan {
    throw new Error('TODO: MangaTranslationPlan.translateDetected 依赖 kotlinx.serialization Json，尚未落地');
  }

  /** 上游 companion.unwrap：去掉 ``` 代码围栏（纯字符串处理，无依赖）。 */
  static unwrap(response: string): string {
    const trimmed = response.trim();
    if (trimmed.startsWith('```')) {
      const firstLine = trimmed.indexOf('\n');
      const body = firstLine < 0 ? '' : trimmed.substring(firstLine + 1);
      const lastFence = body.lastIndexOf('```');
      return (lastFence < 0 ? body : body.substring(0, lastFence)).trim();
    }
    return trimmed;
  }
}

/** Core bands partition the page. Overlap provides context without duplicated output rows. */
export class MangaTranslationBand {
  readonly top: number;
  readonly bottom: number;
  readonly coreTop: number;
  readonly coreBottom: number;

  constructor(top: number, bottom: number, coreTop: number, coreBottom: number) {
    this.top = top;
    this.bottom = bottom;
    this.coreTop = coreTop;
    this.coreBottom = coreBottom;
  }
}

/** Ordinary pages retain their full reading context, regardless of the original pixel count. */
export function mangaTranslationWholePage(width: number, height: number): boolean {
  return width > 0 && height > 0 && Math.max(width, height) <= Math.min(width, height) * 3;
}

export class MangaTranslationPreview {
  readonly width: number;
  readonly height: number;
  readonly sampleSize: number;

  constructor(width: number, height: number, sampleSize: number) {
    this.width = width;
    this.height = height;
    this.sampleSize = sampleSize;
  }
}

export function mangaTranslationPreview(width: number, height: number, pixels: number = 2 * 1024 * 1024,
  maxSide: number = 3072): MangaTranslationPreview {
  if (!(width > 0 && height > 0 && pixels > 0 && maxSide > 0)) {
    throw new Error('Invalid preview dimensions');
  }
  const scale = Math.min(1, maxSide / Math.max(width, height), Math.sqrt(pixels / (width * height)));
  const targetWidth = Math.max(1, Math.trunc(width * scale));
  const targetHeight = Math.max(1, Math.trunc(height * scale));
  let sample = 1;
  while (Math.trunc(width / (sample * 2)) >= targetWidth && Math.trunc(height / (sample * 2)) >= targetHeight) {
    sample *= 2;
  }
  return new MangaTranslationPreview(targetWidth, targetHeight, sample);
}

/** Prefer an actual gutter; never put a seam inside a detected text block. */
export function mangaTranslationBoundary(nominal: number, minimum: number, maximum: number,
  text: number[][], gaps: number[][]): number {
  const safe = (y: number): boolean => y >= minimum && y <= maximum &&
    !text.some((range: number[]) => range[0] < y && range[1] > y);
  const gapChoices: number[] = [];
  for (const gap of gaps) {
    const low = Math.min(gap[0], gap[1]);
    const high = Math.max(gap[0], gap[1]);
    gapChoices.push(Math.min(high, Math.max(low, nominal)), gap[0], gap[1]);
  }
  const safeGaps = gapChoices.filter((y: number) => safe(y));
  if (safeGaps.length > 0) {
    return safeGaps.reduce((best: number, y: number) =>
      Math.abs(y - nominal) < Math.abs(best - nominal) ? y : best, safeGaps[0]);
  }
  const candidates: number[] = [nominal, minimum, maximum];
  for (const range of text) {
    candidates.push(range[0], range[1]);
  }
  const safeCandidates = candidates.filter((y: number) => safe(y));
  if (safeCandidates.length === 0) {
    throw new Error('Cannot find a translation boundary outside detected text');
  }
  return safeCandidates.reduce((best: number, y: number) =>
    Math.abs(y - nominal) < Math.abs(best - nominal) ? y : best, safeCandidates[0]);
}

export function mangaTranslationBands(width: number, height: number): MangaTranslationBand[] {
  if (!(width >= 1 && width <= 8192 && height >= 1 && height <= 1000000)) {
    throw new Error('Unsupported image dimensions');
  }
  const bands: MangaTranslationBand[] = [];
  let y = 0;
  while (y < height) {
    const band = mangaTranslationBandAt(width, height, y);
    bands.push(band);
    y = band.coreBottom;
  }
  return bands;
}

export function mangaTranslationBandAt(width: number, height: number, top: number): MangaTranslationBand {
  if (!(width >= 1 && width <= 8192 && height >= 1 && height <= 1000000 && top >= 0 && top < height)) {
    throw new Error('Unsupported image dimensions');
  }
  const coreHeight = Math.max(128, Math.min(1536, Math.trunc((3 * 1024 * 1024) / width) - 256));
  const end = Math.min(height, top + coreHeight);
  return new MangaTranslationBand(Math.max(0, top - 128), Math.min(height, end + 128), top, end);
}

export class MangaTranslationResult {
  readonly imagePath: string;
  readonly revision: string;
  readonly canRecompose: boolean;

  constructor(imagePath: string, revision: string, canRecompose: boolean = false) {
    this.imagePath = imagePath;
    this.revision = revision;
    this.canRecompose = canRecompose;
  }
}
