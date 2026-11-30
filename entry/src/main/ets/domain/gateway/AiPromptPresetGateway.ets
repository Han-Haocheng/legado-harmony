import { AiPromptPreset } from '../../data/entities/AiPromptPreset';

/**
 * AiPromptPresetGateway —— 上游 domain/gateway/AiPromptPresetGateway.kt（14 行，8 个方法）逐项复刻。
 *
 * 形态差异：上游把方法分成「sync 变体」（*Sync 后缀，供非挂起上下文）与 suspend 两套；
 * 本端数据层一律 async，所以 8 个方法全部返回 Promise——*Sync 的名字保留（1:1），只是也异步。
 */
export interface AiPromptPresetGateway {
  /** 上游 fun getEnabledByTaskType(taskType: String): List<AiPromptPreset> */
  getEnabledByTaskType(taskType: string): Promise<AiPromptPreset[]>;

  /** 上游 fun countByTaskTypeSync(taskType: String): Int */
  countByTaskTypeSync(taskType: string): Promise<number>;

  /** 上游 fun savePresetsSync(presets: List<AiPromptPreset>) */
  savePresetsSync(presets: AiPromptPreset[]): Promise<void>;

  /** 上游 fun deletePresetSync(id: String) */
  deletePresetSync(id: string): Promise<void>;

  /** 上游 suspend fun countByTaskType(taskType: String): Int */
  countByTaskType(taskType: string): Promise<number>;

  /** 上游 suspend fun savePreset(preset: AiPromptPreset) */
  savePreset(preset: AiPromptPreset): Promise<void>;

  /** 上游 suspend fun savePresets(presets: List<AiPromptPreset>) */
  savePresets(presets: AiPromptPreset[]): Promise<void>;

  /** 上游 suspend fun deletePreset(id: String) */
  deletePreset(id: string): Promise<void>;
}
