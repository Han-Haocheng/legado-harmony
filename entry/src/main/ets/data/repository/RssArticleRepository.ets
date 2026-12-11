import { RssArticle } from '../entities/RssArticle';

/**
 * RSS 文章仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/RssArticleRepository.kt（33 行）。
 * 唯一实现：RssArticleRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 形态差异（唯一允许）：withContext(IO) → async；vararg → 数组逐条。
 */
export interface RssArticleRepository {
  /** 上游 suspend fun findByLink(origin, link): RssArticle? */
  findByLink(origin: string, link: string): Promise<RssArticle | null>;

  /** 上游 suspend fun insert(vararg articles)（Room @Insert REPLACE） */
  insert(articles: RssArticle[]): Promise<void>;

  /** 上游 suspend fun append(vararg articles)（Room @Insert IGNORE） */
  append(articles: RssArticle[]): Promise<void>;

  /** 上游 suspend fun clearOld(origin, sort, order: Long) */
  clearOld(origin: string, sort: string, order: number): Promise<void>;

  /** 上游 suspend fun deleteByOrigin(origin)（dao.delete(origin)） */
  deleteByOrigin(origin: string): Promise<void>;
}
