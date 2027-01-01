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
  voiceGender: string = BookCharacterProfile.VOICE_GENDER_UNKNOWN;
  voiceAgeBand: string = BookCharacterProfile.VOICE_AGE_UNKNOWN;
  personality: string = '';
  summary: string = '';
  status: number = BookCharacterProfile.STATUS_ACTIVE;
  source: string = BookCharacterProfile.SOURCE_USER;
  confidence: number = 1;
  schemaVersion: number = 1;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();

  static readonly STATUS_DRAFT: number = 0;
  static readonly STATUS_ACTIVE: number = 1;
  static readonly STATUS_DISABLED: number = 2;
  static readonly STATUS_DELETED: number = 3;

  static readonly SOURCE_USER: string = 'user';
  static readonly SOURCE_AI: string = 'ai';
  static readonly SOURCE_IMPORT: string = 'import';

  static readonly ROLE_MALE_LEAD: string = 'male_lead';
  static readonly ROLE_FEMALE_LEAD: string = 'female_lead';
  static readonly ROLE_MALE_SUPPORTING: string = 'male_supporting';
  static readonly ROLE_FEMALE_SUPPORTING: string = 'female_supporting';
  static readonly ALL_ROLES: string[] = [
    BookCharacterProfile.ROLE_MALE_LEAD,
    BookCharacterProfile.ROLE_FEMALE_LEAD,
    BookCharacterProfile.ROLE_MALE_SUPPORTING,
    BookCharacterProfile.ROLE_FEMALE_SUPPORTING,
  ];

  static readonly VOICE_GENDER_MALE: string = 'male';
  static readonly VOICE_GENDER_FEMALE: string = 'female';
  static readonly VOICE_GENDER_UNKNOWN: string = 'unknown';
  static readonly ALL_VOICE_GENDERS: string[] = [
    BookCharacterProfile.VOICE_GENDER_MALE,
    BookCharacterProfile.VOICE_GENDER_FEMALE,
    BookCharacterProfile.VOICE_GENDER_UNKNOWN,
  ];

  static readonly VOICE_AGE_CHILD: string = 'child';
  static readonly VOICE_AGE_TEEN: string = 'teen';
  static readonly VOICE_AGE_YOUNG_ADULT: string = 'young_adult';
  static readonly VOICE_AGE_ADULT: string = 'adult';
  static readonly VOICE_AGE_ELDERLY: string = 'elderly';
  static readonly VOICE_AGE_UNKNOWN: string = 'unknown';
  static readonly ALL_VOICE_AGE_BANDS: string[] = [
    BookCharacterProfile.VOICE_AGE_CHILD,
    BookCharacterProfile.VOICE_AGE_TEEN,
    BookCharacterProfile.VOICE_AGE_YOUNG_ADULT,
    BookCharacterProfile.VOICE_AGE_ADULT,
    BookCharacterProfile.VOICE_AGE_ELDERLY,
    BookCharacterProfile.VOICE_AGE_UNKNOWN,
  ];
}
