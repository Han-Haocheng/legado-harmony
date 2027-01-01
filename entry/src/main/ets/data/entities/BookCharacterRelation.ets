/**
 * BookCharacterRelation — 上游 data/entities/BookKnowledge.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 book_character_relations；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
import { BookCharacterProfile } from './BookCharacterProfile';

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
  status: number = BookCharacterProfile.STATUS_ACTIVE;
  source: string = BookCharacterProfile.SOURCE_USER;
  confidence: number = 1;
  schemaVersion: number = 1;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
