import { AiPromptPreset } from '../entities/AiPromptPreset';

/**
 * AiPromptPresetDao 存储契约 —— 上游 data/dao/AiPromptPresetDao.kt（10 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface AiPromptPresetDao {
  /** 上游 Query： select * from ai_prompt_presets where taskType = :taskType and enabled = 1 order by sortNumber, createdAt ；返回 List<AiPromptPreset> */
  getEnabledByTaskType(taskType: string): Promise<AiPromptPreset[]>;
  /** 上游 Query：select * from ai_prompt_presets where id = :id limit 1；返回 AiPromptPreset? */
  getSync(id: string): Promise<AiPromptPreset | null>;
  /** 上游 Query：select * from ai_prompt_presets where taskType = :taskType；返回 List<AiPromptPreset> */
  getAllByTaskType(taskType: string): Promise<AiPromptPreset[]>;
  /** 上游 Query：select count(*) from ai_prompt_presets where taskType = :taskType；返回 Int */
  countByTaskType(taskType: string): Promise<number>;
  /** 上游 Query：select count(*) from ai_prompt_presets where taskType = :taskType；返回 Int */
  countByTaskTypeSync(taskType: string): Promise<number>;
  /** 上游 Insert；返回 Unit */
  upsert(preset: AiPromptPreset): Promise<void>;
  /** 上游 Insert；返回 Unit */
  upsertAll(presets: AiPromptPreset[]): Promise<void>;
  /** 上游 Insert；返回 Unit */
  upsertAllSync(presets: AiPromptPreset[]): Promise<void>;
  /** 上游 Query：delete from ai_prompt_presets where id = :id；返回 Unit */
  delete(id: string): Promise<void>;
  /** 上游 Query：delete from ai_prompt_presets where id = :id；返回 Unit */
  deleteSync(id: string): Promise<void>;
}
