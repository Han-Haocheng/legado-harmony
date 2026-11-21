/**
 * AiProviderProfile — 上游 data/entities/AiProviderProfile.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 ai_provider_profiles；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class AiProviderProfile {
  id: string = '';
  name: string = '';
  protocol: string = '';
  baseUrl: string = '';
  modelsUrl: string | null = null;
  apiKey: string = '';
  /** 上游 AUTH_TYPE_BEARER */
  authType: string = 'bearer';
  secretRef: string | null = null;
  headersJson: string | null = null;
  chatPath: string | null = null;
  responsesPath: string | null = null;
  messagesPath: string | null = null;
  modelsPath: string | null = null;
  customHeadersJson: string | null = null;
  enabled: boolean = true;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
