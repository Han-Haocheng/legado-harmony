/**
 * BookCharacterEvent — 上游 data/entities/BookKnowledge.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 book_character_events；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
import { BookCharacterProfile } from './BookCharacterProfile';

export class BookCharacterEvent {
  id: string = '';
  bookUrl: string = '';
  characterId: string = '';
  chapterIndex: number | null = null;
  chapterTitle: string = '';
  eventTimeText: string = '';
  content: string = '';
  importance: number = 0;
  sourceTextHash: string | null = null;
  evidenceJson: string = '[]';
  source: string = BookCharacterProfile.SOURCE_USER;
  confidence: number = 1;
  schemaVersion: number = 1;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
