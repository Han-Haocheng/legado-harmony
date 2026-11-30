import { ReadAloudVoiceDao } from '../dao/ReadAloudVoiceDao';
import { ReadAloudVoiceEntity } from '../entities/ReadAloudVoiceEntity';
import { BookVoiceBindingEntity } from '../entities/BookVoiceBindingEntity';
import { ReadAloudVoice } from '../../model/audio/ReadAloudTypes';
import { BookVoiceBinding } from '../../domain/model/readaloud/BookVoiceBinding';

/**
 * 上游 data/repository/ReadAloudVoiceRepository.kt（138 行）—— 音色 / 书籍-音色绑定的仓储。
 * 方法名、参数、顺序与上游一致；withContext(Dispatchers.IO) → 直接 await；Flow → Promise（本端无 Flow）。
 *
 * TODO(缺 domain/gateway/ReadAloudVoiceGateway)：本端 gateway 层只有 BookKnowledgeGateway.ets，故不写 implements。
 *
 * TODO(缺数据库事务入口)：上游 withTransaction 用 database.withTransaction(block) 把
 *   「httpTTSDao 孤儿守卫 + upsertVoice」放进同一事务；本端 AppDatabase 没有跨 DAO 事务 API，
 *   所以 withTransaction 与依赖它的 upsertVoice 暂不落地（后者见下）。
 *
 * TODO(upsertVoice 的孤儿守卫)：上游在写库前先按 engineId 查 httpTTSDao.get(id)，
 *   查不到就直接跳过（目录可能在删除引擎之前已生成草稿，删除之后的迟到同步不能重建孤儿）。
 *   本端需要有对应的 httpTTS dao 方法与事务才能保持同一语义，缺一不可。
 */
export class ReadAloudVoiceRepository {
  private readonly dao: ReadAloudVoiceDao;

  constructor(dao: ReadAloudVoiceDao) {
    this.dao = dao;
  }

  /** 上游 override suspend fun countExcludedVoices(): Int */
  async countExcludedVoices(): Promise<number> {
    return this.dao.countExcludedVoices();
  }

  /** 上游 override fun observeVoices(): Flow<List<ReadAloudVoice>>（map { it.toDomain() }） */
  async observeVoices(): Promise<ReadAloudVoice[]> {
    const rows: ReadAloudVoiceEntity[] = await this.dao.observeVoices();
    return rows.map((row: ReadAloudVoiceEntity) => ReadAloudVoiceRepository.toDomain(row));
  }

  /** 上游 override suspend fun getVoices(): List<ReadAloudVoice> */
  async getVoices(): Promise<ReadAloudVoice[]> {
    const rows: ReadAloudVoiceEntity[] = await this.dao.getVoices();
    return rows.map((row: ReadAloudVoiceEntity) => ReadAloudVoiceRepository.toDomain(row));
  }

  /** 上游 override suspend fun getEnabledVoices(): List<ReadAloudVoice> */
  async getEnabledVoices(): Promise<ReadAloudVoice[]> {
    const rows: ReadAloudVoiceEntity[] = await this.dao.getEnabledVoices();
    return rows.map((row: ReadAloudVoiceEntity) => ReadAloudVoiceRepository.toDomain(row));
  }

  /** 上游 override suspend fun getVoice(id): ReadAloudVoice? */
  async getVoice(id: string): Promise<ReadAloudVoice | null> {
    const row: ReadAloudVoiceEntity | null = await this.dao.getVoice(id);
    return row === null ? null : ReadAloudVoiceRepository.toDomain(row);
  }

  /** 上游 override suspend fun deleteVoice(voice: ReadAloudVoice) */
  async deleteVoice(voice: ReadAloudVoice): Promise<void> {
    await this.dao.deleteVoice(ReadAloudVoiceRepository.toEntity(voice));
  }

  /** 上游 override fun observeBindings(bookUrl): Flow<List<BookVoiceBinding>>（map { it.toDomain() }） */
  async observeBindings(bookUrl: string): Promise<BookVoiceBinding[]> {
    const rows: BookVoiceBindingEntity[] = await this.dao.observeBindings(bookUrl);
    return rows.map((row: BookVoiceBindingEntity) => ReadAloudVoiceRepository.bindingToDomain(row));
  }

  /** 上游 override suspend fun getBindings(bookUrl): List<BookVoiceBinding> */
  async getBindings(bookUrl: string): Promise<BookVoiceBinding[]> {
    const rows: BookVoiceBindingEntity[] = await this.dao.getBindings(bookUrl);
    return rows.map((row: BookVoiceBindingEntity) => ReadAloudVoiceRepository.bindingToDomain(row));
  }

  /** 上游 override suspend fun getBinding(bookUrl, subjectType, subjectId): BookVoiceBinding? */
  async getBinding(bookUrl: string, subjectType: string, subjectId: string): Promise<BookVoiceBinding | null> {
    const row: BookVoiceBindingEntity | null = await this.dao.getBinding(bookUrl, subjectType, subjectId);
    return row === null ? null : ReadAloudVoiceRepository.bindingToDomain(row);
  }

  /** 上游 override suspend fun upsertBinding(binding: BookVoiceBinding) */
  async upsertBinding(binding: BookVoiceBinding): Promise<void> {
    await this.dao.upsertBinding(ReadAloudVoiceRepository.bindingToEntity(binding));
  }

  /** 上游 override suspend fun deleteBinding(binding: BookVoiceBinding) */
  async deleteBinding(binding: BookVoiceBinding): Promise<void> {
    await this.dao.deleteBinding(ReadAloudVoiceRepository.bindingToEntity(binding));
  }

  /**
   * TODO(缺数据库事务 + httpTTS 孤儿守卫)：上游
   *   upsertVoice(voice) = withTransaction {
   *     if (voice.engineType == ENGINE_HTTP && engineId.toLongOrNull()?.let(database.httpTTSDao::get) == null) return@withTransaction
   *     dao.upsertVoice(voice.toEntity())
   *   }
   * 两处缺口都在本端不存在（AppDatabase 无 withTransaction；httpTTS 引擎 dao 的按 id 取方法未确认），
   * 落地会丢掉「迟到同步不重建孤儿」这条语义，故整方法留空。
   */

  // ---- 实体 ↔ 领域模型（上游同文件内的 internal/private 扩展函数） ----

  private static toDomain(row: ReadAloudVoiceEntity): ReadAloudVoice {
    const voice: ReadAloudVoice = new ReadAloudVoice();
    voice.id = row.id;
    voice.engineType = row.engineType;
    voice.engineId = row.engineId;
    voice.speakerId = row.speakerId;
    voice.displayName = row.displayName;
    voice.traitsJson = row.traitsJson;
    voice.emotionCatalogJson = row.emotionCatalogJson;
    voice.managedBy = row.managedBy;
    voice.enabled = row.enabled;
    voice.available = row.available;
    voice.excluded = row.excluded;
    voice.revision = row.revision;
    voice.createdAt = row.createdAt;
    voice.updatedAt = row.updatedAt;
    return voice;
  }

  private static toEntity(voice: ReadAloudVoice): ReadAloudVoiceEntity {
    const row: ReadAloudVoiceEntity = new ReadAloudVoiceEntity();
    row.id = voice.id;
    row.engineType = voice.engineType;
    row.engineId = voice.engineId;
    row.speakerId = voice.speakerId;
    row.displayName = voice.displayName;
    row.traitsJson = voice.traitsJson;
    row.emotionCatalogJson = voice.emotionCatalogJson;
    row.managedBy = voice.managedBy;
    row.enabled = voice.enabled;
    row.available = voice.available;
    row.excluded = voice.excluded;
    row.revision = voice.revision;
    row.createdAt = voice.createdAt;
    row.updatedAt = voice.updatedAt;
    return row;
  }

  private static bindingToDomain(row: BookVoiceBindingEntity): BookVoiceBinding {
    const binding: BookVoiceBinding = new BookVoiceBinding();
    binding.bookUrl = row.bookUrl;
    binding.subjectType = row.subjectType;
    binding.subjectId = row.subjectId;
    binding.voiceId = row.voiceId;
    binding.locked = row.locked;
    binding.source = row.source;
    binding.confidence = row.confidence;
    binding.createdAt = row.createdAt;
    binding.updatedAt = row.updatedAt;
    return binding;
  }

  private static bindingToEntity(binding: BookVoiceBinding): BookVoiceBindingEntity {
    const row: BookVoiceBindingEntity = new BookVoiceBindingEntity();
    row.bookUrl = binding.bookUrl;
    row.subjectType = binding.subjectType;
    row.subjectId = binding.subjectId;
    row.voiceId = binding.voiceId;
    row.locked = binding.locked;
    row.source = binding.source;
    row.confidence = binding.confidence;
    row.createdAt = binding.createdAt;
    row.updatedAt = binding.updatedAt;
    return row;
  }
}
