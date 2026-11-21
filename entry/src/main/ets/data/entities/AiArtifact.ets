/**
 * AiArtifact — 上游 data/entities/AiArtifact.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 ai_artifacts；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class AiArtifact {
  id: string = '';
  taskType: string = '';
  bookUrl: string = '';
  chapterIndex: number | null = null;
  contentHash: string = '';
  promptHash: string = '';
  modelProfileId: string = '';
  /** 上游 STATUS_PENDING */
  status: number = 0;
  output: string | null = null;
  errorMessage: string | null = null;
  schemaVersion: number = 1;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
