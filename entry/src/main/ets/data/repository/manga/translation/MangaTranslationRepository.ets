/**
 * MangaTranslationRepository —— 上游 data/repository/manga/translation/MangaTranslationRepository.kt（1216 行）
 * 的第一轮移植：类骨架 + 成员清单 + **所有纯计算成员的真实现**；依赖像素层 / Room DAO / JSON 编解码的
 * 成员只留签名 + TODO（不造替身，不写透传桩）。
 *
 * 判类口径（docs/arkts-three-layer-spec.md §2 Q1–Q3）：本文件全部落在**数据面**（仓库/存储/缓存策略 + 纯计算）。
 *   纯计算           —— 脱离 Bitmap / 文件系统可算，本轮真实现并出对拍数字；
 *   依赖现有 .ets    —— 复用同目录或 domain 层已落地实现，不复制第二份（见下「复用清单」）；
 *   像素·只留签名    —— 需要 Bitmap/PixelMap 编解码、Canvas 绘制、端侧模型推理，留签名 + TODO(依赖像素层)；
 *   DAO/JSON·签名    —— 需要 AppDatabase 的 DAO 或 kotlinx.serialization 等价物，留签名 + TODO。
 *
 * 复用清单（不复制第二份）：
 *   - utils/Crypto.ets:sha256                —— 上游私有 hash()/ByteArray.hex() 的等价物（UTF-8 → SHA-256 → 小写 hex）；
 *   - utils/FileUtils.ets                    —— 上游 java.io.File 的 IO 子集（writeTextAtomic/readText/exist/delete/
 *                                                listDirsAndFiles/createFolderIfNotExist/getPathFromRoot/getName）；
 *   - domain/model/manga/MangaTranslation.ets —— 全部模型 + mangaTranslationResolvedEngine（上游 resolvedEngine 扩展）；
 *   - MangaPaddleModelCatalog.directory/supports、MangaGoogleTranslator.VERSION、MangaInpaintEngine 的
 *     downloadable/cacheIdentity、MangaLocalOcrEngine 的 downloadable、MangaOcrOptions.analysisIdentity —— 逐项复用；
 *   - data/repository/manga/engine/MangaLocalEngine.ets —— 端侧能力的 available/requireInpaint（本文件只读 available）。
 *
 * 形态映射（本仓惯例）：suspend → async/Promise；Flow<T> → Promise 快照（gateway 已按此收敛）；
 *   data class → class + 字段 + copy 等价方法（with*）；Mutex.withLock → 本端单线程事件循环下按调用顺序串行
 *   （见 storageNote 注释）；File → 路径字符串 + FileUtils。
 *
 * C 类平台替身（docs/known-deviations.md 口径）：
 *   - kotlinx.serialization Json（encodeDefaults / ignoreUnknownKeys）→ **无等价物**：BookState / GlobalSettings /
 *     PublishedPage / MangaTranslationPlan 的编解码一律 TODO，不用 JSON.parse + 手写映射冒充；
 *   - Android AtomicFile（.bak 恢复 + NIO ATOMIC_MOVE）→ FileUtils.writeTextAtomic（临时文件 + rename），
 *     可证范围：单机单进程的「要么旧全量、要么新全量」；失效范围：没有 fsync、没有 .bak 恢复语义；
 *   - java.io.File.length() → fileIo.statSync(path).size；File.listFiles() → FileUtils.listDirsAndFiles；
 *   - Kotlin Float 的 toString（1.0f → "1.0"）→ mangaKotlinFloatText：可证范围 0.5..2 内 float32 可精确表示的值与整数；
 *     失效范围：其余小数（Math.fround 后 String() 会给出长尾），只会让缓存 key 串不同（缓存未命中），不会算出不同排版；
 *   - kotlin data class toString（fingerprint 里的 defaultParams）→ mangaGenerationParamsText，字段顺序取
 *     domain/model/AiModels.ets 的 AiGenerationParams 构造顺序。
 *
 * TODO 汇总（详见各方法体）：像素层 14 项、端侧模型 3 项、AI 网关 4 项、Room DAO 1 项、JSON 编解码 11 项。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import {
  MangaBubbleSource, MangaComposition, MangaLocator, MangaTranslatedRegion,
  MangaTranslateEngine, MangaTranslationBand, MangaTranslationGlobalSettings, MangaTranslationPage,
  MangaTranslationPlan, MangaTranslationProgress, MangaTranslationResult, MangaTranslationSettings,
  mangaTranslationResolvedEngine,
} from '../../../../domain/model/manga/MangaTranslation';
// MangaDialogueFlow 定义在 MangaAiGeometry（MangaTranslation 只是 import 未 re-export）
import { MangaDialogueFlow } from '../../../../domain/model/manga/MangaAiGeometry';
import {
  MangaInpaintEngine, mangaInpaintEngineCacheIdentity, mangaInpaintEngineDownloadable,
} from '../../../../domain/model/manga/MangaInpaintEngine';
import { MangaLocalOcrEngine, mangaLocalOcrEngineDownloadable } from '../../../../domain/model/manga/MangaOcrEngine';
import { MangaCloudOcrProvider } from '../../../../domain/model/manga/MangaCloudOcr';
import { AiReasoningLevel, aiReasoningLevelStorageValue } from '../../../../domain/model/manga/MangaTranslationDeps';
import { AiGenerationParams, AiModelConfig } from '../../../../domain/model/AiModels';
import { MangaTranslationGateway } from '../../../../domain/gateway/MangaTranslationGateway';
import { TranslationSettingsGateway } from '../../../../domain/gateway/TranslationSettingsGateway';
import { AiTextGateway } from '../../../../domain/gateway/AiTextGateway';
// 上游构造参数 profiles: AiProfileGateway；本端该端口定义在 domain/usecase/GenerateChapterSummaryUseCase.ets（AI 领域尚未拆出独立 gateway 文件）
// type-only：该端口所在文件 import 了 data/entities，值导入会形成 data → domain/usecase → data 循环
import type { AiProfileGateway } from '../../../../domain/usecase/GenerateChapterSummaryUseCase';
import { MangaLocalEngine } from '../../manga/engine/MangaLocalEngine';
import { MangaGoogleTranslator } from './MangaGoogleTranslator';
import { MangaPaddleModelCatalog } from './MangaPaddleModelCatalog';
import { sha256 } from '../../../../utils/Crypto';
import { FileUtils } from '../../../../utils/FileUtils';

// ============================ ORACLE-BEGIN 纯计算区（可脱 UI 对拍） ============================

/** 上游 private companion object 的 RENDER_VERSION（注释同上游：24 几何 11、25 几何 13 补气泡遮罩）。 */
export const MANGA_RENDER_VERSION: number = 25;

/** 上游 mergeTerms 的 takeLast(500)。 */
const MANGA_TERM_LIMIT: number = 500;

/** 上游 setGlossary 的 require(terms.size <= 500)。 */
const MANGA_GLOSSARY_LIMIT: number = 500;

/** 目录与文件名常量（上游用字面量散落各处，这里收拢，值逐字相同）。 */
const MANGA_ROOT_DIR: string = 'manga-translation';
const MANGA_GLOBAL_FILE: string = 'settings.json';
const MANGA_BOOK_FILE: string = 'book.json';

/** 上游 private fun hash(value: String) = SHA-256(value.toByteArray()).hex()；复用 utils/Crypto.ets。 */
export function mangaHash(value: string): string {
  return sha256(value);
}

/** 上游 enum.toString()：Kotlin 枚举常量名。 */
export function mangaLocatorName(value: MangaLocator): string {
  switch (value) {
    case MangaLocator.AI: return 'AI';
    case MangaLocator.LOCAL: return 'LOCAL';
    case MangaLocator.CLOUD: return 'CLOUD';
    default: return 'AI';
  }
}

export function mangaCompositionName(value: MangaComposition): string {
  switch (value) {
    case MangaComposition.SMART: return 'SMART';
    case MangaComposition.PATCH: return 'PATCH';
    case MangaComposition.AI_REPAIR: return 'AI_REPAIR';
    case MangaComposition.AI_REGION: return 'AI_REGION';
    case MangaComposition.AI_PAGE: return 'AI_PAGE';
    default: return 'SMART';
  }
}

export function mangaBubbleSourceName(value: MangaBubbleSource): string {
  switch (value) {
    case MangaBubbleSource.DEVICE: return 'DEVICE';
    case MangaBubbleSource.AI: return 'AI';
    case MangaBubbleSource.OUTLINE: return 'OUTLINE';
    case MangaBubbleSource.OFF: return 'OFF';
    case MangaBubbleSource.AUTO: return 'AUTO';
    default: return 'DEVICE';
  }
}

export function mangaTranslateEngineName(value: MangaTranslateEngine): string {
  switch (value) {
    case MangaTranslateEngine.AI: return 'AI';
    case MangaTranslateEngine.GOOGLE: return 'GOOGLE';
    case MangaTranslateEngine.FOLLOW_SETTINGS: return 'FOLLOW_SETTINGS';
    default: return 'AI';
  }
}

export function mangaLocalOcrEngineName(value: MangaLocalOcrEngine): string {
  switch (value) {
    case MangaLocalOcrEngine.ML_KIT: return 'ML_KIT';
    case MangaLocalOcrEngine.PADDLE_V5: return 'PADDLE_V5';
    case MangaLocalOcrEngine.PADDLE_V6_SMALL: return 'PADDLE_V6_SMALL';
    case MangaLocalOcrEngine.PADDLE_V6_MEDIUM: return 'PADDLE_V6_MEDIUM';
    case MangaLocalOcrEngine.PADDLE_V6_MANGA: return 'PADDLE_V6_MANGA';
    case MangaLocalOcrEngine.PADDLE_V5_KOREAN: return 'PADDLE_V5_KOREAN';
    case MangaLocalOcrEngine.PADDLE_V5_ESLAV: return 'PADDLE_V5_ESLAV';
    case MangaLocalOcrEngine.PADDLE_V6_TINY: return 'PADDLE_V6_TINY';
    default: return 'ML_KIT';
  }
}

/** 上游 enum.toString()：云端 OCR provider 的常量名（上游直接参与 analysisKey 拼接）。 */
export function mangaCloudOcrProviderName(value: MangaCloudOcrProvider): string {
  switch (value) {
    case MangaCloudOcrProvider.BAIDU: return 'BAIDU';
    case MangaCloudOcrProvider.TENCENT: return 'TENCENT';
    case MangaCloudOcrProvider.PADDLE: return 'PADDLE';
    case MangaCloudOcrProvider.PADDLE_SERVER: return 'PADDLE_SERVER';
    default: return 'BAIDU';
  }
}

/** 上游 `"${it.defaultParams}"`（kotlin data class toString）；null 时上游输出 "null"。 */
export function mangaGenerationParamsText(params: AiGenerationParams | null): string {
  if (params === null) {
    return 'null';
  }
  return 'AiGenerationParams(temperature=' + String(params.temperature) +
    ', maxOutputTokens=' + String(params.maxOutputTokens) +
    ', topP=' + String(params.topP) +
    ', reasoningLevel=' + String(params.reasoningLevel) + ')';
}

/** 上游 fingerprint(model)：模型身份串，参与分析/合成缓存键。 */
export function mangaModelFingerprint(model: AiModelConfig | null): string {
  if (model === null) {
    return '';
  }
  const sorted: string[] = model.capabilities.slice();
  sorted.sort();
  return model.id + '|' + model.modelId + '|' + model.provider.baseUrl + '|' + model.provider.protocol + '|' +
    model.provider.chatPath + '|' + model.provider.responsesPath + '|' + model.provider.messagesPath + '|' +
    mangaGenerationParamsText(model.defaultParams) + '|[' + sorted.join(', ') + ']';
}

/** 上游 `"${settings.fontScale}"`（Kotlin Float.toString）。语义见文件头 C 类替身说明。 */
export function mangaKotlinFloatText(value: number): string {
  const single = Math.fround(value);
  if (!Number.isFinite(single)) {
    return String(single);
  }
  const text = String(single);
  return text.indexOf('.') < 0 && text.indexOf('e') < 0 && text.indexOf('E') < 0 ? text + '.0' : text;
}

/** 上游 data class MangaTranslationSettings 的 copy(...) 子集：null 表示「不改这个字段」。 */
export class MangaSettingsPatch {
  automatic: boolean | null = null;
  locator: MangaLocator | null = null;
  composition: MangaComposition | null = null;
  textEngine: MangaTranslateEngine | null = null;
  fontScale: number | null = null;
  inpaintEngine: MangaInpaintEngine | null = null;
  bubbleSource: MangaBubbleSource | null = null;
}

/** 上游 settings.copy(...) 的等价物：逐字段带过去，只有 patch 里非 null 的字段被替换。 */
export function mangaSettingsCopyWith(source: MangaTranslationSettings, patch: MangaSettingsPatch): MangaTranslationSettings {
  return new MangaTranslationSettings(
    patch.automatic === null ? source.automatic : patch.automatic,
    source.retryCount,
    source.sourceLanguage,
    source.targetLanguage,
    patch.locator === null ? source.locator : patch.locator,
    patch.composition === null ? source.composition : patch.composition,
    patch.textEngine === null ? source.textEngine : patch.textEngine,
    source.modelId,
    source.imageModelId,
    source.imageEditPath,
    patch.fontScale === null ? source.fontScale : patch.fontScale,
    source.reasoningLevel,
    source.localOcrEngine,
    source.ocrModelId,
    source.cloudOcrProvider,
    source.ocrOptions,
    source.geometryDiagnostics,
    patch.inpaintEngine === null ? source.inpaintEngine : patch.inpaintEngine,
    patch.bubbleSource === null ? source.bubbleSource : patch.bubbleSource);
}

function mangaSettingsWithAutomatic(source: MangaTranslationSettings, automatic: boolean): MangaTranslationSettings {
  const patch = new MangaSettingsPatch();
  patch.automatic = automatic;
  return mangaSettingsCopyWith(source, patch);
}

function mangaSettingsWithBubbleSource(source: MangaTranslationSettings, bubbleSource: MangaBubbleSource): MangaTranslationSettings {
  const patch = new MangaSettingsPatch();
  patch.bubbleSource = bubbleSource;
  return mangaSettingsCopyWith(source, patch);
}

function mangaSettingsWithInpaintEngine(source: MangaTranslationSettings, inpaintEngine: MangaInpaintEngine): MangaTranslationSettings {
  const patch = new MangaSettingsPatch();
  patch.inpaintEngine = inpaintEngine;
  return mangaSettingsCopyWith(source, patch);
}

function mangaSettingsWithLocator(source: MangaTranslationSettings, locator: MangaLocator): MangaTranslationSettings {
  const patch = new MangaSettingsPatch();
  patch.locator = locator;
  return mangaSettingsCopyWith(source, patch);
}

function mangaSettingsWithTextEngine(source: MangaTranslationSettings, textEngine: MangaTranslateEngine): MangaTranslationSettings {
  const patch = new MangaSettingsPatch();
  patch.textEngine = textEngine;
  return mangaSettingsCopyWith(source, patch);
}

/** 上游 MangaTranslationGlobalSettings.copy(defaults = ...)。 */
export function mangaGlobalWithDefaults(global: MangaTranslationGlobalSettings,
  defaults: MangaTranslationSettings): MangaTranslationGlobalSettings {
  return new MangaTranslationGlobalSettings(global.automatic, defaults);
}

/**
 * 上游判定 `AiReasoningLevel.entries.any { it.storageValue == settings.reasoningLevel }`：
 * 本端枚举不能反射 entries，按同一枚举的成员列表逐个比对（不是另立一套规则）。
 */
export function mangaIsKnownReasoningStorageValue(value: string): boolean {
  const levels: AiReasoningLevel[] = [AiReasoningLevel.OFF, AiReasoningLevel.AUTO, AiReasoningLevel.LOW,
    AiReasoningLevel.MEDIUM, AiReasoningLevel.HIGH, AiReasoningLevel.XHIGH, AiReasoningLevel.MAX];
  for (const level of levels) {
    if (aiReasoningLevelStorageValue(level) === value) {
      return true;
    }
  }
  return false;
}

/** 上游 aiReasoningLevelStorageValue(AiReasoningLevel.AUTO)，用于 analysisKey 的 reasoning 分支。 */
export function mangaAutoReasoningStorageValue(): string {
  return aiReasoningLevelStorageValue(AiReasoningLevel.AUTO);
}

/** 上游 inline fun require(cond) { ... }：失败抛错（消息文案是本端 Error，不是 R.string）。 */
function mangaRequire(condition: boolean, message: string): void {
  if (!condition) {
    throw new Error(message);
  }
}

/**
 * 上游 validateSettings(settings)（含 engine(settings) == AI || composition != AI_PAGE 这条）。
 * textEngine 由调用方用 this.engine(settings) 解析后传入，保持本函数纯计算。
 */
export function mangaValidateSettings(settings: MangaTranslationSettings, textEngine: MangaTranslateEngine): void {
  mangaRequire(settings.retryCount >= 0 && settings.retryCount <= 10, 'Invalid retry count');
  mangaRequire(settings.targetLanguage.trim().length > 0 && settings.targetLanguage.length <= 80, 'Invalid target language');
  mangaRequire(settings.sourceLanguage.trim().length > 0 && settings.sourceLanguage.length <= 80, 'Invalid source language');
  mangaRequire(settings.fontScale >= 0.5 && settings.fontScale <= 2, 'Invalid font scale');
  settings.ocrOptions.validate();
  mangaRequire(mangaIsKnownReasoningStorageValue(settings.reasoningLevel), 'Invalid reasoning level');
  mangaRequire(textEngine === MangaTranslateEngine.AI || settings.composition !== MangaComposition.AI_PAGE,
    'The selected engine cannot run full-page edits');
}

/**
 * 上游 usable(settings)：没有本地推理能力的产品上把端侧选择规范化掉。
 * localAvailable 由调用方传 this.localEngine.available，保持纯计算（对拍可变）。
 */
export function mangaUsableSettings(settings: MangaTranslationSettings, localAvailable: boolean): MangaTranslationSettings {
  const current = settings.bubbleSource === MangaBubbleSource.AUTO
    ? mangaSettingsWithBubbleSource(settings, MangaBubbleSource.DEVICE) : settings;
  if (localAvailable) {
    return current;
  }
  const detectable = current.bubbleSource === MangaBubbleSource.DEVICE
    ? mangaSettingsWithBubbleSource(current, MangaBubbleSource.OFF) : current;
  const normalized = detectable.inpaintEngine === MangaInpaintEngine.BUILTIN
    ? detectable : mangaSettingsWithInpaintEngine(detectable, MangaInpaintEngine.BUILTIN);
  if (normalized.locator !== MangaLocator.LOCAL) {
    return normalized;
  }
  const fallback = mangaSettingsWithLocator(normalized, MangaLocator.AI);
  const downgraded = fallback.textEngine !== MangaTranslateEngine.AI && fallback.ocrModelId.trim().length === 0
    ? mangaSettingsWithTextEngine(fallback, MangaTranslateEngine.AI) : fallback;
  return mangaSettingsWithAutomatic(downgraded, false);
}

/** 上游 engine(settings) = settings.resolvedEngine(translationSettings.currentSettings.provider)。 */
export function mangaResolvedEngine(settings: MangaTranslationSettings, globalProvider: string): MangaTranslateEngine {
  return mangaTranslationResolvedEngine(settings, globalProvider);
}

/** 上游 private data class BookState（@Serializable，字段 + copy 等价 with*）。 */
export class MangaBookState {
  readonly settings: MangaTranslationSettings;
  readonly useGlobal: boolean;
  readonly automaticOverride: boolean | null;
  readonly customized: boolean;
  readonly terms: Map<string, string>;
  readonly termRevision: number;
  readonly blockedTerms: Set<string>;

  constructor(settings: MangaTranslationSettings = new MangaTranslationSettings(), useGlobal: boolean = true,
    automaticOverride: boolean | null = null, customized: boolean = false,
    terms: Map<string, string> = new Map<string, string>(), termRevision: number = 0,
    blockedTerms: Set<string> = new Set<string>()) {
    this.settings = settings;
    this.useGlobal = useGlobal;
    this.automaticOverride = automaticOverride;
    this.customized = customized;
    this.terms = terms;
    this.termRevision = termRevision;
    this.blockedTerms = blockedTerms;
  }

  withSettings(settings: MangaTranslationSettings): MangaBookState {
    return new MangaBookState(settings, this.useGlobal, this.automaticOverride, this.customized,
      this.terms, this.termRevision, this.blockedTerms);
  }

  withTerms(terms: Map<string, string>): MangaBookState {
    return new MangaBookState(this.settings, this.useGlobal, this.automaticOverride, this.customized,
      terms, this.termRevision, this.blockedTerms);
  }

  withGlossary(terms: Map<string, string>, termRevision: number,
    blockedTerms: Set<string>): MangaBookState {
    return new MangaBookState(this.settings, this.useGlobal, this.automaticOverride, this.customized,
      terms, termRevision, blockedTerms);
  }

  withUseGlobalSettings(useGlobal: boolean, customized: boolean,
    settings: MangaTranslationSettings): MangaBookState {
    return new MangaBookState(settings, useGlobal, this.automaticOverride, customized,
      this.terms, this.termRevision, this.blockedTerms);
  }

  withUpdated(stored: MangaTranslationSettings, automaticOverride: boolean | null, useGlobal: boolean,
    customized: boolean): MangaBookState {
    return new MangaBookState(stored, useGlobal, automaticOverride, customized,
      this.terms, this.termRevision, this.blockedTerms);
  }
}

/** 上游 private data class Models（analysis / image / ocr / cloud）。 */
export class MangaRepoModels {
  readonly analysis: AiModelConfig | null;
  readonly image: AiModelConfig | null;
  readonly ocr: AiModelConfig | null;
  readonly cloud: string;

  constructor(analysis: AiModelConfig | null, image: AiModelConfig | null,
    ocr: AiModelConfig | null = null, cloud: string = '') {
    this.analysis = analysis;
    this.image = image;
    this.ocr = ocr;
    this.cloud = cloud;
  }
}

/** 上游 private fun effective(state, global)：合并态 + usable 规范化。 */
export function mangaEffectiveState(state: MangaBookState, global: MangaTranslationGlobalSettings,
  localAvailable: boolean): MangaBookState {
  const base = state.useGlobal ? global.defaults : state.settings;
  const combined = mangaSettingsWithAutomatic(base,
    state.automaticOverride === null ? global.automatic : state.automaticOverride);
  return state.withSettings(mangaUsableSettings(combined, localAvailable));
}

/**
 * 上游 analysisKey(source, state, model, ocr, cloud)：付费分析的缓存身份。
 * textEngine 由调用方 engine(state.settings) 解析后传入（上游在函数内调用 engine()；纯计算区不能读 gateway）。
 */
export function mangaAnalysisKey(source: string, state: MangaBookState, model: AiModelConfig | null,
  ocr: AiModelConfig | null, cloud: string, textEngine: MangaTranslateEngine): string {
  const settings = state.settings;
  const legacy = mangaHash('analysis-v1|' + source + '|' + settings.sourceLanguage + '|' +
    settings.targetLanguage + '|' + mangaLocatorName(settings.locator) + '|' + state.termRevision + '|' +
    mangaModelFingerprint(model));
  let base: string;
  if (settings.composition === MangaComposition.AI_PAGE) {
    base = legacy;
  } else if (settings.locator === MangaLocator.LOCAL) {
    const engine = settings.localOcrEngine;
    const revision = mangaLocalOcrEngineDownloadable(engine) && engine !== MangaLocalOcrEngine.PADDLE_V5
      ? '|' + MangaPaddleModelCatalog.directory(engine) : '';
    base = mangaHash(legacy + '|source-geometry-v3|' + mangaLocalOcrEngineName(engine) + revision);
  } else if (settings.locator === MangaLocator.CLOUD) {
    base = mangaHash(legacy + '|cloud-ocr-v2|' + mangaCloudOcrProviderName(settings.cloudOcrProvider) + '|' + cloud);
  } else if (ocr !== null) {
    base = mangaHash(legacy + '|separate-ocr-v1|' + mangaModelFingerprint(ocr));
  } else {
    base = legacy;
  }
  const options = settings.composition !== MangaComposition.AI_PAGE && settings.locator !== MangaLocator.AI
    ? settings.ocrOptions.analysisIdentity(settings.locator === MangaLocator.LOCAL &&
      mangaLocalOcrEngineDownloadable(settings.localOcrEngine)) : '';
  let effective = options.length === 0 ? base : mangaHash(base + options);
  if (textEngine !== MangaTranslateEngine.AI) {
    effective = mangaHash(effective + '|' + MangaGoogleTranslator.VERSION);
  }
  let bubbled = effective;
  if (settings.locator === MangaLocator.AI && settings.composition !== MangaComposition.AI_PAGE) {
    const bubble = settings.bubbleSource === MangaBubbleSource.DEVICE ? MangaBubbleSource.AUTO : settings.bubbleSource;
    bubbled = mangaHash(effective + '|bubble-' + mangaBubbleSourceName(bubble));
  }
  const input = settings.locator === MangaLocator.AI && settings.composition !== MangaComposition.AI_PAGE
    ? mangaHash(bubbled + '|ai-typesetting-v4-response') : bubbled;
  return settings.reasoningLevel === mangaAutoReasoningStorageValue() ||
    settings.composition === MangaComposition.AI_PAGE
    ? input : mangaHash(input + '|reasoning-v1|' + settings.reasoningLevel);
}

/** 上游 renderKey(analysis, state, models, version = RENDER_VERSION)：合成图的缓存身份。 */
export function mangaRenderKey(analysis: string, state: MangaBookState, models: MangaRepoModels,
  version: number = MANGA_RENDER_VERSION): string {
  const settings = state.settings;
  const fontPart = settings.composition === MangaComposition.SMART ||
    settings.composition === MangaComposition.PATCH || settings.composition === MangaComposition.AI_REPAIR
    ? mangaKotlinFloatText(settings.fontScale) : mangaKotlinFloatText(1);
  let key = 'render-v' + version + '|' + analysis + '|' + mangaCompositionName(settings.composition) + '|' +
    fontPart + '|' + settings.imageEditPath + '|' + String(settings.geometryDiagnostics) + '|' +
    mangaModelFingerprint(models.image);
  if (settings.composition === MangaComposition.SMART && mangaInpaintEngineDownloadable(settings.inpaintEngine)) {
    key += '|' + mangaInpaintEngineCacheIdentity(settings.inpaintEngine);
  }
  return mangaHash(key);
}

/** 上游 ownedFlows(flows, regions)：只留仍被本带区域引用的对话流，并裁掉无关 regionId。 */
export function mangaOwnedFlows(flows: MangaDialogueFlow[],
  regions: MangaTranslatedRegion[]): MangaDialogueFlow[] {
  const ids = new Set<string>();
  for (const region of regions) {
    ids.add(region.id);
  }
  const out: MangaDialogueFlow[] = [];
  for (const flow of flows) {
    const kept: string[] = [];
    for (const regionId of flow.regionIds) {
      if (ids.has(regionId)) {
        kept.push(regionId);
      }
    }
    if (kept.length > 0) {
      // 上游 flow.copy(regionIds = kept) 的等价物：新值对象，字段不变
      out.push(new MangaDialogueFlow(flow.id, kept));
    }
  }
  return out;
}

/**
 * 上游 mergeTerms 的纯内核：`(terms.filterKeys { it !in blocked } + state.terms).entries.toList().takeLast(500)`。
 * Map 的「+」语义（已有键保位置、值取后者）与 JS Map 的 set 语义一致。
 */
export function mangaMergeTermMap(incoming: Map<string, string>, blockedTerms: Set<string>,
  current: Map<string, string>): Map<string, string> {
  const merged = new Map<string, string>();
  incoming.forEach((value: string, key: string) => {
    if (!blockedTerms.has(key)) {
      merged.set(key, value);
    }
  });
  current.forEach((value: string, key: string) => {
    merged.set(key, value);
  });
  const keys: string[] = [];
  merged.forEach((value: string, key: string) => {
    keys.push(key);
  });
  const start = keys.length > MANGA_TERM_LIMIT ? keys.length - MANGA_TERM_LIMIT : 0;
  const out = new Map<string, string>();
  for (let i = start; i < keys.length; i++) {
    const value = merged.get(keys[i]);
    if (value !== undefined) {
      out.set(keys[i], value);
    }
  }
  return out;
}

/** 上游 PublishedPage.canRecompose = width > 0 && height > 0 && chunks.isNotEmpty()。 */
export function mangaCanRecompose(width: number, height: number, chunkCount: number): boolean {
  return width > 0 && height > 0 && chunkCount > 0;
}

/**
 * 上游 renderedFile 的纯内核：指针文件内容必须形如 `<key>-….png`、不含路径分隔符。
 * 返回可用文件名，不合规返回 null（调用方再判文件长度）。
 */
export function mangaLatestPointerName(pointerText: string, key: string): string | null {
  const name = pointerText;
  const valid = name.startsWith(key + '-') && name.endsWith('.png') &&
    name.indexOf('/') < 0 && name.indexOf('\\') < 0;
  return valid ? name : null;
}

/** 上游 prepareAnalysis 对缓存分区的 require(...)：整页连续、核心带首尾贴合、上下文带越界检查。 */
export function mangaValidateAnalysisBands(bands: MangaTranslationBand[], height: number): void {
  mangaRequire(bands.length > 0, 'Invalid cached analysis partition');
  if (bands.length === 0) {
    return;
  }
  mangaRequire(bands[0].coreTop === 0, 'Invalid cached analysis partition');
  mangaRequire(bands[bands.length - 1].coreBottom === height, 'Invalid cached analysis partition');
  for (const band of bands) {
    mangaRequire(band.top >= 0 && band.top <= band.coreTop && band.coreTop < band.coreBottom &&
      band.coreBottom <= band.bottom && band.bottom <= height, 'Invalid cached analysis partition');
  }
  for (let i = 0; i + 1 < bands.length; i++) {
    mangaRequire(bands[i].coreBottom === bands[i + 1].coreTop, 'Invalid cached analysis partition');
  }
}

/** 上游 mergeTerms 的提前返回条件：没有任何「新且未被屏蔽」的词条就不写盘。 */
export function mangaHasNewTerms(incoming: Map<string, string>, current: Map<string, string>,
  blockedTerms: Set<string>): boolean {
  let found = false;
  incoming.forEach((value: string, key: string) => {
    if (!current.has(key) && !blockedTerms.has(key)) {
      found = true;
    }
  });
  return found;
}

/** 上游 setGlossary 的 require(...)：词条数与键值长度上限。 */
export function mangaValidateGlossary(terms: Map<string, string>): void {
  mangaRequire(terms.size <= MANGA_GLOSSARY_LIMIT, 'Too many glossary terms');
  terms.forEach((value: string, key: string) => {
    mangaRequire(key.trim().length > 0 && key.length <= 80 && value.trim().length > 0 && value.length <= 80,
      'Invalid glossary entry');
  });
}

/** 上游 update(bookUrl, transform) 的纯内核（含 outputChanged / automaticOverride / useGlobal / customized 判定）。 */
export function mangaUpdateReducer(state: MangaBookState, global: MangaTranslationGlobalSettings,
  transform: (settings: MangaTranslationSettings) => MangaTranslationSettings,
  localAvailable: boolean,
  resolveEngine: (settings: MangaTranslationSettings) => MangaTranslateEngine): MangaBookState {
  const current = mangaEffectiveState(state, global, localAvailable).settings;
  const settings = mangaUsableSettings(transform(current), localAvailable);
  // 上游 validateSettings 内部调用 engine(settings)；纯计算区不能读 gateway，故由调用方给解析器
  mangaValidateSettings(settings, resolveEngine(settings));
  const currentWithoutAutomatic = mangaSettingsWithAutomatic(current, false);
  const settingsWithoutAutomatic = mangaSettingsWithAutomatic(settings, false);
  const outputChanged = !mangaSettingsEqual(currentWithoutAutomatic, settingsWithoutAutomatic);
  const stored = state.useGlobal && !outputChanged
    ? mangaSettingsWithAutomatic(state.settings, settings.automatic) : settings;
  let automaticOverride: boolean | null = state.automaticOverride;
  if (current.automatic !== settings.automatic) {
    automaticOverride = settings.automatic;
  }
  return state.withUpdated(stored, automaticOverride, state.useGlobal && !outputChanged,
    state.customized || outputChanged);
}

/** 上游 data class 相等（copy(automatic=false) != copy(automatic=false) 的比较）：逐字段 value equality。 */
export function mangaSettingsEqual(a: MangaTranslationSettings, b: MangaTranslationSettings): boolean {
  return a.automatic === b.automatic && a.retryCount === b.retryCount &&
    a.sourceLanguage === b.sourceLanguage && a.targetLanguage === b.targetLanguage &&
    a.locator === b.locator && a.composition === b.composition && a.textEngine === b.textEngine &&
    a.modelId === b.modelId && a.imageModelId === b.imageModelId && a.imageEditPath === b.imageEditPath &&
    a.fontScale === b.fontScale && a.reasoningLevel === b.reasoningLevel &&
    a.localOcrEngine === b.localOcrEngine && a.ocrModelId === b.ocrModelId &&
    a.cloudOcrProvider === b.cloudOcrProvider && a.geometryDiagnostics === b.geometryDiagnostics &&
    a.inpaintEngine === b.inpaintEngine && a.bubbleSource === b.bubbleSource &&
    mangaOcrOptionsEqual(a, b);
}

function mangaOcrOptionsEqual(a: MangaTranslationSettings, b: MangaTranslationSettings): boolean {
  const left = a.ocrOptions;
  const right = b.ocrOptions;
  return left.detectionProfile === right.detectionProfile &&
    left.probabilityThreshold === right.probabilityThreshold &&
    left.boxScoreThreshold === right.boxScoreThreshold && left.unclipRatio === right.unclipRatio &&
    left.upscale2x === right.upscale2x && left.invert === right.invert && left.binarize === right.binarize;
}

/** 上游 getPath/File(root, …).resolve(name)：路径拼接（不含 mkdirs 副作用）。 */
export function mangaTranslationRootPath(filesDir: string): string {
  return FileUtils.getPathFromRoot(filesDir, [MANGA_ROOT_DIR]);
}

export function mangaGlobalFilePath(filesDir: string): string {
  return FileUtils.getPathFromRoot(filesDir, [MANGA_ROOT_DIR, MANGA_GLOBAL_FILE]);
}

export function mangaBookDirectoryPath(filesDir: string, bookUrl: string): string {
  return FileUtils.getPathFromRoot(filesDir, [MANGA_ROOT_DIR, sha256(bookUrl)]);
}

export function mangaTextCachePath(filesDir: string, bookUrl: string): string {
  return FileUtils.getPathFromRoot(filesDir, [MANGA_ROOT_DIR, sha256(bookUrl), 'texts']);
}

// ============================ ORACLE-END ============================

/**
 * 上游 MangaTranslationRepository（class + companion）。
 *
 * 说明：上游用 Mutex 串行化 storage/work；本端同一 isolate 内没有抢占式并发，构造函数注入的 gateway 也是
 * Promise 串行调用，故不移植 Mutex（并发语义差异见各方法注释）。hash 目录/文件命名逐字保留。
 */
export class MangaTranslationRepository implements MangaTranslationGateway {
  private readonly filesDir: string;
  private readonly cacheDir: string;
  private readonly localEngine: MangaLocalEngine;
  private readonly translationSettings: TranslationSettingsGateway;
  private readonly profiles: AiProfileGateway | null;
  private readonly ai: AiTextGateway | null;
  private readonly books: Map<string, MangaBookState> = new Map<string, MangaBookState>();
  private global: MangaTranslationGlobalSettings | null = null;

  constructor(filesDir: string, cacheDir: string, localEngine: MangaLocalEngine,
    translationSettings: TranslationSettingsGateway, profiles: AiProfileGateway | null = null,
    ai: AiTextGateway | null = null) {
    this.filesDir = filesDir;
    this.cacheDir = cacheDir;
    this.localEngine = localEngine;
    this.translationSettings = translationSettings;
    this.profiles = profiles;
    this.ai = ai;
  }

  /** [依赖现有 .ets] 上游 globalFile()：filesDir/manga-translation/settings.json（含 mkdirs）。 */
  globalFile(): string {
    const path = mangaGlobalFilePath(this.filesDir);
    FileUtils.createFolderIfNotExist(FileUtils.getPathFromRoot(this.filesDir, [MANGA_ROOT_DIR]));
    return path;
  }

  /** [依赖现有 .ets] 上游 directory(bookUrl)：filesDir/manga-translation/<sha256(bookUrl)>（含 mkdirs）。 */
  directory(bookUrl: string): string {
    const path = mangaBookDirectoryPath(this.filesDir, bookUrl);
    FileUtils.createFolderIfNotExist(FileUtils.getPathFromRoot(this.filesDir, [MANGA_ROOT_DIR]));
    FileUtils.createFolderIfNotExist(path);
    return path;
  }

  /** [依赖现有 .ets] 上游 textCacheDirectory(bookUrl)：book 目录下 texts/（含 mkdirs）。 */
  textCacheDirectory(bookUrl: string): string {
    const path = mangaTextCachePath(this.filesDir, bookUrl);
    FileUtils.createFolderIfNotExist(path);
    return path;
  }

  /** [依赖现有 .ets] 上游 engine(settings)：合并态读全局翻译 provider。 */
  engine(settings: MangaTranslationSettings): MangaTranslateEngine {
    return mangaResolvedEngine(settings, this.translationSettings.currentSettings.provider);
  }

  /** [依赖现有 .ets] 上游 usable(settings)：读 this.localEngine.available。 */
  usable(settings: MangaTranslationSettings): MangaTranslationSettings {
    return mangaUsableSettings(settings, this.localEngine.available);
  }

  /** [纯计算] 上游 validateSettings(settings) */
  validateSettings(settings: MangaTranslationSettings): void {
    mangaValidateSettings(settings, this.engine(settings));
  }

  /** [纯计算] 上游 effective(state, global) */
  effective(state: MangaBookState, global: MangaTranslationGlobalSettings): MangaBookState {
    return mangaEffectiveState(state, global, this.localEngine.available);
  }

  /** [纯计算] 上游 fingerprint(model) */
  fingerprint(model: AiModelConfig | null): string {
    return mangaModelFingerprint(model);
  }

  /** [纯计算] 上游 analysisKey(source, state, model, ocr, cloud) */
  analysisKey(source: string, state: MangaBookState, model: AiModelConfig | null,
    ocr: AiModelConfig | null = null, cloud: string = ''): string {
    return mangaAnalysisKey(source, state, model, ocr, cloud, this.engine(state.settings));
  }

  /** [纯计算] 上游 renderKey(analysis, state, models, version) */
  renderKey(analysis: string, state: MangaBookState, models: MangaRepoModels,
    version: number = MANGA_RENDER_VERSION): string {
    return mangaRenderKey(analysis, state, models, version);
  }

  /** [纯计算] 上游 hash(value) */
  hash(value: string): string {
    return mangaHash(value);
  }

  /**
   * [依赖 JSON·签名] 上游 globalState()：读 settings.json 后缓存。
   * TODO(依赖 JSON 编解码层): kotlinx.serialization Json(encodeDefaults=true) 无等价物；
   *   本端只有 domain/model/manga/MangaJsonElement.ets 的**只读**解析器，写回需要手写编码器，
   *   按 MangaTranslationPlan.parse 的既有口径（JSON.parse + 手写映射不冒充）留 TODO。
   */
  async globalState(): Promise<MangaTranslationGlobalSettings> {
    throw new Error('TODO(依赖 JSON 编解码层): globalState 需要 settings.json 的反序列化');
  }

  /**
   * [依赖 JSON·签名] 上游 inline fun <reified T> readStored(file, fallback)：解析失败回落默认值 +
   *   现场复制 .corrupt。ArkTS 没有 reified 泛型，按调用点拆成 readGlobalSettings/readBookState 两个入口，
   *   两者同样依赖 JSON 编解码层，故本轮只留说明。
   */
  async readStoredGlobal(): Promise<MangaTranslationGlobalSettings> {
    throw new Error('TODO(依赖 JSON 编解码层): readStored(globalFile)');
  }

  /** [依赖 JSON·签名] 上游 readStored(book.json) */
  async readStoredBook(bookUrl: string): Promise<MangaBookState> {
    throw new Error('TODO(依赖 JSON 编解码层): readStored(book.json)');
  }

  /** [依赖 JSON·签名] 上游 globalSettings(): Flow —— 网关已收敛为 Promise 快照。 */
  async globalSettings(): Promise<MangaTranslationGlobalSettings> {
    throw new Error('TODO(依赖 JSON 编解码层): globalSettings 需要 globalState()');
  }

  /** [依赖 JSON·签名] 上游 updateGlobal(transform) */
  async updateGlobal(transform: (settings: MangaTranslationGlobalSettings) => MangaTranslationGlobalSettings): Promise<void> {
    throw new Error('TODO(依赖 JSON 编解码层): updateGlobal 需要 settings.json 的序列化写回');
  }

  /** [依赖 JSON·签名] 上游 book(bookUrl)：按需读 book.json 并缓存。 */
  async book(bookUrl: string): Promise<MangaBookState> {
    throw new Error('TODO(依赖 JSON 编解码层): book 需要 book.json 的反序列化');
  }

  /** [依赖 JSON·签名] 上游 mutate(bookUrl, transform)：改内存 + 写 book.json。 */
  async mutate(bookUrl: string, transform: (state: MangaBookState) => MangaBookState): Promise<void> {
    throw new Error('TODO(依赖 JSON 编解码层): mutate 需要 book.json 的序列化写回');
  }

  /** [依赖 JSON·签名] 上游 effectiveBook(bookUrl) */
  async effectiveBook(bookUrl: string): Promise<MangaBookState> {
    throw new Error('TODO(依赖 JSON 编解码层): effectiveBook 需要 book() + globalState()');
  }

  /** [依赖 JSON·签名] 上游 useGlobalSettings(bookUrl): Flow<Boolean> */
  async useGlobalSettings(bookUrl: string): Promise<boolean> {
    throw new Error('TODO(依赖 JSON 编解码层): useGlobalSettings 需要 book()');
  }

  /** [依赖 JSON·签名] 上游 setUseGlobalSettings(bookUrl, enabled) */
  async setUseGlobalSettings(bookUrl: string, enabled: boolean): Promise<void> {
    throw new Error('TODO(依赖 JSON 编解码层): setUseGlobalSettings 需要 globalState() + mutate()');
  }

  /** [依赖 JSON·签名] 上游 settings(bookUrl): Flow<MangaTranslationSettings> */
  async settings(bookUrl: string): Promise<MangaTranslationSettings> {
    throw new Error('TODO(依赖 JSON 编解码层): settings 需要 book() + globalState()');
  }

  /** [依赖 JSON·签名] 上游 storedSettings(bookUrl)：未降级的存储值。 */
  async storedSettings(bookUrl: string): Promise<MangaTranslationSettings> {
    throw new Error('TODO(依赖 JSON 编解码层): storedSettings 需要 book() + globalState()');
  }

  /**
   * [依赖 JSON·签名] 上游 update(bookUrl, transform)。
   * 纯内核 mangaUpdateReducer 已落地并由本方法调用；只差 mutate 的持久化。
   */
  async update(bookUrl: string,
    transform: (settings: MangaTranslationSettings) => MangaTranslationSettings): Promise<void> {
    const global = await this.globalState();
    await this.mutate(bookUrl, (state: MangaBookState): MangaBookState =>
      mangaUpdateReducer(state, global, transform, this.localEngine.available,
        (next: MangaTranslationSettings): MangaTranslateEngine => this.engine(next)));
  }

  /** [依赖 JSON·签名] 上游 fail-fast 校验通过后回写词表（无 DAO 参与）。 */
  async setGlossary(bookUrl: string, terms: Map<string, string>): Promise<void> {
    mangaValidateGlossary(terms);
    await this.mutate(bookUrl, (state: MangaBookState): MangaBookState => {
      const blocked = new Set<string>();
      state.blockedTerms.forEach((key: string) => {
        blocked.add(key);
      });
      state.terms.forEach((value: string, key: string) => {
        if (!terms.has(key)) {
          blocked.add(key);
        }
      });
      terms.forEach((value: string, key: string) => {
        blocked.delete(key);
      });
      const copied = new Map<string, string>();
      terms.forEach((value: string, key: string) => {
        copied.set(key, value);
      });
      return state.withGlossary(copied, state.termRevision + 1, blocked);
    });
  }

  /** [依赖 JSON·签名] 上游 glossary(bookUrl) */
  async glossary(bookUrl: string): Promise<Map<string, string>> {
    throw new Error('TODO(依赖 JSON 编解码层): glossary 需要 book()');
  }

  /** [依赖 JSON·签名] 上游 translationModel(settings)：显式选择或章节翻译预设。 */
  async translationModel(settings: MangaTranslationSettings): Promise<AiModelConfig | null> {
    throw new Error('TODO(依赖 AI 领域): translationModel 需要 AiProfileGateway.getModelConfig/getTaskPreset');
  }

  /**
   * [依赖 AI 领域·签名] 上游 models(settings)：解析 analysis/image/ocr/cloud 四个模型并逐项校验能力。
   * TODO(依赖 AI 领域): AiCapability.VISION/IMAGE_EDITING、AiImageModels.editProtocol/isTextModel/outputCapabilities
   *   与 AiProtocol.imageProtocols 的完整校验链都未落地（见 domain/model/AiModels.ets 的已落子集）。
   */
  async models(settings: MangaTranslationSettings): Promise<MangaRepoModels> {
    throw new Error('TODO(依赖 AI 领域): models 需要模型能力校验链');
  }

  /**
   * [像素·只留签名] 上游 detectContainers(bitmap, source)。
   * TODO(依赖端侧模型): localEngine.detectBubbles 已是 image.PixelMap 版；本方法只做「来源门控 + 失败降级」，
   *   依赖 MangaLocalEngineUnavailableException / MangaLocalEngineFailureException 与 R.string 文案，
   *   等位图层接入时一起落。
   */
  async detectContainers(bitmap: object, source: MangaBubbleSource = MangaBubbleSource.DEVICE): Promise<object[]> {
    throw new Error('TODO(依赖端侧模型): detectContainers 需要 PixelMap 与本地引擎异常映射');
  }

  /** [依赖 JSON·签名] 上游 published(bookUrl, sourceHash)：读 <hash>.published.json 并校验文件名。 */
  published(bookUrl: string, sourceHash: string): object | null {
    throw new Error('TODO(依赖 JSON 编解码层): published 需要 PublishedPage 反序列化');
  }

  /** [依赖 JSON·签名] 上游 savePublished(bookUrl, sourceHash, saved, preserveExisting)。 */
  async savePublished(bookUrl: string, sourceHash: string, saved: object, preserveExisting: boolean = false): Promise<object> {
    throw new Error('TODO(依赖 JSON 编解码层): savePublished 需要 PublishedPage 序列化');
  }

  /**
   * [依赖现有 .ets] 上游 renderedFile(bookUrl, key)：指针文件 → 具体 png，回落到 <key>.png。
   * 指针内容解析用纯函数 mangaLatestPointerName；文件长度用 fileIo.statSync（上游 File.length()）。
   */
  renderedFile(bookUrl: string, key: string): string | null {
    const dir = this.directory(bookUrl);
    const pointer = FileUtils.getPathFromRoot(dir, [key + '.latest']);
    if (FileUtils.exist(pointer)) {
      const name = mangaLatestPointerName(FileUtils.readText(pointer), key);
      if (name !== null) {
        const candidate = FileUtils.getPathFromRoot(dir, [name]);
        if (MangaTranslationRepository.fileLength(candidate) > 0) {
          return candidate;
        }
      }
    }
    const plain = FileUtils.getPathFromRoot(dir, [key + '.png']);
    return MangaTranslationRepository.fileLength(plain) > 0 ? plain : null;
  }

  /** java.io.File.length() → fileIo.statSync().size（不存在返回 0）。 */
  private static fileLength(path: string): number {
    if (!FileUtils.exist(path)) {
      return 0;
    }
    try {
      return fs.statSync(path).size;
    } catch (err) {
      return 0;
    }
  }

  /**
   * [像素·只留签名] 上游 cached(page)：命中已合成结果。
   * TODO(依赖像素层 + JSON 编解码层): 需要 decoderFactory/source() 取源图哈希、published() 读锚点。
   */
  async cached(page: MangaTranslationPage): Promise<MangaTranslationResult | null> {
    throw new Error('TODO(依赖像素层): cached 需要 source() 与 published()');
  }

  /**
   * [像素·只留签名] 上游 translate(page, force, progress)：整条付费流水线。
   * TODO(依赖像素层/端侧模型/AI 网关/JSON 编解码层)，缺口逐项：
   *   1. MangaAndroidRegionSource + MangaRegionDecoder（区域解码与 imageSize）；
   *   2. prepareAnalysis/prepareOverlays/encodeTranslated（Canvas/MangaPngWriter/MangaPageComposer.erase/draw）；
   *   3. models()/requestAi/requestValidatedAi（AI 网关）；
   *   4. published()/savePublished()（锚点持久化）。
   */
  async translate(page: MangaTranslationPage, force: boolean,
    progress: (progress: MangaTranslationProgress) => void): Promise<MangaTranslationResult> {
    throw new Error('TODO(依赖像素层): translate 需要区域解码 + 合成 + AI 网关');
  }

  /** [像素·只留签名] 上游 recompose(page, progress)：只用已存锚点本地重合成，不调 AI。 */
  async recompose(page: MangaTranslationPage,
    progress: (progress: MangaTranslationProgress) => void): Promise<MangaTranslationResult> {
    throw new Error('TODO(依赖像素层): recompose 需要锚点解码与 MangaPageComposer 合成');
  }

  /** [像素·只留签名] 上游 prepareAnalysis(...) */
  async prepareAnalysis(decoder: object, bookUrl: string, settings: MangaTranslationSettings,
    models: MangaRepoModels, analysis: string, sourceHash: string, force: boolean,
    progress: (progress: MangaTranslationProgress) => void): Promise<object[]> {
    throw new Error('TODO(依赖像素层): prepareAnalysis 需要 MangaRegionDecoder');
  }

  /** [像素·只留签名] 上游 editAnalysis(...)：图片模型编辑（AI_PAGE/AI_REPAIR/AI_REGION 指令串） */
  async editAnalysis(preview: object, plan: MangaTranslationPlan | null,
    settings: MangaTranslationSettings, imageModel: AiModelConfig | null,
    terms: Map<string, string>): Promise<object> {
    throw new Error('TODO(依赖像素层): editAnalysis 需要 imageEditor 接缝与 Bitmap');
  }

  /** [像素·只留签名] 上游 prepareOverlays(...)：ROI 贴图与擦除 */
  async prepareOverlays(decoder: object, chunks: object[], bookUrl: string,
    settings: MangaTranslationSettings, key: string, force: boolean, renderCount: number,
    progress: (progress: MangaTranslationProgress) => void): Promise<object[]> {
    throw new Error('TODO(依赖像素层): prepareOverlays 需要 Canvas/MangaPageComposer');
  }

  /** [像素·只留签名] 上游 repairLocalBackground(...)：端侧修图（inpaint-2 身份串 + 缓存） */
  async repairLocalBackground(bitmap: object, plan: MangaTranslationPlan,
    protectedRects: object[], before: number[], bookUrl: string,
    engine: MangaInpaintEngine): Promise<void> {
    throw new Error('TODO(依赖端侧模型): repairLocalBackground 需要 localEngine.erase + PixelMap 取像素');
  }

  /** [像素·只留签名] 上游 encodeTranslated(...)：分带 PNG 编码 */
  async encodeTranslated(decoder: object, chunks: object[], overlays: object[],
    rendering: MangaTranslationBand[], output: string, settings: MangaTranslationSettings,
    progress: (progress: MangaTranslationProgress) => void): Promise<void> {
    throw new Error('TODO(依赖像素层): encodeTranslated 需要 MangaPngWriter');
  }

  /** [像素·只留签名] 上游 writeBitmap(file, bitmap) */
  writeBitmap(file: string, bitmap: object): void {
    throw new Error('TODO(依赖像素层): writeBitmap 需要 PixelMap 编码');
  }

  /** [像素·只留签名] 上游 readBitmap(file) */
  readBitmap(file: string): object {
    throw new Error('TODO(依赖像素层): readBitmap 需要 PixelMap 解码');
  }

  /** [像素·只留签名] 上游 analyzeAiTypesetting(...)：AI 识别 + 排版 */
  async analyzeAiTypesetting(bitmap: object, settings: MangaTranslationSettings,
    model: AiModelConfig | null, ocr: AiModelConfig | null, terms: Map<string, string>,
    band: MangaTranslationBand, recent: MangaTranslatedRegion[], phase: MangaTranslationProgress,
    progress: (progress: MangaTranslationProgress) => void, bookUrl: string, sourceHash: string,
    analysis: string, force: boolean): Promise<MangaTranslationPlan> {
    throw new Error('TODO(依赖像素层 + AI 网关): analyzeAiTypesetting 需要位图与 AI 请求');
  }

  /** [像素·只留签名] 上游 analyzeOcr(...)：本地/云端识别 + 纯文字翻译 */
  async analyzeOcr(bitmap: object, bookUrl: string, settings: MangaTranslationSettings,
    model: AiModelConfig | null, terms: Map<string, string>, band: MangaTranslationBand,
    recent: MangaTranslatedRegion[], pageHeight: number, phase: MangaTranslationProgress,
    progress: (progress: MangaTranslationProgress) => void, containers: object[]): Promise<MangaTranslationPlan> {
    throw new Error('TODO(依赖像素层 + 端侧/云端识别): analyzeOcr 需要识别结果');
  }

  /** [依赖 JSON·签名] 上游 translateText(...)：纯文字阶段的唯一入口（按 engine 分流）。 */
  async translateText(userMessage: string, bookUrl: string, detected: MangaTranslatedRegion[],
    flows: MangaDialogueFlow[], settings: MangaTranslationSettings, model: AiModelConfig | null,
    frame: object, phase: MangaTranslationProgress,
    progress: (progress: MangaTranslationProgress) => void): Promise<MangaTranslationPlan> {
    throw new Error('TODO(依赖 JSON 编解码层): translateText 需要 MangaTranslationPlan.translateDetected');
  }

  /** [依赖 AI 领域·签名] 上游 translateTextWithAi(...) */
  async translateTextWithAi(userMessage: string, detected: MangaTranslatedRegion[],
    flows: MangaDialogueFlow[], settings: MangaTranslationSettings, model: AiModelConfig,
    frame: object, phase: MangaTranslationProgress,
    progress: (progress: MangaTranslationProgress) => void): Promise<MangaTranslationPlan> {
    throw new Error('TODO(依赖 AI 领域): translateTextWithAi 需要 requestValidatedAi');
  }

  /**
   * [依赖 AI 领域·签名] 上游 translateTextWithGoogle(...)。
   * TODO(依赖 AI 领域): MangaGoogleTranslator.ets 已落地（translate 已实现），只差 googleTranslate 接缝注入；
   *   本端用 textCacheDirectory(bookUrl) 的 texts/<sha256(key)>.txt 作缓存，与上游一致。
   */
  async translateTextWithGoogle(bookUrl: string, detected: MangaTranslatedRegion[],
    settings: MangaTranslationSettings): Promise<MangaTranslationPlan> {
    throw new Error('TODO(依赖 AI 领域): translateTextWithGoogle 需要 googleTranslate 接缝');
  }

  /** [依赖 AI 领域·签名] 上游 requestAi(...)：带 MangaAiRetryBudget 的重试请求。 */
  async requestAi(messages: object[], settings: MangaTranslationSettings, model: AiModelConfig,
    phase: MangaTranslationProgress, progress: (progress: MangaTranslationProgress) => void,
    retryBudget: object | null = null): Promise<string> {
    throw new Error('TODO(依赖 AI 领域): requestAi 需要 AiTextGateway.generate');
  }

  /** [依赖 AI 领域·签名] 上游 requestValidatedAi(...)：响应校验 + 纠正轮次（共享同一重试预算）。 */
  async requestValidatedAi(messages: object[], settings: MangaTranslationSettings, model: AiModelConfig,
    phase: MangaTranslationProgress, progress: (progress: MangaTranslationProgress) => void,
    frame: object, knownIds: Set<string> | null,
    textOnly: boolean, parse: (response: string) => MangaTranslationPlan): Promise<MangaTranslationPlan> {
    throw new Error('TODO(依赖 AI 领域): requestValidatedAi 需要 requestAi + 纠正轮次');
  }

  /** [像素·只留签名] 上游 recognizeAi(...)：分离视觉识别（独立于翻译模型）。 */
  async recognizeAi(bitmap: object, settings: MangaTranslationSettings, model: AiModelConfig,
    phase: MangaTranslationProgress, progress: (progress: MangaTranslationProgress) => void,
    anchors: object[], sheet: object | null): Promise<MangaTranslationPlan> {
    throw new Error('TODO(依赖像素层 + AI 网关): recognizeAi 需要位图与 requestValidatedAi');
  }

  /** [依赖 JSON·签名] 上游 mergeTerms(bookUrl, terms)：纯内核 mangaMergeTermMap + 提前返回 mangaHasNewTerms。 */
  async mergeTerms(bookUrl: string, terms: Map<string, string>): Promise<void> {
    if (terms.size === 0) {
      return;
    }
    const current = await this.book(bookUrl);
    if (!mangaHasNewTerms(terms, current.terms, current.blockedTerms)) {
      return;
    }
    await this.mutate(bookUrl, (state: MangaBookState): MangaBookState =>
      state.withTerms(mangaMergeTermMap(terms, state.blockedTerms, state.terms)));
  }

  /**
   * [依赖 JSON·签名 + 像素层] 上游 clearPage(page)。
   * TODO(依赖像素层): 需要 source(page) 的源图哈希与 published() 的锚点快照。
   */
  async clearPage(page: MangaTranslationPage): Promise<void> {
    throw new Error('TODO(依赖像素层): clearPage 需要 source() 与 published()');
  }

  /** [依赖现有 .ets] 上游 clear(bookUrl)：删掉本书目录下除 book.json* 以外的一切。 */
  async clear(bookUrl: string): Promise<void> {
    const dir = this.directory(bookUrl);
    const entries = FileUtils.listDirsAndFiles(dir, null);
    if (entries === null) {
      return;
    }
    for (const entry of entries) {
      if (!FileUtils.getName(entry).startsWith(MANGA_BOOK_FILE)) {
        FileUtils.delete(entry, true);
      }
    }
  }

  /** [依赖现有 .ets] 上游 clearAll()：只清每本书的哈希目录，settings.json 与 book.json 保留。 */
  async clearAll(): Promise<void> {
    const root = FileUtils.getPathFromRoot(this.filesDir, [MANGA_ROOT_DIR]);
    const dirs = FileUtils.listDirs(root);
    for (const dir of dirs) {
      const entries = FileUtils.listDirsAndFiles(dir, null);
      if (entries === null) {
        continue;
      }
      for (const entry of entries) {
        if (!FileUtils.getName(entry).startsWith(MANGA_BOOK_FILE)) {
          FileUtils.delete(entry, true);
        }
      }
    }
  }

  /**
   * [像素·只留签名] 上游 source(page)：本地 URI/远端书源 → 临时文件 + SHA-256。
   * TODO(依赖像素层 + Room DAO): 本地分支要 contentResolver 读流；远端分支要
   *   AppDatabase.bookDao.getBook / bookSourceDao.getBookSource + BookHelp.acquireReadingImage。
   */
  async source(page: MangaTranslationPage): Promise<object> {
    throw new Error('TODO(依赖 Room DAO): source 需要 bookDao.getBook/bookSourceDao.getBookSource');
  }

  /** [像素·只留签名] 上游 emitGeometryDiagnostic(...) */
  emitGeometryDiagnostic(bitmap: object, plan: MangaTranslationPlan, bookUrl: string,
    identity: string, band: MangaTranslationBand, phase: MangaTranslationProgress,
    progress: (progress: MangaTranslationProgress) => void): void {
    throw new Error('TODO(依赖像素层): emitGeometryDiagnostic 需要 mangaGeometryDiagnostic');
  }

  /** [依赖现有 .ets] 上游 write(file, text)：FileUtils.writeTextAtomic（临时文件 + rename）。 */
  write(file: string, text: string): void {
    FileUtils.writeTextAtomic(file, text);
  }

  /**
   * [依赖现有 .ets] 上游 atomicWrite(file, write)。
   * FileUtils.writeTextAtomic 只接受文本；二进制写入（PNG）等位图层接入时补 writeBytesAtomic。
   */
  atomicWriteText(file: string, text: string): void {
    FileUtils.writeTextAtomic(file, text);
  }

  /** [像素·只留签名] 上游 image(bitmap, lossless)：压缩 + Base64 → AiImageInput。 */
  image(bitmap: object, lossless: boolean = false): object {
    throw new Error('TODO(依赖像素层): image 需要 PixelMap 压缩与 Base64');
  }
}
