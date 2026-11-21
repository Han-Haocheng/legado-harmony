/**
 * BookCharacterProfile — 上游 data/entities/BookKnowledge.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 book_character_profiles；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class BookCharacterProfile {
  id: string = '';
  bookUrl: string = '';
  name: string = '';
  aliasesJson: string = '[]';
  avatarUri: string | null = null;
  tagsJson: string = '[]';
  role: string = '';
  /** 上游 VOICE_GENDER_UNKNOWN */
  voiceGender: string = 'unknown';
  /** 上游 VOICE_AGE_UNKNOWN */
  voiceAgeBand: string = 'unknown';
  personality: string = '';
  summary: string = '';
  /** 上游 STATUS_ACTIVE */
  status: number = 1;
  /** 上游 SOURCE_USER */
  source: string = 'user';
  confidence: number = 1;
  schemaVersion: number = 1;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
