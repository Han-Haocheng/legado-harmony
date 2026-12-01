import { CacheDao } from '../dao/CacheDao';
import { RssArticleDao } from '../dao/RssArticleDao';
import { RssSourceDao } from '../dao/RssSourceDao';
import { RssStarDao } from '../dao/RssStarDao';
import { RssSource } from '../entities/RssSource';

/**
 * 上游 data/repository/RssSourceEditRepository.kt（34 行）—— RSS 源编辑（改源时连带迁移星标 / 文章 / 变量缓存）。
 *
 * 1:1：save(oldSource, source) 的判定与调用顺序与上游逐字一致：
 *   删旧源 → （源地址变了才）迁移星标 origin、迁移文章 origin、删旧源的变量缓存 → 插新源 → 返回「是否改过地址」。
 * withContext(Dispatchers.IO) → 直接 await。
 *
 * 已知差异（同为既有边界）：上游没有把这三步放进事务；本端逐个 await，顺序一致、失败可见。
 */
export class RssSourceEditRepository {
  private readonly sourceDao: RssSourceDao;
  private readonly starDao: RssStarDao;
  private readonly articleDao: RssArticleDao;
  private readonly cacheDao: CacheDao;

  constructor(sourceDao: RssSourceDao, starDao: RssStarDao, articleDao: RssArticleDao, cacheDao: CacheDao) {
    this.sourceDao = sourceDao;
    this.starDao = starDao;
    this.articleDao = articleDao;
    this.cacheDao = cacheDao;
  }

  /** 上游 suspend fun findByUrl(sourceUrl): RssSource? */
  async findByUrl(sourceUrl: string): Promise<RssSource | null> {
    return this.sourceDao.getByKey(sourceUrl);
  }

  /** 上游 suspend fun save(oldSource: RssSource?, source: RssSource): Boolean（返回 sourceUrl 是否变过） */
  async save(oldSource: RssSource | null, source: RssSource): Promise<boolean> {
    const originChanged: boolean = oldSource !== null && oldSource.sourceUrl !== source.sourceUrl;
    if (oldSource !== null) {
      await this.sourceDao.deleteByUrl(oldSource.sourceUrl);
    }
    if (originChanged && oldSource !== null) {
      await this.starDao.updateOrigin(source.sourceUrl, oldSource.sourceUrl);
      await this.articleDao.updateOrigin(source.sourceUrl, oldSource.sourceUrl);
      await this.cacheDao.deleteSourceVariables(oldSource.sourceUrl);
    }
    await this.sourceDao.insert(source);
    return originChanged;
  }
}
