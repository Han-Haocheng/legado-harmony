import { RssStar } from '../entities/RssStar';

/**
 * RSS 收藏（星标）仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/RssFavoriteRepository.kt（21 行）。
 * 唯一实现：RssFavoriteRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 形态差异（唯一允许）：Flow → Promise 一次性快照；withContext(IO) → async。
 */
export interface RssFavoriteRepository {
  /** 上游 fun observeGroups(): Flow<List<String>> */
  observeGroups(): Promise<string[]>;

  /** 上游 fun observeAll(): Flow<List<RssStar>>（dao.liveAll()） */
  observeAll(): Promise<RssStar[]>;

  /** 上游 fun observeGroup(group): Flow<List<RssStar>>（dao.flowByGroup） */
  observeGroup(group: string): Promise<RssStar[]>;

  /** 上游 suspend fun find(origin, link): RssStar? */
  find(origin: string, link: string): Promise<RssStar | null>;

  /** 上游 suspend fun insert(star) */
  insert(star: RssStar): Promise<void>;

  /** 上游 suspend fun update(star) */
  update(star: RssStar): Promise<void>;

  /** 上游 suspend fun delete(star)：按 (origin, link) 主键删 */
  delete(star: RssStar): Promise<void>;

  /** 上游 suspend fun deleteGroup(group) */
  deleteGroup(group: string): Promise<void>;

  /** 上游 suspend fun deleteAll() */
  deleteAll(): Promise<void>;
}
