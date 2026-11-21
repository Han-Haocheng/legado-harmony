/**
 * ChapterSpeechSegmentEntity — 上游 data/entities/ReadAloudSpeech.kt 的数据类逐项复刻（字段名、顺序、默认值）。
 * Room 表 chapter_speech_segments；建表语句见 data/AppDatabaseSchema.ets（列名与上游 schema 完全一致，camelCase）。
 * 上游该类的方法体尚未搬入（见 docs/dev/harmony-data-layer-port.md 的「实体方法」遗留项）。
 */
export class ChapterSpeechSegmentEntity {
  id: string = '';
  analysisId: string = '';
  bookUrl: string = '';
  chapterIndex: number = 0;
  paragraphIndex: number = 0;
  start: number = 0;
  end: number = 0;
  chapterPosition: number = 0;
  text: string = '';
  roleType: string = '';
  characterId: string | null = null;
  characterName: string = '';
  emotion: string = '';
  confidence: number = 0;
  source: string = '';
  userLocked: boolean = false;
  createdAt: number = Date.now();
  updatedAt: number = Date.now();
}
