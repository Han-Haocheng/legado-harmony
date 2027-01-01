import { ReadAloudVoiceDao } from '../dao/ReadAloudVoiceDao';
import { HttpTTSDao } from '../dao/HttpTTSDao';
import { HttpTTS } from '../entities/HttpTTS';
import { ReadAloudVoiceEntity } from '../entities/ReadAloudVoiceEntity';
import { BookVoiceBindingEntity } from '../entities/BookVoiceBindingEntity';
import { AppDatabase } from '../AppDatabase';


import { ReadAloudVoiceRepository } from './ReadAloudVoiceRepository';
import { ReadAloudVoiceGateway } from '../../domain/gateway/ReadAloudVoiceGateway';
import {
  ReadAloudVoice,
  BookVoiceBinding
} from '../../domain/model/readaloud/ReadAloudSpeechModels';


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
export class ReadAloudVoiceRepositoryImpl implements ReadAloudVoiceRepository, ReadAloudVoiceGateway {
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
 * AppModule 装配适配类（round-3 从 RepositoryImpl 类体内移出为文件级类）：
 * canonical 网关 ReadAloudVoiceGateway 已按上游签名用 domain 模型作行类型，本类把全部 13 个成员
 * 委托给 repository（ReadAloudVoiceRepositoryImpl 同时实现 ReadAloudVoiceRepository 与 ReadAloudVoiceGateway）。
 * 构造签名 (dao, repository) 保持 AppModule 既有装配调用不变；上游没有这个适配类（Koin 直接把
 * ReadAloudVoiceRepository 实现挂到网关上），它只为兼容本端装配点而留。
 */
export class ReadAloudVoiceEntityGateway implements ReadAloudVoiceGateway {
  private readonly dao: ReadAloudVoiceDao;
  private readonly repository: ReadAloudVoiceRepository;

  constructor(dao: ReadAloudVoiceDao, repository: ReadAloudVoiceRepository) {
    this.dao = dao;
    this.repository = repository;
  }

  /** 上游 withTransaction：委托 repository（ReadAloudVoiceRepositoryImpl → AppDatabase.withTransaction，可嵌套） */
  async withTransaction<T>(action: () => Promise<T>): Promise<T> {
    return this.repository.withTransaction(action);
  }

  /** 上游 countExcludedVoices */
  async countExcludedVoices(): Promise<number> {
    return this.repository.countExcludedVoices();
  }

  /** 上游 observeVoices（Flow -> 一次性快照） */
  async observeVoices(): Promise<ReadAloudVoice[]> {
    return this.repository.observeVoices();
  }

  /** 上游 getVoices：直接经 dao 取行再映射 domain（与适配前同一取数路径） */
  async getVoices(): Promise<ReadAloudVoice[]> {
    const rows: ReadAloudVoiceEntity[] = await this.dao.getVoices();
    return rows.map((row: ReadAloudVoiceEntity) => ReadAloudVoiceRepositoryImpl.toDomain(row));
  }

  /** 上游 getEnabledVoices */
  async getEnabledVoices(): Promise<ReadAloudVoice[]> {
    return this.repository.getEnabledVoices();
  }

  /** 上游 getVoice(id) */
  async getVoice(id: string): Promise<ReadAloudVoice | null> {
    return this.repository.getVoice(id);
  }

  /** 上游 upsertVoice：经 repository 主面走孤儿守卫（与上游同一份守卫语义） */
  async upsertVoice(voice: ReadAloudVoice): Promise<void> {
    await this.repository.upsertVoice(voice);
  }

  /** 上游 deleteVoice */
  async deleteVoice(voice: ReadAloudVoice): Promise<void> {
    await this.repository.deleteVoice(voice);
  }

  /** 上游 observeBindings */
  async observeBindings(bookUrl: string): Promise<BookVoiceBinding[]> {
    return this.repository.observeBindings(bookUrl);
  }

  /** 上游 getBindings(bookUrl) */
  async getBindings(bookUrl: string): Promise<BookVoiceBinding[]> {
    return this.repository.getBindings(bookUrl);
  }

  /** 上游 getBinding(bookUrl, subjectType, subjectId) */
  async getBinding(bookUrl: string, subjectType: string, subjectId: string): Promise<BookVoiceBinding | null> {
    return this.repository.getBinding(bookUrl, subjectType, subjectId);
  }

  /** 上游 upsertBinding */
  async upsertBinding(binding: BookVoiceBinding): Promise<void> {
    await this.repository.upsertBinding(binding);
  }

  /** 上游 deleteBinding */
  async deleteBinding(binding: BookVoiceBinding): Promise<void> {
    await this.repository.deleteBinding(binding);
  }
}
