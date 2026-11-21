/**
 * BookCharacterRelation — 上游 data/entities/BookKnowledge.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 book_character_relations；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class BookCharacterRelation {
  id: string = '';
  bookUrl: string = '';
  fromCharacterId: string = '';
  toCharacterId: string = '';
  relationType: string = '';
  summary: string = '';
  attitude: string = '';
  evidenceJson: string = '[]';
  chapterIndex: number | null = null;
  /** 上游 BookCharacterProfile.STATUS_ACTIVE */
  status: number = 1;
  /** 上游 BookCharacterProfile.SOURCE_USER */
  source: string = 'user';
  confidence: number = 1;
  schemaVersion: number = 1;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
