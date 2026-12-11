import { ReadAloudVoiceDao } from '../dao/ReadAloudVoiceDao';
import { HttpTTSDao } from '../dao/HttpTTSDao';
import { HttpTTS } from '../entities/HttpTTS';
import { ReadAloudVoiceEntity } from '../entities/ReadAloudVoiceEntity';
import { BookVoiceBindingEntity } from '../entities/BookVoiceBindingEntity';
import { AppDatabase } from '../AppDatabase';
import { ReadAloudVoice } from '../../model/audio/ReadAloudTypes';
import { BookVoiceBinding } from '../../domain/model/readaloud/BookVoiceBinding';
import { ReadAloudVoiceRepository } from './ReadAloudVoiceRepository';
import { ReadAloudVoiceGateway } from '../../domain/usecase/SyncReadAloudVoicesUseCase';

/**
 * ReadAloudVoiceRepositoryImpl —— 上游 data/repository/ReadAloudVoiceRepository.kt（138 行）的产品落地。
 * 契约：ReadAloudVoiceRepository.ets；DAO 面：data/dao/ReadAloudVoiceDao.ets + data/dao/HttpTTSDao.ets。
 *
 * 1:1 口径：13 个方法名/参数顺序与上游逐条对齐（方法签名用 domain 模型，与上游一致；
 * 实体 ↔ domain 映射对应上游同文件 :82 起的 internal 扩展函数 toDomain/toEntity）。
 *
 * upsertVoice 孤儿守卫照抄上游：voice.engineType == ENGINE_HTTP 且 engineId 解析不出 Long、
 * 或按该 Long 查 httpTTS 表无行时，直接跳过（目录可能在删除引擎之前已生成草稿，删除之后的
 * 迟到同步不能重建孤儿）。守卫 + 写库在同一事务里（上游 database.withTransaction）。
 *
 * 形态差异（唯一允许）：Flow → Promise；withContext(IO) → 直接 await。
 */
export class ReadAloudVoiceRepositoryImpl implements ReadAloudVoiceRepository {
  private readonly dao: ReadAloudVoiceDao;
  private readonly httpTtsDao: HttpTTSDao;

  constructor(dao: ReadAloudVoiceDao, httpTtsDao: HttpTTSDao) {
    this.dao = dao;
    this.httpTtsDao = httpTtsDao;
  }

  /** 上游 override suspend fun <T> withTransaction(block)（本端入口 AppDatabase.withTransaction，可嵌套） */
  async withTransaction<T>(action: () => Promise<T>): Promise<T> {
    return AppDatabase.withTransaction(action);
  }

  /** 上游 override suspend fun countExcludedVoices(): Int */
  async countExcludedVoices(): Promise<number> {
    return this.dao.countExcludedVoices();
  }

  /** 上游 override fun observeVoices(): Flow<List<ReadAloudVoice>>（map { it.toDomain() }） */
  async observeVoices(): Promise<ReadAloudVoice[]> {
    const rows: ReadAloudVoiceEntity[] = await this.dao.observeVoices();
    return rows.map((row: ReadAloudVoiceEntity) => ReadAloudVoiceRepositoryImpl.toDomain(row));
  }

  /** 上游 override suspend fun getVoices(): List<ReadAloudVoice> */
  async getVoices(): Promise<ReadAloudVoice[]> {
    const rows: ReadAloudVoiceEntity[] = await this.dao.getVoices();
    return rows.map((row: ReadAloudVoiceEntity) => ReadAloudVoiceRepositoryImpl.toDomain(row));
  }

  /** 上游 override suspend fun getEnabledVoices(): List<ReadAloudVoice> */
  async getEnabledVoices(): Promise<ReadAloudVoice[]> {
    const rows: ReadAloudVoiceEntity[] = await this.dao.getEnabledVoices();
    return rows.map((row: ReadAloudVoiceEntity) => ReadAloudVoiceRepositoryImpl.toDomain(row));
  }

  /** 上游 override suspend fun getVoice(id): ReadAloudVoice? */
  async getVoice(id: string): Promise<ReadAloudVoice | null> {
    const row: ReadAloudVoiceEntity | null = await this.dao.getVoice(id);
    return row === null ? null : ReadAloudVoiceRepositoryImpl.toDomain(row);
  }

  /** 上游 override suspend fun upsertVoice(voice)：孤儿守卫 + 同一事务写库（此前整方法留空，本次随事务入口收口） */
  async upsertVoice(voice: ReadAloudVoice): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      // 目录可能在删除引擎之前已生成草稿；删除之后的迟到同步不能重建孤儿。
      if (voice.engineType === ReadAloudVoice.ENGINE_HTTP) {
        const engineId: number = parseInt(voice.engineId, 10);
        if (Number.isNaN(engineId)) return;
        const engine: HttpTTS | null = await this.httpTtsDao.get(engineId);
        if (engine === null) return;
      }
      await this.dao.upsertVoice(ReadAloudVoiceRepositoryImpl.toEntity(voice));
    });
  }

  /** 上游 override suspend fun deleteVoice(voice) */
  async deleteVoice(voice: ReadAloudVoice): Promise<void> {
    await this.dao.deleteVoice(ReadAloudVoiceRepositoryImpl.toEntity(voice));
  }

  /** 上游 override fun observeBindings(bookUrl): Flow<List<BookVoiceBinding>>（map { it.toDomain() }） */
  async observeBindings(bookUrl: string): Promise<BookVoiceBinding[]> {
    const rows: BookVoiceBindingEntity[] = await this.dao.observeBindings(bookUrl);
    return rows.map((row: BookVoiceBindingEntity) => ReadAloudVoiceRepositoryImpl.bindingToDomain(row));
  }

  /** 上游 override suspend fun getBindings(bookUrl): List<BookVoiceBinding> */
  async getBindings(bookUrl: string): Promise<BookVoiceBinding[]> {
    const rows: BookVoiceBindingEntity[] = await this.dao.getBindings(bookUrl);
    return rows.map((row: BookVoiceBindingEntity) => ReadAloudVoiceRepositoryImpl.bindingToDomain(row));
  }

  /** 上游 override suspend fun getBinding(bookUrl, subjectType, subjectId): BookVoiceBinding? */
  async getBinding(bookUrl: string, subjectType: string, subjectId: string): Promise<BookVoiceBinding | null> {
    const row: BookVoiceBindingEntity | null = await this.dao.getBinding(bookUrl, subjectType, subjectId);
    return row === null ? null : ReadAloudVoiceRepositoryImpl.bindingToDomain(row);
  }

  /** 上游 override suspend fun upsertBinding(binding) */
  async upsertBinding(binding: BookVoiceBinding): Promise<void> {
    await this.dao.upsertBinding(ReadAloudVoiceRepositoryImpl.bindingToEntity(binding));
  }

  /** 上游 override suspend fun deleteBinding(binding) */
  async deleteBinding(binding: BookVoiceBinding): Promise<void> {
    await this.dao.deleteBinding(ReadAloudVoiceRepositoryImpl.bindingToEntity(binding));
  }

  // ---- 实体 ↔ 领域模型（上游同文件 :82 起的 internal 扩展函数） ----

  /** 上游 :82 internal fun ReadAloudVoiceEntity.toDomain()（internal → 本端 static，HttpTtsRepositoryImpl 导出/快照复用） */
  static toDomain(row: ReadAloudVoiceEntity): ReadAloudVoice {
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

  static bindingToDomain(row: BookVoiceBindingEntity): BookVoiceBinding {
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

/**
 * 实体面网关（显式适配类，round-3 从 RepositoryImpl 类体内移出为文件级类）：
 * domain/usecase/SyncReadAloudVoicesUseCase 的 ReadAloudVoiceGateway 以实体为行类型，
 * 而本文件主面按上游签名用 domain 模型——同名方法返回类型不同，不能由一类同时 implements，
 * 故按「参数组合确需适配层且接口已有声明」的例外立此显式类。4 个方法全部直通
 * （upsertVoice 经 repository 主面复用孤儿守卫，守卫语义仍在主面 19ae8ce 版内）。
 */
export class ReadAloudVoiceEntityGateway implements ReadAloudVoiceGateway {
  private readonly dao: ReadAloudVoiceDao;
  private readonly repository: ReadAloudVoiceRepositoryImpl;

  constructor(dao: ReadAloudVoiceDao, repository: ReadAloudVoiceRepositoryImpl) {
    this.dao = dao;
    this.repository = repository;
  }

  /** 上游 withTransaction：本端入口 AppDatabase.withTransaction（可嵌套） */
  async withTransaction<T>(action: () => Promise<T>): Promise<T> {
    return AppDatabase.withTransaction(action);
  }

  /** 实体面 getVoices（上游 gateway 的行类型在本端按实体承载） */
  async getVoices(): Promise<ReadAloudVoiceEntity[]> {
    return this.dao.getVoices();
  }

  /** 实体面 upsertVoice：经 repository 主面走孤儿守卫（与上游同一份守卫语义） */
  async upsertVoice(voice: ReadAloudVoiceEntity): Promise<void> {
    await this.repository.upsertVoice(ReadAloudVoiceRepositoryImpl.toDomain(voice));
  }

  /** 实体面 deleteVoice */
  async deleteVoice(voice: ReadAloudVoiceEntity): Promise<void> {
    await this.dao.deleteVoice(voice);
  }
}
