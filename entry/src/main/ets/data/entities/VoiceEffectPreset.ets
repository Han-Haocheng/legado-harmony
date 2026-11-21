/**
 * VoiceEffectPreset — 上游 data/entities/VoiceEffectPreset.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 voice_effect_presets；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class VoiceEffectPreset {
  name: string = '';
  pitch: number = 1;
  speed: number = 1;
  reverbPreset: number = 0;
  metal: boolean = false;
  enabled: boolean = true;
  order: number = 0;
  builtin: boolean = false;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
