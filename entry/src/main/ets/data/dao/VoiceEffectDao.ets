import { VoiceEffectPreset } from '../entities/VoiceEffectPreset';

/**
 * VoiceEffectDao 存储契约 —— 上游 data/dao/VoiceEffectDao.kt（7 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface VoiceEffectDao {
  /** 上游 Query：SELECT * FROM voice_effect_presets ORDER BY `order`, name COLLATE NOCASE；返回 List<VoiceEffectPreset> */
  getAll(): Promise<VoiceEffectPreset[]>;
  /** 上游 Query：SELECT * FROM voice_effect_presets WHERE name = :name；返回 VoiceEffectPreset? */
  getOne(name: string): Promise<VoiceEffectPreset | null>;
  /** 上游 Query：SELECT COUNT(*) FROM voice_effect_presets；返回 Int */
  count(): Promise<number>;
  /** 上游 Insert；返回 Long */
  insertIgnore(preset: VoiceEffectPreset): Promise<number>;
  /** 上游 Insert；返回 Unit */
  insert(preset: VoiceEffectPreset): Promise<void>;
  /** 上游 Update；返回 Unit */
  update(preset: VoiceEffectPreset): Promise<void>;
  /** 上游 Query：DELETE FROM voice_effect_presets WHERE name = :name；返回 Unit */
  deleteByName(name: string): Promise<void>;
}
