import { BookVoiceBindingEntity } from '../entities/BookVoiceBindingEntity';
import { ReadAloudVoiceEntity } from '../entities/ReadAloudVoiceEntity';

/**
 * ReadAloudVoiceDao 存储契约 —— 上游 data/dao/ReadAloudVoiceDao.kt（16 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface ReadAloudVoiceDao {
  /** 上游 Query：select * from read_aloud_voices where excluded = 0 ；返回 Flow<List<ReadAloudVoiceEntity>> */
  observeVoices(): Promise<ReadAloudVoiceEntity[]>;
  /** 上游 Query：select * from read_aloud_voices order by available desc, enabled desc, displayName collate nocase；返回 List<ReadAloudVoiceEntity> */
  getVoices(): Promise<ReadAloudVoiceEntity[]>;
  /** 上游 Query：select * from read_aloud_voices where enabled = 1 and available = 1 and excluded = 0 ；返回 List<ReadAloudVoiceEntity> */
  getEnabledVoices(): Promise<ReadAloudVoiceEntity[]>;
  /** 上游 Query：select count(*) from read_aloud_voices where excluded = 1；返回 Int */
  countExcludedVoices(): Promise<number>;
  /** 上游 Query：select emotionCatalogJson from read_aloud_voices where engineType = 'http' ；返回 String? */
  getHttpEmotionCatalog(engineId: string): Promise<string | null>;
  /** 上游 Query：delete from read_aloud_voices where engineType = 'http' and engineId = :engineId；返回 Unit */
  deleteHttpVoices(engineId: string): Promise<void>;
  /** 上游 Query：delete from read_aloud_voices where engineType = 'http' ；返回 Unit */
  deleteOrphanedHttpVoices(): Promise<void>;
  /** 上游 Insert；返回 Unit */
  upsertVoices(voices: ReadAloudVoiceEntity[]): Promise<void>;
  /** 上游 Query：select * from read_aloud_voices where id = :id limit 1；返回 ReadAloudVoiceEntity? */
  getVoice(id: string): Promise<ReadAloudVoiceEntity | null>;
  /** 上游 Insert；返回 Unit */
  upsertVoice(voice: ReadAloudVoiceEntity): Promise<void>;
  /** 上游 Delete；返回 Unit */
  deleteVoice(voice: ReadAloudVoiceEntity): Promise<void>;
  /** 上游 Query：select * from book_voice_bindings where bookUrl = :bookUrl ；返回 Flow<List<BookVoiceBindingEntity>> */
  observeBindings(bookUrl: string): Promise<BookVoiceBindingEntity[]>;
  /** 上游 Query：select * from book_voice_bindings where bookUrl = :bookUrl ；返回 List<BookVoiceBindingEntity> */
  getBindings(bookUrl: string): Promise<BookVoiceBindingEntity[]>;
  /** 上游 Query：select * from book_voice_bindings where bookUrl = :bookUrl ；返回 BookVoiceBindingEntity? */
  getBinding(bookUrl: string, subjectType: string, subjectId: string): Promise<BookVoiceBindingEntity | null>;
  /** 上游 Insert；返回 Unit */
  upsertBinding(binding: BookVoiceBindingEntity): Promise<void>;
  /** 上游 Delete；返回 Unit */
  deleteBinding(binding: BookVoiceBindingEntity): Promise<void>;
}
