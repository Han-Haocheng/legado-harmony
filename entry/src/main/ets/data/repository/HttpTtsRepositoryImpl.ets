import { HttpTTSDao } from '../dao/HttpTTSDao';
import { ReadAloudVoiceDao } from '../dao/ReadAloudVoiceDao';
import { HttpTTS } from '../entities/HttpTTS';
import { ReadAloudVoiceEntity } from '../entities/ReadAloudVoiceEntity';
import { AppDatabase } from '../AppDatabase';

import {
  HttpTtsBackupSnapshot,
  HttpTtsRepository,
  HttpTtsSourceCatalogEntry,
} from './HttpTtsRepository';
import { HttpTtsCatalogExporter } from '../../help/readaloud/speech/HttpTtsCatalogExporter';
import { ReadAloudVoiceRepositoryImpl } from './ReadAloudVoiceRepositoryImpl';
import { SyncHttpTtsCatalogUseCase } from '../../domain/usecase/SyncHttpTtsCatalogUseCase';
import { ReadAloudVoice } from '../../domain/model/readaloud/ReadAloudSpeechModels';


type SyncHttpTtsCatalogUseCaseRef = SyncHttpTtsCatalogUseCase;

/**
 * HttpTtsRepositoryImpl —— 上游 data/repository/HttpTtsRepository.kt（102 行）的产品落地。
 * 契约：HttpTtsRepository.ets；DAO 面：data/dao/HttpTTSDao.ets + data/dao/ReadAloudVoiceDao.ets；
 * 目录同步 domain/usecase/SyncHttpTtsCatalogUseCase.ets；导出 help/readaloud/speech/HttpTtsCatalogExporter.ets
 * （两个依赖随本波 1:1 补上，上游 :1-:9 import 面全部有真身）。
 *
 * 1:1 口径：13 个成员（12 方法 + 内嵌 BackupSnapshot）逐项对齐；写面全部包事务
 * （上游 database.withTransaction → AppDatabase.withTransaction，可嵌套）。
 *
 * 平台差异（issue #732）：本端 RdbStore.querySql 走 WAL 读连接池，beginTransaction 里未提交的
 * 写入对读连接不可见；importWithCatalogs / restore 因此拆为「源先提交 → 目录同步」两段，
 * 与上游单事务整体回滚有差别（详见两方法注释）。
 *
 * C 类偏差（getAllSync / getNameSync 的快照语义，必须登记可证/失效范围）：
 *  - 上游 dao 是 Room 同步查询，getAllSync/getNameSync 直接读库不挂协程；本端 DAO 全部异步，
 *    本类维护「最近一次快照」：每个写操作（insert、delete 系列、restore、importWithCatalogs）与 getAll
 *    结束时刷新快照，两个 Sync 方法读快照，不发起 IO。
 *  - 可证范围：紧跟任一写操作或 getAll 之后的读，与上游同值；启动后未做任何读写的首轮读，
 *    上游能看到库里已有的行，本端快照为空 —— 失效场景明确，调用方（导入/管理流程）总是先做写或
 *    getAll 再读 Sync 面，与上游消费顺序一致。
 */
export class HttpTtsRepositoryImpl implements HttpTtsRepository {
  private readonly dao: HttpTTSDao;
  private readonly voicesDao: ReadAloudVoiceDao;
  private readonly syncCatalog: SyncHttpTtsCatalogUseCaseRef;
  /** 上游同步读面的快照（见文件头 C 类偏差） */
  private snapshot: HttpTTS[] = [];

  constructor(dao: HttpTTSDao, voicesDao: ReadAloudVoiceDao, syncCatalog: SyncHttpTtsCatalogUseCaseRef) {
    this.dao = dao;
    this.voicesDao = voicesDao;
    this.syncCatalog = syncCatalog;
  }

  /** 上游 suspend fun findById(id: Long): HttpTTS? */
  async findById(id: number): Promise<HttpTTS | null> {
    const row: HttpTTS | null = await this.dao.get(id);
    await this.refreshSnapshot();
    return row;
  }

  /** 上游 suspend fun getAll(): List<HttpTTS>（dao.all） */
  async getAll(): Promise<HttpTTS[]> {
    const rows: HttpTTS[] = await this.dao.all();
    this.snapshot = rows;
    return rows;
  }

  /** 上游 fun getAllSync(): List<HttpTTS>（读快照，见文件头 C 类偏差） */
  getAllSync(): HttpTTS[] {
    return this.snapshot;
  }

  /** 上游 fun getNameSync(id: Long): String?（读快照） */
  getNameSync(id: number): string | null {
    for (const row of this.snapshot) {
      if (row.id === id) return row.name;
    }
    return null;
  }

  /** 上游 suspend fun getEmotionCatalog(engineId): String? */
  async getEmotionCatalog(engineId: string): Promise<string | null> {
    return this.voicesDao.getHttpEmotionCatalog(engineId);
  }

  /** 上游 suspend fun insert(vararg sources) */
  async insert(sources: HttpTTS[]): Promise<void> {
    await this.dao.insert(sources);
    await this.refreshSnapshot();
  }

  /** 上游 suspend fun deleteById(id)：事务内先删目录音色行再删源 */
  async deleteById(id: number): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      await this.voicesDao.deleteHttpVoices(id.toString());
      const row: HttpTTS | null = await this.dao.get(id);
      if (row !== null) await this.dao.delete([row]);
    });
    await this.refreshSnapshot();
  }

  /** 上游 suspend fun pruneOrphanedVoices() */
  async pruneOrphanedVoices(): Promise<void> {
    await this.voicesDao.deleteOrphanedHttpVoices();
  }

  /**
   * 上游 suspend fun importWithCatalogs(entries)：源与目录同一事务提交，取消或写入失败时整体回滚。
   *
   * 平台差异（issue #732）：本端 querySql 走 WAL 读连接池（readers_），事务内看不到写连接上未提交的
   * httpTTS 行；若与上游同事务，ReadAloudVoiceRepositoryImpl.upsertVoice 的孤儿守卫
   * （httpTtsDao.get(engineId)）会把刚写入的源读成 null，静默丢弃全部音色。故分两段：
   *   ① 全部源写入并提交（一个事务）；② 逐条 syncCatalog（SyncReadAloudVoicesUseCase 各自开事务写目录）。
   * 可证范围：两段都成功时落库结果与上游一致（源 N 行 + 目录音色按 draft 数）；失效范围：②失败时①已提交，
   * 不回滚（上游单事务会整体回滚）。
   * 调用前提：顶层调用（不在外层 withTransaction 内）——否则源仍在未提交事务里，②会复现同一守卫丢弃。
   */
  async importWithCatalogs(entries: HttpTtsSourceCatalogEntry[]): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (const entry of entries) {
        await this.dao.insert([entry.source]);
      }
    });
    for (const entry of entries) {
      await this.syncCatalog.invoke(entry.source.id.toString(), entry.draft, entry.source.lastUpdateTime);
    }
    await this.refreshSnapshot();
  }

  /** 上游 suspend fun exportJson(): String */
  async exportJson(): Promise<string> {
    return AppDatabase.withTransaction(async (): Promise<string> => {
      const sources: HttpTTS[] = await this.dao.all();
      const voiceRows: ReadAloudVoiceEntity[] = await this.voicesDao.getVoices();
      const voices: ReadAloudVoice[] = voiceRows.map((row: ReadAloudVoiceEntity) => ReadAloudVoiceRepositoryImpl.toDomain(row));
      return HttpTtsCatalogExporter.export(sources, voices);
    });
  }

  /** 上游 suspend fun backupSnapshot(): BackupSnapshot */
  async backupSnapshot(): Promise<HttpTtsBackupSnapshot> {
    return AppDatabase.withTransaction(async (): Promise<HttpTtsBackupSnapshot> => {
      const sources: HttpTTS[] = await this.dao.all();
      const rows: ReadAloudVoiceEntity[] = await this.voicesDao.getVoices();
      const voices: ReadAloudVoiceEntity[] = rows.filter((row: ReadAloudVoiceEntity) =>
        row.engineType === ReadAloudVoice.ENGINE_HTTP);
      return new HttpTtsBackupSnapshot(sources, voices);
    });
  }

  /**
   * 上游 suspend fun restore(entries, voices)
   *
   * 平台差异（同上，issue #732）：importWithCatalogs 的目录同步需要 httpTTS 行已提交，不能再把它套进
   * 外层事务；先完成源+目录写入，再用一个事务覆盖音色快照并清理孤儿。
   * 调用前提：顶层调用（不在外层 withTransaction 内）。
   */
  async restore(entries: HttpTtsSourceCatalogEntry[], voices: ReadAloudVoiceEntity[] | null): Promise<void> {
    await this.importWithCatalogs(entries);
    await AppDatabase.withTransaction(async (): Promise<void> => {
      const restoredIds: Set<string> = new Set<string>();
      for (const entry of entries) restoredIds.add(entry.source.id.toString());
      if (voices !== null) {
        for (const restoredId of restoredIds) {
          await this.voicesDao.deleteHttpVoices(restoredId);
        }
        const filtered: ReadAloudVoiceEntity[] = voices.filter((row: ReadAloudVoiceEntity) =>
          row.engineType === ReadAloudVoice.ENGINE_HTTP && restoredIds.has(row.engineId));
        await this.voicesDao.upsertVoices(filtered);
      }
      await this.voicesDao.deleteOrphanedHttpVoices();
    });
    await this.refreshSnapshot();
  }

  /** 上游 suspend fun delete(vararg sources)：事务内先删每个源的目录音色行，再整批删源 */
  async delete(sources: HttpTTS[]): Promise<void> {
    await AppDatabase.withTransaction(async (): Promise<void> => {
      for (const source of sources) {
        await this.voicesDao.deleteHttpVoices(source.id.toString());
      }
      await this.dao.delete(sources);
    });
    await this.refreshSnapshot();
  }

  private async refreshSnapshot(): Promise<void> {
    this.snapshot = await this.dao.all();
  }
}
