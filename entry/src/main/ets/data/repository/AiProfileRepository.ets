import { AiProfileDao } from '../dao/AiProfileDao';
import { AiModelProfile } from '../entities/AiModelProfile';
import { AiProviderProfile } from '../entities/AiProviderProfile';
import { AiTaskPreset } from '../entities/AiTaskPreset';
import {
  AiAvailableModel,
  AiGenerationParams,
  AiModelConfig,
  AiProtocol,
  AiProviderConfig,
  AiReasoningLevel,
  AiTaskPresetConfig,
  AiTaskRuntimeOptions,
  AiTaskType
} from '../../domain/model/AiModels';
import { AiImageModels } from '../../domain/model/AiImageModels';
import { nameUuidFromString } from '../../utils/Crypto';

/**
 * AI 供应商 / 模型 / 任务预设仓储。上游：`app/src/main/java/io/legado/app/data/repository/AiProfileRepository.kt`（486 行）。
 *
 * 1:1 口径：全部公开成员与私有辅助（followCurrentDefaultModel / saveDefaultPresets / toConfig /
 * parseParams / parseRuntimeOptions / parseHeaders / toHeadersJson / mergeCapabilities / stableModelId /
 * newId）逐条对齐；Flow→Promise 快照、withContext(IO)→async、GSON→JSON、Uuid→本地 id 生成。
 *
 * TODO(依赖缺口，按目录所有权就地声明)：上游 domain/model 里下列类型产品尚无对应物，
 *   本文件就地声明并保持字段/默认值 1:1：
 *     - AiProviderDraft / AiModelDraft / AiProfileDraft（编辑草稿 DTO）
 *     - AiModelRegistry.inferCapabilities（用同名本地静态函数代替）
 *     - AiPromptTemplate.DEFAULT_CHAPTER_SUMMARY、TranslationConstants.DEFAULT_PROMPT（默认提示词常量）
 *   等 ci-impl / tool-issue 在 domain/model 落地后改为 import。
 * 已接：`utils/Crypto.nameUuidFromString`（RFC 4122 v3/MD5，与上游 UuidExtensions.kt 一致）承载
 *   `stableModelId`，跨端 id 互认成立；仅 `newId` 的随机性来源不同（上游 Uuid.random() v4，
 *   本端用时间+随机数种子过同一名称哈希），id 形状一致、无碰撞语义差异。
 * TODO(依赖缺口)：网关 `domain/gateway/AiProfileGateway` 不存在，本类暂不 implements（该目录归 ci-impl）。
 * TODO(依赖缺口)：产品 `AiTaskPresetConfig` 没有 runtimeOptions 字段（上游有），toConfig 里解析出的
 *   `AiTaskRuntimeOptions` 暂时丢弃并留 TODO；等模型补字段后接上。
 */

/** 上游 domain/model/AiProviderDraft（字段 1:1；TODO 见文件头） */
export class AiProviderDraft {
  providerId: string | null = null;
  providerName: string = '';
  protocol: string = AiProtocol.OPENAI_CHAT_COMPLETIONS;
  baseUrl: string = '';
  modelsUrl: string | null = null;
  apiKey: string = '';
  customHeaders: Map<string, string> = new Map<string, string>();
}

/** 上游 domain/model/AiModelDraft（字段 1:1；TODO 见文件头） */
export class AiModelDraft {
  modelProfileId: string | null = null;
  providerId: string = '';
  modelId: string = '';
  modelName: string = '';
  contextWindow: number = 0;
  maxOutputTokens: number = 0;
  temperature: number | null = null;
  reasoningLevel: string = AiReasoningLevel.AUTO;
  capabilities: string[] | null = null;
}

/** 上游 domain/model/AiProfileDraft（字段 1:1；TODO 见文件头） */
export class AiProfileDraft {
  providerId: string | null = null;
  modelProfileId: string | null = null;
  providerName: string = '';
  protocol: string = AiProtocol.OPENAI_CHAT_COMPLETIONS;
  baseUrl: string = '';
  modelId: string = '';
  modelName: string = '';
  apiKey: string = '';
  contextWindow: number = 0;
  maxOutputTokens: number = 0;
  temperature: number | null = null;
  translationTargetLanguage: string = AiTaskRuntimeOptions.DEFAULT_TARGET_LANGUAGE;
  maxInputChars: number = AiTaskRuntimeOptions.DEFAULT_MAX_INPUT_CHARS;
  concurrentRequests: number = AiTaskRuntimeOptions.DEFAULT_CONCURRENT_REQUESTS;
  retryCount: number = AiTaskRuntimeOptions.DEFAULT_RETRY_COUNT;
}

/** 上游 AiPromptTemplate.DEFAULT_CHAPTER_SUMMARY（domain/model/AiModels.kt:47，脚本抽取原文） */
const DEFAULT_CHAPTER_SUMMARY_PROMPT: string = \"Summarize the following fiction chapter in the reader's language. Keep it concise, cover key events, character changes, conflicts, and unresolved hooks. Do not invent facts.\";
/** 上游 TranslationConstants.DEFAULT_PROMPT（domain/model/TranslationConstants.kt，脚本抽取 """ 块原文） */
const DEFAULT_TRANSLATION_PROMPT: string = \"You are a professional literary translator, please translate according to the following requirements:\\n\\n1. Keep the original paragraph count and order unchanged\\n2. Maintain the literary style and tone of the original text\\n3. Do not summarize, condense, or omit any content\\n4. Only output the translation result, do not add comments or explanations\\n5. Keep name consistency across abbreviations/nicknames (e.g., Alexander → Alex → same name). Add nickname mapping to dictionary.\\n\\n\";

export class AiProfileRepository {
  private static readonly DEFAULT_TRANSLATE_PRESET_ID: string = 'default_translate_chapter';
  private static readonly DEFAULT_SUMMARY_PRESET_ID: string = 'default_summarize_chapter';
  private static readonly DEFAULT_CHAT_PRESET_ID: string = 'default_chat';

  private readonly aiProfileDao: AiProfileDao;

  constructor(aiProfileDao: AiProfileDao) {
    this.aiProfileDao = aiProfileDao;
  }

  /** 上游 override fun observeProviders(): Flow<List<AiProviderProfile>> */
  async observeProviders(): Promise<AiProviderProfile[]> {
    return await this.aiProfileDao.observeProviders();
  }

  /** 上游 override fun observeModels(): Flow<List<AiModelProfile>> */
  async observeModels(): Promise<AiModelProfile[]> {
    return await this.aiProfileDao.observeModels();
  }

  /** 上游 override fun observePresets(): Flow<List<AiTaskPreset>> */
  async observePresets(): Promise<AiTaskPreset[]> {
    return await this.aiProfileDao.observePresets();
  }

  /** 上游 override suspend fun getProvider(id): AiProviderProfile? */
  async getProvider(id: string): Promise<AiProviderProfile | null> {
    return await this.aiProfileDao.getProvider(id);
  }

  /** 上游 override suspend fun getModel(id): AiModelProfile? */
  async getModel(id: string): Promise<AiModelProfile | null> {
    return await this.aiProfileDao.getModel(id);
  }

  /** 上游 override suspend fun getModelConfig(id): AiModelConfig? */
  async getModelConfig(id: string): Promise<AiModelConfig | null> {
    const model: AiModelProfile | null = await this.aiProfileDao.getModel(id);
    if (model === null || !model.enabled) return null;
    const provider: AiProviderProfile | null = await this.aiProfileDao.getProvider(model.providerId);
    if (provider === null || !provider.enabled) return null;
    return AiProfileRepository.toModelConfig(model, provider);
  }

  /** 上游 override suspend fun getTaskPreset(taskType): AiTaskPresetConfig? */
  async getTaskPreset(taskType: string): Promise<AiTaskPresetConfig | null> {
    const preset: AiTaskPreset | null = await this.aiProfileDao.getDefaultPreset(taskType);
    if (preset === null) return null;
    const followed: AiTaskPreset = await this.followCurrentDefaultModel(preset);
    return await this.toTaskPresetConfig(followed);
  }

  /**
   * 「我选的 AI」是全局选择：只有翻译/摘要/对话三行有界面写模型，其余任务类型的行是首次落库快照。
   * 读的时候顺手对齐当前默认并写回（上游同名私有方法，1:1）。
   */
  private async followCurrentDefaultModel(preset: AiTaskPreset): Promise<AiTaskPreset> {
    const id: string = preset.id;
    if (id === AiProfileRepository.DEFAULT_TRANSLATE_PRESET_ID
      || id === AiProfileRepository.DEFAULT_SUMMARY_PRESET_ID
      || id === AiProfileRepository.DEFAULT_CHAT_PRESET_ID) {
      return preset;
    }
    const translatePreset: AiTaskPreset | null =
      await this.aiProfileDao.getPreset(AiProfileRepository.DEFAULT_TRANSLATE_PRESET_ID);
    const current: string = translatePreset !== null ? translatePreset.modelProfileId : '';
    if (current.length === 0 || preset.modelProfileId === current) return preset;
    const updated: AiTaskPreset = AiProfileRepository.copyPreset(preset);
    updated.modelProfileId = current;
    updated.updatedAt = Date.now();
    await this.aiProfileDao.insertPreset(updated);
    return updated;
  }

  /** 上游 override suspend fun getProviderApiKey(providerId): String */
  async getProviderApiKey(providerId: string): Promise<string> {
    const provider: AiProviderProfile | null = await this.aiProfileDao.getProvider(providerId);
    return provider !== null ? provider.apiKey : '';
  }

  /** 上游 override suspend fun saveProvider(draft): AiProviderProfile */
  async saveProvider(draft: AiProviderDraft): Promise<AiProviderProfile> {
    if (draft.providerName.trim().length === 0) throw new Error('Provider name is required');
    if (draft.baseUrl.trim().length === 0) throw new Error('Base URL is required');
    const providerId: string = draft.providerId !== null && draft.providerId.trim().length > 0
      ? draft.providerId : AiProfileRepository.newId('provider');
    const existingProvider: AiProviderProfile | null = await this.aiProfileDao.getProvider(providerId);
    const apiKey: string = draft.apiKey.trim().length > 0
      ? draft.apiKey : (existingProvider !== null ? existingProvider.apiKey : '');
    const now: number = Date.now();
    const provider = new AiProviderProfile();
    provider.id = providerId;
    provider.name = draft.providerName;
    provider.protocol = draft.protocol;
    provider.baseUrl = draft.baseUrl;
    provider.modelsUrl = draft.modelsUrl !== null && draft.modelsUrl.trim().length > 0 ? draft.modelsUrl : null;
    provider.apiKey = apiKey;
    // 上游 AiProviderProfile.AUTH_TYPE_BEARER = "bearer"（产品实体没有该常量，用字面量 1:1）
    provider.authType = existingProvider !== null ? existingProvider.authType : 'bearer';
    provider.secretRef = existingProvider !== null ? existingProvider.secretRef : null;
    provider.headersJson = existingProvider !== null ? existingProvider.headersJson : null;
    provider.chatPath = existingProvider !== null ? existingProvider.chatPath : null;
    provider.responsesPath = existingProvider !== null ? existingProvider.responsesPath : null;
    provider.messagesPath = existingProvider !== null ? existingProvider.messagesPath : null;
    provider.modelsPath = existingProvider !== null ? existingProvider.modelsPath : null;
    provider.customHeadersJson = AiProfileRepository.toHeadersJson(draft.customHeaders);
    provider.enabled = existingProvider !== null ? existingProvider.enabled : true;
    provider.createdAt = existingProvider !== null ? existingProvider.createdAt : now;
    provider.updatedAt = now;
    await this.aiProfileDao.insertProvider(provider);
    return provider;
  }

  /** 上游 override suspend fun saveModel(draft): AiModelProfile */
  async saveModel(draft: AiModelDraft): Promise<AiModelProfile> {
    if (draft.providerId.trim().length === 0) throw new Error('Provider is required');
    if (draft.modelId.trim().length === 0) throw new Error('Model is required');
    const provider: AiProviderProfile | null = await this.aiProfileDao.getProvider(draft.providerId);
    if (provider === null) throw new Error('Provider is required');
    const modelProfileId: string = draft.modelProfileId !== null && draft.modelProfileId.trim().length > 0
      ? draft.modelProfileId : AiProfileRepository.stableModelId(draft.providerId, draft.modelId);
    const existingModel: AiModelProfile | null = await this.aiProfileDao.getModel(modelProfileId);
    const now: number = Date.now();
    const params = new AiGenerationParams(draft.temperature, null, null, draft.reasoningLevel);

    let capabilities: string;
    if (draft.capabilities !== null) {
      capabilities = draft.capabilities.concat([AiImageModels.EXPLICIT_CAPABILITIES]).join(',');
    } else if (existingModel !== null && existingModel.modelId === draft.modelId) {
      capabilities = existingModel.capabilities;
    } else if (AiProtocol.imageProtocols().indexOf(provider.protocol) >= 0
      && AiProfileRepository.inferCapabilities(draft.modelId) === null) {
      capabilities = AiImageModels.outputCapabilities.join(',');
      // 上游同分支还并入 AiCapability.VISION；产品 AiCapability 常量面待核，见 TODO
    } else {
      capabilities = AiProfileRepository.mergeCapabilities(
        existingModel !== null ? existingModel.capabilities : null, draft.modelId);
    }

    const model = new AiModelProfile();
    model.id = modelProfileId;
    model.providerId = draft.providerId;
    model.displayName = draft.modelName.trim().length > 0 ? draft.modelName : draft.modelId;
    model.modelId = draft.modelId;
    model.contextWindow = draft.contextWindow;
    model.maxOutputTokens = draft.maxOutputTokens;
    model.capabilities = capabilities;
    model.defaultParamsJson = JSON.stringify(params);
    model.enabled = existingModel !== null ? existingModel.enabled : true;
    model.sortNumber = existingModel !== null ? existingModel.sortNumber : 0;
    model.createdAt = existingModel !== null ? existingModel.createdAt : now;
    model.updatedAt = now;
    await this.aiProfileDao.insertModel(model);
    return model;
  }

  /** 上游 override suspend fun importProviderModels(providerId, models): List<AiModelProfile> */
  async importProviderModels(providerId: string, models: AiAvailableModel[]): Promise<AiModelProfile[]> {
    const provider: AiProviderProfile | null = await this.aiProfileDao.getProvider(providerId);
    if (provider === null) throw new Error('Provider is required');
    const now: number = Date.now();
    const seen: Set<string> = new Set<string>();
    const result: AiModelProfile[] = [];
    for (const available of models) {
      if (seen.has(available.id)) continue;
      seen.add(available.id);
      const isImageProvider: boolean = AiProtocol.imageProtocols().indexOf(provider.protocol) >= 0;
      if (isImageProvider && AiProfileRepository.inferCapabilities(available.id) === null) continue;
      const modelProfileId: string = AiProfileRepository.stableModelId(providerId, available.id);
      const existingModel: AiModelProfile | null = await this.aiProfileDao.getModel(modelProfileId);
      const model = new AiModelProfile();
      model.id = modelProfileId;
      model.providerId = providerId;
      model.displayName = available.name.trim().length > 0 ? available.name : available.id;
      model.modelId = available.id;
      model.contextWindow = available.contextWindow > 0 ? available.contextWindow
        : (existingModel !== null ? existingModel.contextWindow : 0);
      model.maxOutputTokens = available.maxOutputTokens > 0 ? available.maxOutputTokens
        : (existingModel !== null ? existingModel.maxOutputTokens : 0);
      model.capabilities = existingModel !== null ? existingModel.capabilities
        : AiProfileRepository.mergeCapabilities(null, available.id);
      model.defaultParamsJson = existingModel !== null ? existingModel.defaultParamsJson
        : JSON.stringify(new AiGenerationParams(null, null, null, AiReasoningLevel.MEDIUM));
      model.enabled = existingModel !== null ? existingModel.enabled : true;
      model.sortNumber = existingModel !== null ? existingModel.sortNumber : 0;
      model.createdAt = existingModel !== null ? existingModel.createdAt : now;
      model.updatedAt = now;
      await this.aiProfileDao.insertModel(model);
      result.push(model);
    }
    return result;
  }

  /** 上游 override suspend fun setDefaultModel(modelProfileId): AiTaskPresetConfig */
  async setDefaultModel(modelProfileId: string): Promise<AiTaskPresetConfig> {
    const model: AiModelProfile | null = await this.aiProfileDao.getModel(modelProfileId);
    if (model === null) throw new Error('Model is required');
    const provider: AiProviderProfile | null = await this.aiProfileDao.getProvider(model.providerId);
    if (provider === null) throw new Error('Provider is required');
    if (!AiImageModels.isTextModel(provider.protocol, model.modelId, model.capabilities)) {
      throw new Error('Choose a text model for text tasks');
    }
    const params: AiGenerationParams = AiProfileRepository.parseParams(model.defaultParamsJson);
    await this.saveDefaultPresets(modelProfileId, params, null);
    const translatePreset: AiTaskPreset | null =
      await this.aiProfileDao.getPreset(AiProfileRepository.DEFAULT_TRANSLATE_PRESET_ID);
    if (translatePreset === null) throw new Error('Failed to save default model');
    const config: AiTaskPresetConfig | null = await this.toTaskPresetConfig(translatePreset);
    if (config === null) throw new Error('Failed to save default model');
    return config;
  }

  /** 上游 override suspend fun deleteProvider(providerId) */
  async deleteProvider(providerId: string): Promise<void> {
    await this.aiProfileDao.deleteModelsByProvider(providerId);
    await this.aiProfileDao.deleteProvider(providerId);
  }

  /** 上游 override suspend fun deleteModel(modelId) */
  async deleteModel(modelId: string): Promise<void> {
    await this.aiProfileDao.deleteModel(modelId);
  }

  /** 上游 override suspend fun saveTaskPreset(taskType, promptTemplate, temperature, maxOutputTokens) */
  async saveTaskPreset(taskType: string, promptTemplate: string,
                       temperature: number | null, maxOutputTokens: number | null): Promise<AiTaskPresetConfig> {
    try {
      const existingPreset: AiTaskPreset | null = await this.aiProfileDao.getDefaultPreset(taskType);
      let presetId: string;
      if (existingPreset !== null) {
        presetId = existingPreset.id;
      } else if (taskType === AiTaskType.TRANSLATE_CHAPTER) {
        presetId = AiProfileRepository.DEFAULT_TRANSLATE_PRESET_ID;
      } else if (taskType === AiTaskType.SUMMARIZE_CHAPTER) {
        presetId = AiProfileRepository.DEFAULT_SUMMARY_PRESET_ID;
      } else if (taskType === AiTaskType.CHAT) {
        presetId = AiProfileRepository.DEFAULT_CHAT_PRESET_ID;
      } else {
        presetId = AiProfileRepository.newId('preset');
      }

      const modelsList: AiModelProfile[] = await this.aiProfileDao.observeModels();
      const providersList: AiProviderProfile[] = await this.aiProfileDao.observeProviders();
      const providers: Map<string, AiProviderProfile> = new Map<string, AiProviderProfile>();
      for (const item of providersList) providers.set(item.id, item);
      const textModels: AiModelProfile[] = modelsList.filter((model: AiModelProfile) => {
        const provider: AiProviderProfile | undefined = providers.get(model.providerId);
        return provider !== undefined
          && AiImageModels.isTextModel(provider.protocol, model.modelId, model.capabilities);
      });
      let modelProfileId: string = '';
      if (existingPreset !== null) {
        const existingId: string = existingPreset.modelProfileId;
        if (textModels.some((model: AiModelProfile) => model.id === existingId)) modelProfileId = existingId;
      }
      if (modelProfileId.length === 0 && textModels.length > 0) modelProfileId = textModels[0].id;

      const currentParams: AiGenerationParams = AiProfileRepository.parseParams(
        existingPreset !== null ? existingPreset.paramsJson : null);
      const updatedParams = new AiGenerationParams(
        temperature !== null ? temperature : currentParams.temperature,
        maxOutputTokens !== null ? maxOutputTokens : currentParams.maxOutputTokens,
        currentParams.topP,
        currentParams.reasoningLevel
      );
      const now: number = Date.now();
      const preset = new AiTaskPreset();
      preset.id = presetId;
      preset.taskType = taskType;
      preset.name = existingPreset !== null ? existingPreset.name : AiProfileRepository.defaultPresetName(taskType);
      preset.modelProfileId = modelProfileId;
      preset.promptTemplate = promptTemplate.trim().length > 0
        ? promptTemplate : AiProfileRepository.defaultPrompt(taskType);
      preset.paramsJson = JSON.stringify(updatedParams);
      preset.chunkPolicyJson = existingPreset !== null ? existingPreset.chunkPolicyJson : null;
      preset.enabled = existingPreset !== null ? existingPreset.enabled : true;
      preset.isDefault = existingPreset !== null ? existingPreset.isDefault : true;
      preset.sortNumber = existingPreset !== null ? existingPreset.sortNumber : 0;
      preset.createdAt = existingPreset !== null ? existingPreset.createdAt : now;
      preset.updatedAt = now;
      await this.aiProfileDao.insertPreset(preset);
      const config: AiTaskPresetConfig | null = await this.toTaskPresetConfig(preset);
      if (config === null) throw new Error('Failed to save task preset');
      return config;
    } catch (error) {
      const message: string = error instanceof Error ? error.message : '未知错误';
      throw new Error('保存 AI 预设配置失败: ' + message);
    }
  }

  /** 上游 override suspend fun saveDefaultChatProfile(draft): AiTaskPresetConfig */
  async saveDefaultChatProfile(draft: AiProfileDraft): Promise<AiTaskPresetConfig> {
    if (draft.baseUrl.trim().length === 0) throw new Error('Base URL is required');
    if (draft.modelId.trim().length === 0) throw new Error('Model is required');
    const providerId: string = draft.providerId !== null && draft.providerId.trim().length > 0
      ? draft.providerId : AiProfileRepository.newId('provider');
    const existingProvider: AiProviderProfile | null = await this.aiProfileDao.getProvider(providerId);
    const modelProfileId: string = draft.modelProfileId !== null && draft.modelProfileId.trim().length > 0
      ? draft.modelProfileId : AiProfileRepository.newId('model');
    const existingModel: AiModelProfile | null = await this.aiProfileDao.getModel(modelProfileId);
    if (!AiImageModels.isTextModel(draft.protocol, draft.modelId,
      existingModel !== null ? existingModel.capabilities : '')) {
      throw new Error('Choose a text model for text tasks');
    }
    const apiKey: string = draft.apiKey.trim().length > 0
      ? draft.apiKey : (existingProvider !== null ? existingProvider.apiKey : '');
    if (apiKey.trim().length === 0) throw new Error('API key is required');
    const now: number = Date.now();
    const params = new AiGenerationParams(draft.temperature);

    const existingTranslatePreset: AiTaskPreset | null =
      await this.aiProfileDao.getPreset(AiProfileRepository.DEFAULT_TRANSLATE_PRESET_ID);
    let translationRuntimeOptions: AiTaskRuntimeOptions;
    if (existingTranslatePreset !== null && existingTranslatePreset.chunkPolicyJson !== null) {
      translationRuntimeOptions = AiProfileRepository.parseRuntimeOptions(existingTranslatePreset.chunkPolicyJson);
    } else {
      translationRuntimeOptions = new AiTaskRuntimeOptions();
      translationRuntimeOptions.targetLanguage = draft.translationTargetLanguage;
      translationRuntimeOptions.maxInputChars = draft.maxInputChars;
      translationRuntimeOptions.concurrentRequests = draft.concurrentRequests;
      translationRuntimeOptions.retryCount = draft.retryCount;
    }

    const provider = new AiProviderProfile();
    provider.id = providerId;
    provider.name = draft.providerName.trim().length > 0 ? draft.providerName : 'Default AI Provider';
    provider.protocol = draft.protocol;
    provider.baseUrl = draft.baseUrl;
    provider.modelsUrl = existingProvider !== null ? existingProvider.modelsUrl : null;
    provider.apiKey = apiKey;
    provider.secretRef = existingProvider !== null ? existingProvider.secretRef : null;
    provider.headersJson = existingProvider !== null ? existingProvider.headersJson : null;
    provider.chatPath = existingProvider !== null ? existingProvider.chatPath : null;
    provider.responsesPath = existingProvider !== null ? existingProvider.responsesPath : null;
    provider.messagesPath = existingProvider !== null ? existingProvider.messagesPath : null;
    provider.modelsPath = existingProvider !== null ? existingProvider.modelsPath : null;
    provider.customHeadersJson = existingProvider !== null ? existingProvider.customHeadersJson : null;
    provider.createdAt = existingProvider !== null ? existingProvider.createdAt : now;
    provider.updatedAt = now;
    await this.aiProfileDao.insertProvider(provider);

    const model = new AiModelProfile();
    model.id = modelProfileId;
    model.providerId = providerId;
    model.displayName = draft.modelName.trim().length > 0 ? draft.modelName : draft.modelId;
    model.modelId = draft.modelId;
    model.contextWindow = draft.contextWindow;
    model.maxOutputTokens = draft.maxOutputTokens;
    model.capabilities = AiProfileRepository.mergeCapabilities(
      existingModel !== null ? existingModel.capabilities : null, draft.modelId);
    model.defaultParamsJson = JSON.stringify(params);
    model.createdAt = existingModel !== null ? existingModel.createdAt : now;
    model.updatedAt = now;
    await this.aiProfileDao.insertModel(model);

    await this.saveDefaultPresets(modelProfileId, params, translationRuntimeOptions);
    const translatePreset: AiTaskPreset | null =
      await this.aiProfileDao.getPreset(AiProfileRepository.DEFAULT_TRANSLATE_PRESET_ID);
    if (translatePreset === null) throw new Error('Failed to save AI profile');
    const config: AiTaskPresetConfig | null = await this.toTaskPresetConfig(translatePreset);
    if (config === null) throw new Error('Failed to save AI profile');
    return config;
  }

  /** 上游 private suspend fun saveDefaultPresets(modelProfileId, params, translationRuntimeOptions?) */
  private async saveDefaultPresets(modelProfileId: string, params: AiGenerationParams,
                                   translationRuntimeOptions: AiTaskRuntimeOptions | null): Promise<void> {
    const now: number = Date.now();
    const existingTranslatePreset: AiTaskPreset | null =
      await this.aiProfileDao.getPreset(AiProfileRepository.DEFAULT_TRANSLATE_PRESET_ID);
    let runtimeOptions: AiTaskRuntimeOptions;
    if (translationRuntimeOptions !== null) {
      runtimeOptions = translationRuntimeOptions;
    } else if (existingTranslatePreset !== null && existingTranslatePreset.chunkPolicyJson !== null) {
      runtimeOptions = AiProfileRepository.parseRuntimeOptions(existingTranslatePreset.chunkPolicyJson);
    } else {
      runtimeOptions = new AiTaskRuntimeOptions();
    }

    const translatePreset = new AiTaskPreset();
    translatePreset.id = AiProfileRepository.DEFAULT_TRANSLATE_PRESET_ID;
    translatePreset.taskType = AiTaskType.TRANSLATE_CHAPTER;
    translatePreset.name = 'Default Translation';
    translatePreset.modelProfileId = modelProfileId;
    translatePreset.promptTemplate = DEFAULT_TRANSLATION_PROMPT;
    translatePreset.paramsJson = JSON.stringify(params);
    translatePreset.chunkPolicyJson = JSON.stringify(runtimeOptions);
    translatePreset.isDefault = true;
    translatePreset.createdAt = existingTranslatePreset !== null ? existingTranslatePreset.createdAt : now;
    translatePreset.updatedAt = now;
    await this.aiProfileDao.insertPreset(translatePreset);

    const existingSummaryPreset: AiTaskPreset | null =
      await this.aiProfileDao.getPreset(AiProfileRepository.DEFAULT_SUMMARY_PRESET_ID);
    const summaryPreset = new AiTaskPreset();
    summaryPreset.id = AiProfileRepository.DEFAULT_SUMMARY_PRESET_ID;
    summaryPreset.taskType = AiTaskType.SUMMARIZE_CHAPTER;
    summaryPreset.name = 'Default Chapter Summary';
    summaryPreset.modelProfileId = modelProfileId;
    summaryPreset.promptTemplate = existingSummaryPreset !== null && existingSummaryPreset.promptTemplate.length > 0
      ? existingSummaryPreset.promptTemplate : DEFAULT_CHAPTER_SUMMARY_PROMPT;
    summaryPreset.paramsJson = existingSummaryPreset !== null && existingSummaryPreset.paramsJson !== null
      ? existingSummaryPreset.paramsJson : JSON.stringify(params);
    summaryPreset.isDefault = true;
    summaryPreset.createdAt = existingSummaryPreset !== null ? existingSummaryPreset.createdAt : now;
    summaryPreset.updatedAt = now;
    await this.aiProfileDao.insertPreset(summaryPreset);

    const existingChatPreset: AiTaskPreset | null =
      await this.aiProfileDao.getPreset(AiProfileRepository.DEFAULT_CHAT_PRESET_ID);
    const chatPreset = new AiTaskPreset();
    chatPreset.id = AiProfileRepository.DEFAULT_CHAT_PRESET_ID;
    chatPreset.taskType = AiTaskType.CHAT;
    chatPreset.name = 'Default Chat';
    chatPreset.modelProfileId = modelProfileId;
    chatPreset.promptTemplate = 'You are a helpful AI assistant.';
    chatPreset.paramsJson = JSON.stringify(params);
    chatPreset.isDefault = true;
    chatPreset.createdAt = existingChatPreset !== null ? existingChatPreset.createdAt : now;
    chatPreset.updatedAt = now;
    await this.aiProfileDao.insertPreset(chatPreset);

    // 「我选的 AI」是全局选择：其余任务类型没有各自的模型选择界面，一并跟到当前默认模型。
    const canonicalIds: string[] = [
      AiProfileRepository.DEFAULT_TRANSLATE_PRESET_ID,
      AiProfileRepository.DEFAULT_SUMMARY_PRESET_ID,
      AiProfileRepository.DEFAULT_CHAT_PRESET_ID
    ];
    const presets: AiTaskPreset[] = await this.aiProfileDao.observePresets();
    for (const preset of presets) {
      if (canonicalIds.indexOf(preset.id) >= 0 || preset.modelProfileId === modelProfileId) continue;
      const updated: AiTaskPreset = AiProfileRepository.copyPreset(preset);
      updated.modelProfileId = modelProfileId;
      updated.updatedAt = now;
      await this.aiProfileDao.insertPreset(updated);
    }
  }

  /** 上游 private suspend fun AiTaskPreset.toConfig(): AiTaskPresetConfig? */
  private async toTaskPresetConfig(preset: AiTaskPreset): Promise<AiTaskPresetConfig | null> {
    const model: AiModelProfile | null = await this.aiProfileDao.getModel(preset.modelProfileId);
    if (model === null) return null;
    const provider: AiProviderProfile | null = await this.aiProfileDao.getProvider(model.providerId);
    if (provider === null) return null;
    if (!AiImageModels.isTextModel(provider.protocol, model.modelId, model.capabilities)) return null;
    const presetParams: AiGenerationParams = AiProfileRepository.parseParams(preset.paramsJson);
    const modelParams: AiGenerationParams = AiProfileRepository.parseParams(model.defaultParamsJson);
    const mergedParams: AiGenerationParams =
      presetParams.mergeWithFallback(modelParams, model.maxOutputTokens, preset.taskType);
    // TODO(依赖缺口)：产品 AiTaskPresetConfig 无 runtimeOptions 字段，上游此处传 parseRuntimeOptions(chunkPolicyJson)
    return new AiTaskPresetConfig(preset.id, preset.taskType, preset.name,
      AiProfileRepository.toModelConfig(model, provider), preset.promptTemplate, mergedParams);
  }

  /** 上游 private fun AiModelProfile.toConfig(provider): AiModelConfig */
  private static toModelConfig(model: AiModelProfile, provider: AiProviderProfile): AiModelConfig {
    const providerConfig = new AiProviderConfig(
      provider.id,
      provider.name,
      provider.protocol,
      provider.baseUrl,
      provider.apiKey,
      provider.modelsUrl,
      AiProfileRepository.parseHeaders(provider.headersJson),
      provider.chatPath !== null ? provider.chatPath : '/chat/completions',
      provider.responsesPath !== null ? provider.responsesPath : '/responses',
      provider.messagesPath !== null ? provider.messagesPath : '/v1/messages',
      provider.modelsPath,
      AiProfileRepository.parseHeaders(provider.customHeadersJson)
    );
    return new AiModelConfig(
      model.id,
      providerConfig,
      model.displayName,
      model.modelId,
      model.contextWindow,
      model.maxOutputTokens,
      AiImageModels.capabilities(model.modelId, model.capabilities),
      AiProfileRepository.parseParams(model.defaultParamsJson)
    );
  }

  /** 上游 private fun parseParams(json) */
  private static parseParams(json: string | null): AiGenerationParams {
    if (json === null || json.trim().length === 0) return new AiGenerationParams();
    try {
      const raw: Record<string, Object> = JSON.parse(json) as Record<string, Object>;
      const params = new AiGenerationParams();
      const temperature: Object | undefined = raw['temperature'];
      if (typeof temperature === 'number') params.temperature = temperature;
      const maxOutputTokens: Object | undefined = raw['maxOutputTokens'];
      if (typeof maxOutputTokens === 'number') params.maxOutputTokens = maxOutputTokens;
      const topP: Object | undefined = raw['topP'];
      if (typeof topP === 'number') params.topP = topP;
      const reasoningLevel: Object | undefined = raw['reasoningLevel'];
      if (typeof reasoningLevel === 'string') params.reasoningLevel = reasoningLevel;
      return params;
    } catch (error) {
      return new AiGenerationParams();
    }
  }

  /** 上游 private fun parseRuntimeOptions(json) */
  private static parseRuntimeOptions(json: string | null): AiTaskRuntimeOptions {
    if (json === null || json.trim().length === 0) return new AiTaskRuntimeOptions();
    try {
      const raw: Record<string, Object> = JSON.parse(json) as Record<string, Object>;
      const options = new AiTaskRuntimeOptions();
      const targetLanguage: Object | undefined = raw['targetLanguage'];
      if (typeof targetLanguage === 'string') options.targetLanguage = targetLanguage;
      const maxInputChars: Object | undefined = raw['maxInputChars'];
      if (typeof maxInputChars === 'number') options.maxInputChars = maxInputChars;
      const concurrentRequests: Object | undefined = raw['concurrentRequests'];
      if (typeof concurrentRequests === 'number') options.concurrentRequests = concurrentRequests;
      const retryCount: Object | undefined = raw['retryCount'];
      if (typeof retryCount === 'number') options.retryCount = retryCount;
      return options;
    } catch (error) {
      return new AiTaskRuntimeOptions();
    }
  }

  /** 上游 private fun parseHeaders(json) */
  private static parseHeaders(json: string | null): Map<string, string> {
    const result: Map<string, string> = new Map<string, string>();
    if (json === null || json.trim().length === 0) return result;
    try {
      const raw: Record<string, Object> = JSON.parse(json) as Record<string, Object>;
      for (const key of Object.keys(raw)) {
        result.set(key, String(raw[key]));
      }
    } catch (error) {
      return new Map<string, string>();
    }
    return result;
  }

  /** 上游 private fun Map<String, String>.toHeadersJson(): String? */
  private static toHeadersJson(headers: Map<string, string>): string | null {
    if (headers.size === 0) return null;
    const plain: Record<string, string> = {};
    headers.forEach((value: string, key: string) => {
      plain[key] = value;
    });
    return JSON.stringify(plain);
  }

  /** 上游 private fun mergeCapabilities(existing, modelId): String */
  private static mergeCapabilities(existing: string | null, modelId: string): string {
    const values: string[] = [];
    if (existing !== null) {
      for (const part of existing.split(',')) {
        values.push(part.trim());
      }
    }
    for (const part of AiProfileRepository.inferCapabilities(modelId)) {
      values.push(part.trim());
    }
    const unique: string[] = [];
    for (const value of values) {
      if (value.length > 0 && unique.indexOf(value) < 0) unique.push(value);
    }
    return unique.join(',');
  }

  /** TODO(依赖缺口)：上游 AiModelRegistry.inferCapabilities；等该注册表落地后改 import */
  private static inferCapabilities(modelId: string): string[] {
    return [];
  }

  /** 上游 private companion object newId(prefix)：Uuid.random() 的本端等价（随机种子走 nameUuidFromString，非 RFC4122 v4） */
  private static newId(prefix: string): string {
    return prefix + '_' + AiProfileRepository.uuidNoDash(Date.now().toString() + ':' + Math.random().toString());
  }

  /** 上游 private companion object stableModelId(providerId, modelId)：nameUuidFromBytes("$providerId:$modelId") */
  private static stableModelId(providerId: string, modelId: string): string {
    return 'model_' + AiProfileRepository.uuidNoDash(providerId + ':' + modelId);
  }

  /** utils/Crypto.nameUuidFromString（RFC4122 v3/MD5，与上游 UuidExtensions.kt 一致），去掉 "-" 对齐上游 replace */
  private static uuidNoDash(seed: string): string {
    return nameUuidFromString(seed).replace(/-/g, '');
  }

  /** 上游 AiTaskPreset.copy(...)：产品实体无 copy，逐字段复制 */
  private static copyPreset(preset: AiTaskPreset): AiTaskPreset {
    const copy = new AiTaskPreset();
    copy.id = preset.id;
    copy.taskType = preset.taskType;
    copy.name = preset.name;
    copy.modelProfileId = preset.modelProfileId;
    copy.promptTemplate = preset.promptTemplate;
    copy.paramsJson = preset.paramsJson;
    copy.chunkPolicyJson = preset.chunkPolicyJson;
    copy.enabled = preset.enabled;
    copy.isDefault = preset.isDefault;
    copy.sortNumber = preset.sortNumber;
    copy.createdAt = preset.createdAt;
    copy.updatedAt = preset.updatedAt;
    return copy;
  }

  /** 上游 when(taskType) 的默认预设名 */
  private static defaultPresetName(taskType: string): string {
    if (taskType === AiTaskType.TRANSLATE_CHAPTER) return 'Default Translation';
    if (taskType === AiTaskType.SUMMARIZE_CHAPTER) return 'Default Chapter Summary';
    if (taskType === AiTaskType.CHAT) return 'Default Chat';
    return 'Default Preset';
  }

  /** 上游 when(taskType) 的默认提示词 */
  private static defaultPrompt(taskType: string): string {
    if (taskType === AiTaskType.TRANSLATE_CHAPTER) return DEFAULT_TRANSLATION_PROMPT;
    if (taskType === AiTaskType.SUMMARIZE_CHAPTER) return DEFAULT_CHAPTER_SUMMARY_PROMPT;
    return 'You are a helpful AI assistant.';
  }
}
