import { RssStarDao } from '../dao/RssStarDao';
import { RssStar } from '../entities/RssStar';
import { RssFavoriteRepository } from './RssFavoriteRepository';

/**
 * RssFavoriteRepositoryImpl —— 上游 data/repository/RssFavoriteRepository.kt（21 行）的产品落地。
 * 契约：RssFavoriteRepository.ets；DAO 面：data/dao/RssStarDao.ets。
 * 1:1：9 个方法逐条对齐。形态差异（唯一允许）：Flow → Promise 一次性快照。
 */
export class RssFavoriteRepositoryImpl implements RssFavoriteRepository {
  private readonly dao: RssStarDao;

  constructor(dao: RssStarDao) {
    this.dao = dao;
  }

  /** 上游 fun observeGroups(): Flow<List<String>> */
  async observeGroups(): Promise<string[]> {
    return this.dao.flowGroups();
  }

  /** 上游 fun observeAll(): Flow<List<RssStar>>（dao.liveAll()） */
  async observeAll(): Promise<RssStar[]> {
    return this.dao.liveAll();
  }

  /** 上游 fun observeGroup(group): Flow<List<RssStar>>（dao.flowByGroup） */
  async observeGroup(group: string): Promise<RssStar[]> {
    return this.dao.flowByGroup(group);
  }

  /** 上游 suspend fun find(origin, link): RssStar? */
  async find(origin: string, link: string): Promise<RssStar | null> {
    return this.dao.get(origin, link);
  }

  /** 上游 suspend fun insert(star) */
  async insert(star: RssStar): Promise<void> {
    await this.dao.insert(star);
  }

  /** 上游 suspend fun update(star) */
  async update(star: RssStar): Promise<void> {
    await this.dao.update(star);
  }

  /** 上游 suspend fun delete(star)：按 (origin, link) 主键删 */
  async delete(star: RssStar): Promise<void> {
    await this.dao.delete(star.origin, star.link);
  }

  /** 上游 suspend fun deleteGroup(group) */
  async deleteGroup(group: string): Promise<void> {
    await this.dao.deleteByGroup(group);
  }

  /** 上游 suspend fun deleteAll() */
  async deleteAll(): Promise<void> {
    await this.dao.deleteAll();
  }
}
