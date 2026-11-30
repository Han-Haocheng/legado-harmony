import { RssArticleDao } from '../dao/RssArticleDao';
import { RssArticle } from '../entities/RssArticle';

/**
 * 上游 data/repository/RssArticleRepository.kt（33 行）—— RSS 文章仓储，逐方法对应。
 * withContext(Dispatchers.IO) → 直接 await；vararg → 数组。
 */
export class RssArticleRepository {
  private readonly dao: RssArticleDao;

  constructor(dao: RssArticleDao) {
    this.dao = dao;
  }

  /** 上游 suspend fun findByLink(origin, link): RssArticle? */
  async findByLink(origin: string, link: string): Promise<RssArticle | null> {
    return this.dao.getByLink(origin, link);
  }

  /** 上游 suspend fun insert(vararg articles)（Room @Insert REPLACE） */
  async insert(articles: RssArticle[]): Promise<void> {
    for (let i: number = 0; i < articles.length; i++) {
      await this.dao.insert(articles[i]);
    }
  }

  /** 上游 suspend fun append(vararg articles)（Room @Insert IGNORE） */
  async append(articles: RssArticle[]): Promise<void> {
    for (let i: number = 0; i < articles.length; i++) {
      await this.dao.append(articles[i]);
    }
  }

  /** 上游 suspend fun clearOld(origin, sort, order: Long) */
  async clearOld(origin: string, sort: string, order: number): Promise<void> {
    await this.dao.clearOld(origin, sort, order);
  }

  /** 上游 suspend fun deleteByOrigin(origin)（dao.delete(origin)） */
  async deleteByOrigin(origin: string): Promise<void> {
    await this.dao.delete(origin);
  }
}
