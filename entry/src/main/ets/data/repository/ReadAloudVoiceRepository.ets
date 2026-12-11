import { ReadAloudVoice } from '../../model/audio/ReadAloudTypes';
import { BookVoiceBinding } from '../../domain/model/readaloud/BookVoiceBinding';

/**
 * 音色 / 书籍-音色绑定仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/ReadAloudVoiceRepository.kt
 * （138 行，实现 domain/gateway/ReadAloudVoiceGateway）。
 * 唯一实现：ReadAloudVoiceRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 返回/入参用 domain 模型（上游方法签名即 domain 类型；实体 ↔ domain 的映射在上游是同文件扩展函数）。
 * 形态差异（唯一允许）：Flow → Promise 一次性快照。
 */
export interface ReadAloudVoiceRepository {
  /** 上游 override suspend fun <T> withTransaction(block: suspend () -> T): T */
  withTransaction<T>(action: () => Promise<T>): Promise<T>;

  /** 上游 override suspend fun countExcludedVoices(): Int */
  countExcludedVoices(): Promise<number>;

  /** 上游 override fun observeVoices(): Flow<List<ReadAloudVoice>> */
  observeVoices(): Promise<ReadAloudVoice[]>;

  /** 上游 override suspend fun getVoices(): List<ReadAloudVoice> */
  getVoices(): Promise<ReadAloudVoice[]>;

  /** 上游 override suspend fun getEnabledVoices(): List<ReadAloudVoice> */
  getEnabledVoices(): Promise<ReadAloudVoice[]>;

  /** 上游 override suspend fun getVoice(id): ReadAloudVoice? */
  getVoice(id: string): Promise<ReadAloudVoice | null>;

  /** 上游 override suspend fun upsertVoice(voice)：httpTTS 孤儿守卫 + 事务 */
  upsertVoice(voice: ReadAloudVoice): Promise<void>;

  /** 上游 override suspend fun deleteVoice(voice) */
  deleteVoice(voice: ReadAloudVoice): Promise<void>;

  /** 上游 override fun observeBindings(bookUrl): Flow<List<BookVoiceBinding>> */
  observeBindings(bookUrl: string): Promise<BookVoiceBinding[]>;

  /** 上游 override suspend fun getBindings(bookUrl): List<BookVoiceBinding> */
  getBindings(bookUrl: string): Promise<BookVoiceBinding[]>;

  /** 上游 override suspend fun getBinding(bookUrl, subjectType, subjectId) */
  getBinding(bookUrl: string, subjectType: string, subjectId: string): Promise<BookVoiceBinding | null>;

  /** 上游 override suspend fun upsertBinding(binding) */
  upsertBinding(binding: BookVoiceBinding): Promise<void>;

  /** 上游 override suspend fun deleteBinding(binding) */
  deleteBinding(binding: BookVoiceBinding): Promise<void>;
}
