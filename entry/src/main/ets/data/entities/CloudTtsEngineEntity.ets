/**
 * CloudTtsEngineEntity — 上游 data/entities/CloudTtsEngineEntity.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 cloud_tts_engines；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class CloudTtsEngineEntity {
  id: string = '';
  name: string = '';
  provider: string = '';
  baseUrl: string = '';
  apiKey: string = '';
  secretKey: string = '';
  region: string = '';
  appId: string = '';
  model: string = '';
  optionsJson: string = '{}';
  enabled: boolean = true;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
