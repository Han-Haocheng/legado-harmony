/**
 * AiProfileGateway —— 上游 `app/src/main/java/io/legado/app/domain/gateway/AiProfileGateway.kt`（16 个成员）
 * 的本端子集端口。
 *
 * 上游证据（`UPSTREAM.lock` pin commit `2e2c63c3a7d2786719919fd0b11a197af9cf29bd`）：
 *   `:13 interface AiProfileGateway {`  `:14` observeProviders / `:15` observeModels / `:16` observePresets /
 *   `:17` getProvider(id) / `:18` getModel(id) /
 *   `:19 suspend fun getModelConfig(id: String): io.legado.app.domain.model.AiModelConfig?` /
 *   `:20 suspend fun getTaskPreset(taskType: String): AiTaskPresetConfig?` /
 *   `:21` getProviderApiKey / `:22` saveProvider / `:23` saveModel / `:24` importProviderModels /
 *   `:25` setDefaultModel / `:26` saveDefaultChatProfile / `:27-32` saveTaskPreset /
 *   `:33` deleteProvider / `:34` deleteModel。
 *   形态映射（本仓惯例）：suspend → `Promise`；`Flow<List<T>>` → `Promise<T[]>` 快照。
 *
 * 子集口径（2026-11-30 建立本文件）：上游 **13 个非 draft 成员**进接口；3 个 draft 形参成员
 *   （`saveProvider(AiProviderDraft)` / `saveModel(AiModelDraft)` / `saveDefaultChatProfile(AiProfileDraft)`）
 *   留 TODO —— `AiProviderDraft` / `AiModelDraft` / `AiProfileDraft` 目前就地声明在
 *   `data/repository/AiProfileRepository.ets:47-87`（该处 TODO 原文：等 ci-impl / tool-issue 在
 *   domain/model 落地后改为 import），本接口现在 import 它们会把依赖方向反转成 domain → data，
 *   故不进接口。同仓先例：`domain/gateway/ai/AiChatPorts.ets:43-51` 的 `AiProfilePort` 亦为
 *   「上游 AiProfileGateway 的本批子集」。
 *
 * TODO(依赖缺口)：上述 3 个 draft 成员等 `domain/model` 的 AiProfileDraft 一族落地后补进本接口，
 *   并把 `AiProfileRepository.ets` 里的就地声明改成 import；届时 `implements` 无需再改实现签名。
 *
 * 实现类（`grep -rn 'implements AiProfileGateway'`）：`data/repository/AiProfileRepository.ets:92`
 *   的 `AiProfileRepository`。`getModelConfig` 是真实配置读取，不是替身：
 *   `AiProfileDao.getModel(id)` → `model.enabled` 判空 → `getProvider(model.providerId)` →
 *   `provider.enabled` 判空 → `AiProfileRepository.toModelConfig(model, provider)`（`:129-135`，
 *   对应上游 `data/repository/AiProfileRepository.kt` 同名 override）。
 */
import { AiModelProfile } from '../../data/entities/AiModelProfile';
import { AiProviderProfile } from '../../data/entities/AiProviderProfile';
import { AiTaskPreset } from '../../data/entities/AiTaskPreset';
import { AiAvailableModel, AiModelConfig, AiTaskPresetConfig } from '../../domain/model/AiModels';

/**
 * 上游 `domain/gateway/AiProfileGateway.kt:13-35` 的 13 成员子集（顺序与上游一致，仅略去 3 个 draft 形参成员）。
 */
export interface AiProfileGateway {
  /** 上游 `:14 fun observeProviders(): Flow<List<AiProviderProfile>>`（Flow → Promise 快照） */
  observeProviders(): Promise<AiProviderProfile[]>;

  /** 上游 `:15 fun observeModels(): Flow<List<AiModelProfile>>` */
  observeModels(): Promise<AiModelProfile[]>;

  /** 上游 `:16 fun observePresets(): Flow<List<AiTaskPreset>>` */
  observePresets(): Promise<AiTaskPreset[]>;

  /** 上游 `:17 suspend fun getProvider(id: String): AiProviderProfile?` */
  getProvider(id: string): Promise<AiProviderProfile | null>;

  /** 上游 `:18 suspend fun getModel(id: String): AiModelProfile?` */
  getModel(id: string): Promise<AiModelProfile | null>;

  /**
   * 上游 `:19 suspend fun getModelConfig(id: String): io.legado.app.domain.model.AiModelConfig?`。
   * 语义：按模型 id 取「可用」的 provider+model 组合；模型或 provider 任一 `enabled == false` 即返回 null。
   * 这是 `MangaTranslationRepository.translationModel/models` 缺的那一项。
   */
  getModelConfig(id: string): Promise<AiModelConfig | null>;

  /** 上游 `:20 suspend fun getTaskPreset(taskType: String): AiTaskPresetConfig?` */
  getTaskPreset(taskType: string): Promise<AiTaskPresetConfig | null>;

  /** 上游 `:21 suspend fun getProviderApiKey(providerId: String): String` */
  getProviderApiKey(providerId: string): Promise<string>;

  /** 上游 `:24 suspend fun importProviderModels(providerId: String, models: List<AiAvailableModel>): List<AiModelProfile>` */
  importProviderModels(providerId: string, models: AiAvailableModel[]): Promise<AiModelProfile[]>;

  /** 上游 `:25 suspend fun setDefaultModel(modelProfileId: String): AiTaskPresetConfig` */
  setDefaultModel(modelProfileId: string): Promise<AiTaskPresetConfig>;

  /**
   * 上游 `:27-32 suspend fun saveTaskPreset(taskType: String, promptTemplate: String, temperature: Float,
   * maxOutputTokens: Int): AiTaskPresetConfig`。
   * 注：本端实现把后两个形参放宽为 `number | null`（null = 沿用现有预设值），形参双变可满足本签名。
   */
  saveTaskPreset(taskType: string, promptTemplate: string,
    temperature: number, maxOutputTokens: number): Promise<AiTaskPresetConfig>;

  /** 上游 `:33 suspend fun deleteProvider(providerId: String)` */
  deleteProvider(providerId: string): Promise<void>;

  /** 上游 `:34 suspend fun deleteModel(modelId: String)` */
  deleteModel(modelId: string): Promise<void>;
}
