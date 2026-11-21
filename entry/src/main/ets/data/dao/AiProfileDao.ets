import { AiModelProfile } from '../entities/AiModelProfile';
import { AiProviderProfile } from '../entities/AiProviderProfile';
import { AiTaskPreset } from '../entities/AiTaskPreset';

/**
 * AiProfileDao 存储契约 —— 上游 data/dao/AiProfileDao.kt 的方法逐个对应（本次生成 18 个，未生成 1 个，见文件末尾）。
 *
 * 与上游的形态差异（沿用本端数据层约定）：Room 的同步 / Flow 返回统一成 Promise；
 * 上游查询里的 :param 命名参数在实现里是 ? 占位符，参数顺序即上游首次出现顺序。
 *
 * 关键：本 DAO 查询的历史表（books / book_sources）是 1.0 遗留的 snake_case 列名，
 * 上游 SQL 里的 camelCase 列名已由 harmony/scripts/data/rewrite-dao-sql.mjs 改写，
 * 改写结果见 data/AiProfileDaoImpl.ets 的 SQL 常量。
 */
export interface AiProfileDao {
  /** 上游 @Query：select * from ai_provider_profiles order by createdAt（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  observeProviders(): Promise<AiProviderProfile[]>;

  /** 上游 @Query：select * from ai_model_profiles order by sortNumber, createdAt（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  observeModels(): Promise<AiModelProfile[]>;

  /** 上游 @Query：select * from ai_task_presets order by taskType, sortNumber, createdAt（上游返回 Flow 流式快照，本端无 Flow，改为一次性取当前结果数组） */
  observePresets(): Promise<AiTaskPreset[]>;

  /** 上游 @Query：select * from ai_provider_profiles where id = :id */
  getProvider(id: string): Promise<AiProviderProfile | null>;

  /** 上游 @Query：select * from ai_model_profiles where id = :id */
  getModel(id: string): Promise<AiModelProfile | null>;

  /** 上游 @Query：select * from ai_model_profiles where providerId = :providerId order by sortNumber, createdAt */
  getModelsByProvider(providerId: string): Promise<AiModelProfile[]>;

  /** 上游 @Query：select * from ai_task_presets where id = :id */
  getPreset(id: string): Promise<AiTaskPreset | null>;

  /** 上游 @Query：select * from ai_task_presets where taskType = :taskType and enabled = 1 order by isDefault desc, sortNumber, createdAt limit 1 */
  getDefaultPreset(taskType: string): Promise<AiTaskPreset | null>;

  /** 上游 @Query：select count(*) from ai_provider_profiles */
  countProviders(): Promise<number>;

  /** 上游 @Insert */
  insertProvider(provider: AiProviderProfile): Promise<void>;

  /** 上游 @Insert */
  insertModel(model: AiModelProfile): Promise<void>;

  /** 上游 @Insert */
  insertPreset(preset: AiTaskPreset): Promise<void>;

  /** 上游 @Update */
  updateProvider(provider: AiProviderProfile): Promise<void>;

  /** 上游 @Update */
  updateModel(model: AiModelProfile): Promise<void>;

  /** 上游 @Update */
  updatePreset(preset: AiTaskPreset): Promise<void>;

  /** 上游 @Query：DELETE FROM ai_provider_profiles WHERE id = :providerId */
  deleteProvider(providerId: string): Promise<void>;

  /** 上游 @Query：DELETE FROM ai_model_profiles WHERE id = :modelId */
  deleteModel(modelId: string): Promise<void>;

  /** 上游 @Query：DELETE FROM ai_model_profiles WHERE providerId = :providerId */
  deleteModelsByProvider(providerId: string): Promise<void>;

  // ---------------- 手工补写：@Transaction / 有 Kotlin 函数体的方法（生成器无法机械推出）

  /** 上游 @Transaction：provider / model / preset 三条 upsert 必须同成同败。 */
  upsertProfile(provider: AiProviderProfile, model: AiModelProfile, preset: AiTaskPreset): Promise<void>;
}

/**
 * 未生成的上游方法（本端暂缺，需按下面的原因单独落地）：
 *   - upsertProfile（@Transaction → Unit）：@Transaction 需手写
 */
