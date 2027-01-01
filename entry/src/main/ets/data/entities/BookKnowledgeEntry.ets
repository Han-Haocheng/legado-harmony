/**
 * BookKnowledgeEntry — 上游 data/entities/BookKnowledge.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 book_knowledge_entries；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
import { BookCharacterProfile } from './BookCharacterProfile';

export class BookKnowledgeEntry {
  id: string = '';
  bookUrl: string = '';
  type: string = '';
  title: string = '';
  keywordsJson: string = '[]';
  content: string = '';
  scopeStartChapter: number | null = null;
  scopeEndChapter: number | null = null;
  priority: number = 0;
  source: string = BookCharacterProfile.SOURCE_USER;
  confidence: number = 1;
  evidenceJson: string = '[]';
  schemaVersion: number = 1;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();

  static readonly TYPE_WORLD_RULE: string = 'world_rule';
  static readonly TYPE_LOCATION: string = 'location';
  static readonly TYPE_FACTION: string = 'faction';
  static readonly TYPE_OBJECT: string = 'object';
  static readonly TYPE_TERMINOLOGY: string = 'terminology';
  static readonly TYPE_TIMELINE: string = 'timeline';
  static readonly TYPE_STYLE: string = 'style';
  static readonly TYPE_THEME: string = 'theme';
}
