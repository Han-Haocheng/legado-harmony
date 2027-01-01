import { BookVoiceBinding, ReadAloudVoice } from '../model/readaloud/ReadAloudSpeechModels';

/**
 * ReadAloudVoiceGateway —— 上游 domain/gateway/ReadAloudVoiceGateway.kt（28 行，13 个成员）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）；Flow<List<T>> -> Promise<T[]> 一次性快照
 * （与 ReadAloudVoiceRepository.ets 同一口径）。行类型用 domain 模型 ReadAloudVoice / BookVoiceBinding
 * （上游签名即 domain 模型；实体↔模型的映射在 data/repository/ReadAloudVoiceRepositoryImpl.ets）。
 */
export interface ReadAloudVoiceGateway {
  /** 上游 suspend fun <T> withTransaction(block: suspend () -> T): T；在一致的存储事务中同步目录，与引擎的导入/删除共用事务边界。 */
  withTransaction<T>(action: () => Promise<T>): Promise<T>;

  /** 上游 suspend fun countExcludedVoices(): Int */
  countExcludedVoices(): Promise<number>;

  /** 上游 fun observeVoices(): Flow<List<ReadAloudVoice>> */
  observeVoices(): Promise<ReadAloudVoice[]>;

  /** 上游 suspend fun getVoices(): List<ReadAloudVoice> */
  getVoices(): Promise<ReadAloudVoice[]>;

  /** 上游 suspend fun getEnabledVoices(): List<ReadAloudVoice> */
  getEnabledVoices(): Promise<ReadAloudVoice[]>;

  /** 上游 suspend fun getVoice(id: String): ReadAloudVoice? */
  getVoice(id: string): Promise<ReadAloudVoice | null>;

  /** 上游 suspend fun upsertVoice(voice: ReadAloudVoice) */
  upsertVoice(voice: ReadAloudVoice): Promise<void>;

  /** 上游 suspend fun deleteVoice(voice: ReadAloudVoice) */
  deleteVoice(voice: ReadAloudVoice): Promise<void>;

  /** 上游 fun observeBindings(bookUrl: String): Flow<List<BookVoiceBinding>> */
  observeBindings(bookUrl: string): Promise<BookVoiceBinding[]>;

  /** 上游 suspend fun getBindings(bookUrl: String): List<BookVoiceBinding> */
  getBindings(bookUrl: string): Promise<BookVoiceBinding[]>;

  /** 上游 suspend fun getBinding(bookUrl: String, subjectType: String, subjectId: String): BookVoiceBinding? */
  getBinding(bookUrl: string, subjectType: string, subjectId: string): Promise<BookVoiceBinding | null>;

  /** 上游 suspend fun upsertBinding(binding: BookVoiceBinding) */
  upsertBinding(binding: BookVoiceBinding): Promise<void>;

  /** 上游 suspend fun deleteBinding(binding: BookVoiceBinding) */
  deleteBinding(binding: BookVoiceBinding): Promise<void>;
}
