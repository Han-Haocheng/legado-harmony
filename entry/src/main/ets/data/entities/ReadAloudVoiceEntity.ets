/**
 * ReadAloudVoiceEntity — 上游 data/entities/ReadAloudSpeech.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 read_aloud_voices；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class ReadAloudVoiceEntity {
  id: string = '';
  engineType: string = '';
  engineId: string = '';
  speakerId: string = '';
  displayName: string = '';
  traitsJson: string = '[]';
  emotionCatalogJson: string = '[]';
  managedBy: string = 'user';
  enabled: boolean = true;
  available: boolean = true;
  excluded: boolean = false;
  revision: number = 0;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
