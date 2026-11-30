import { BookGroupDao } from '../dao/BookGroupDao';
import { BookGroup } from '../entities/BookGroup';

/**
 * 分组仓储（DAO 透传）。上游：`app/src/main/java/io/legado/app/data/repository/BookGroupRepository.kt`（56 行）。
 *
 * 1:1 口径：12 个方法名与参数一致；差异仅两处形态：
 *   1. 上游 `flowAll/flowSelect/flowShow` 返回 Flow → 本端一次性快照（产品 DAO 的 queryAll/querySelect/queryShow）；
 *   2. 上游 vararg update/insert/delete → 本端数组参数（产品 DAO 的 updateAll/insertAll/deleteRange）。
 * 同步属性 `maxOrder`/`idsSum` 上游是 val → 本端 Promise。
 */
export class BookGroupRepository {
  private readonly bookGroupDao: BookGroupDao;

  constructor(bookGroupDao: BookGroupDao) {
    this.bookGroupDao = bookGroupDao;
  }

  /** 上游 fun flowAll(): Flow<List<BookGroup>> */
  async flowAll(): Promise<BookGroup[]> {
    return await this.bookGroupDao.queryAll();
  }

  /** 上游 fun flowSelect(): Flow<List<BookGroup>> */
  async flowSelect(): Promise<BookGroup[]> {
    return await this.bookGroupDao.querySelect();
  }

  /** 上游 fun flowShow(): Flow<List<BookGroup>> */
  async flowShow(): Promise<BookGroup[]> {
    return await this.bookGroupDao.queryShow();
  }

  /** 上游 suspend fun update(vararg bookGroup) */
  async update(bookGroup: BookGroup[]): Promise<void> {
    await this.bookGroupDao.updateAll(bookGroup);
  }

  /** 上游 suspend fun insert(vararg bookGroup) */
  async insert(bookGroup: BookGroup[]): Promise<void> {
    await this.bookGroupDao.insertAll(bookGroup);
  }

  /** 上游 suspend fun delete(vararg bookGroup) */
  async delete(bookGroup: BookGroup[]): Promise<void> {
    await this.bookGroupDao.deleteRange(bookGroup);
  }

  /** 上游 suspend fun getUnusedId(): Long */
  async getUnusedId(): Promise<number> {
    return await this.bookGroupDao.getUnusedId();
  }

  /** 上游 fun getMaxOrder(): Int（上游是同步 val maxOrder） */
  async getMaxOrder(): Promise<number> {
    return await this.bookGroupDao.maxOrder();
  }

  /** 上游 suspend fun getByID(id): BookGroup? */
  async getByID(id: number): Promise<BookGroup | null> {
    return await this.bookGroupDao.getByID(id);
  }

  /** 上游 suspend fun getIdsSum(): Long */
  async getIdsSum(): Promise<number> {
    return await this.bookGroupDao.idsSum();
  }

  /** 上游 suspend fun getGroupNames(id): List<String> */
  async getGroupNames(id: number): Promise<string[]> {
    return await this.bookGroupDao.getGroupNames(id);
  }

  /** 上游 suspend fun clearCover(groupId) */
  async clearCover(groupId: number): Promise<void> {
    await this.bookGroupDao.clearCover(groupId);
  }
}
