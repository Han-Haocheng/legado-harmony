/**
 * BookOutlineNode — 上游 data/entities/BookKnowledge.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 book_outline_nodes；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
import { BookCharacterProfile } from './BookCharacterProfile';

export class BookOutlineNode {
  id: string = '';
  bookUrl: string = '';
  parentId: string | null = null;
  nodeType: string = '';
  title: string = '';
  summary: string = '';
  startChapterIndex: number | null = null;
  endChapterIndex: number | null = null;
  order: number = 0;
  source: string = BookCharacterProfile.SOURCE_USER;
  confidence: number = 1;
  schemaVersion: number = 1;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();

  static readonly TYPE_BOOK: string = 'book';
  static readonly TYPE_VOLUME: string = 'volume';
  static readonly TYPE_ARC: string = 'arc';
  static readonly TYPE_CHAPTER: string = 'chapter';
  static readonly TYPE_SCENE: string = 'scene';
}
