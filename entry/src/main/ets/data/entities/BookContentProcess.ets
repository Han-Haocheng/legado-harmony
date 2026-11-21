/**
 * BookContentProcess — 上游 data/entities/BookContentProcess.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 book_content_processes；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class BookContentProcess {
  id: string = '';
  bookUrl: string = '';
  chapterIndex: number | null = null;
  kind: string = '';
  /** 上游 STAGE_CONTENT */
  stage: string = 'content';
  /** 上游 TARGET_SELECTION */
  target: string = 'selection';
  anchorJson: string = '';
  actionJson: string = '';
  styleJson: string | null = null;
  /** 上游 SOURCE_USER */
  source: string = 'user';
  aiArtifactId: string | null = null;
  sourceContentHash: string | null = null;
  enabled: boolean = true;
  sortOrder: number = 0;
  /** 上游 STATUS_ACTIVE */
  status: number = 1;
  schemaVersion: number = 1;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
