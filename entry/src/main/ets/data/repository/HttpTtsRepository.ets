import { HttpTTS } from '../entities/HttpTTS';

import { ReadAloudVoiceEntity } from '../entities/ReadAloudVoiceEntity';
import { HttpTtsCatalogDraft } from '../../domain/model/readaloud/HttpTtsCatalogDraft';


/**
 * HTTP 朗读引擎（TTS 源）仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/HttpTtsRepository.kt（102 行）。
 * 唯一实现：HttpTtsRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 形态差异：withContext(IO) → async；vararg → 数组；BackupSnapshot 内嵌类型提升为本文件导出类（与上游同名成员）。
 */
export interface HttpTtsRepository {
  /** 上游 suspend fun findById(id: Long): HttpTTS? */
  findById(id: number): Promise<HttpTTS | null>;

  /** 上游 suspend fun getAll(): List<HttpTTS> */
  getAll(): Promise<HttpTTS[]>;

  /** 上游 fun getAllSync(): List<HttpTTS>（同步面：实现按「最近一次快照」语义承载，见 Impl 文件头 C 类登记） */
  getAllSync(): HttpTTS[];

  /** 上游 fun getNameSync(id: Long): String?（同 getAllSync 口径） */
  getNameSync(id: number): string | null;

  /** 上游 suspend fun getEmotionCatalog(engineId): String? */
  getEmotionCatalog(engineId: string): Promise<string | null>;

  /** 上游 suspend fun insert(vararg sources) */
  insert(sources: HttpTTS[]): Promise<void>;

  /** 上游 suspend fun deleteById(id)：事务内先删目录音色行再删源 */
  deleteById(id: number): Promise<void>;

  /** 上游 suspend fun pruneOrphanedVoices() */
  pruneOrphanedVoices(): Promise<void>;

  /** 上游 suspend fun importWithCatalogs(entries)：源与目录同一事务提交 */
  importWithCatalogs(entries: HttpTtsSourceCatalogEntry[]): Promise<void>;

  /** 上游 suspend fun exportJson(): String */
  exportJson(): Promise<string>;

  /** 上游 suspend fun backupSnapshot(): BackupSnapshot */
  backupSnapshot(): Promise<HttpTtsBackupSnapshot>;

  /** 上游 suspend fun restore(entries, voices) */
  restore(entries: HttpTtsSourceCatalogEntry[], voices: ReadAloudVoiceEntity[] | null): Promise<void>;

  /** 上游 suspend fun delete(vararg sources) */
  delete(sources: HttpTTS[]): Promise<void>;
}

/** 上游 importWithCatalogs 的 List<Pair<HttpTTS, HttpTtsCatalogDraft>> → 本端配对类型（ArkTS 无 Pair） */
export class HttpTtsSourceCatalogEntry {
  source: HttpTTS;
  draft: HttpTtsCatalogDraft;

  constructor(source: HttpTTS, draft: HttpTtsCatalogDraft) {
    this.source = source;
    this.draft = draft;
  }
}

/** 上游 data class BackupSnapshot(val sources: List<HttpTTS>, val voices: List<ReadAloudVoiceEntity>) 的本端对应 */
export class HttpTtsBackupSnapshot {
  sources: HttpTTS[];
  voices: ReadAloudVoiceEntity[];

  constructor(sources: HttpTTS[], voices: ReadAloudVoiceEntity[]) {
    this.sources = sources;
    this.voices = voices;
  }
}
