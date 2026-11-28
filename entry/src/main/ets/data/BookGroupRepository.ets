import { BookGroup } from './entities/BookGroup';
import { BookGroupDao } from './dao/BookGroupDao';

/**
 * 书架分组仓储。上游：app/src/main/java/io/legado/app/data/repository/BookGroupRepository.kt（56 行）。
 *
 * 1:1 口径：类名与方法名逐条对齐（flowAll / flowSelect / flowShow / update / insert / delete /
 * getUnusedId / getMaxOrder / getByID / getIdsSum / getGroupNames / clearCover）。
 * 允许不同的只有实现形态：
 *   - Flow<List<BookGroup>> → Promise<BookGroup[]>（本端没有 Flow 通道，RDB 读异步）；
 *   - 上游同步属性 getMaxOrder(): Int → Promise<number>（同上）；
 *   - vararg 参数 → 数组参数。
 * 语义边界：SQL 与事务语义在 BookGroupDaoImpl；本类只做转发，不夹带业务规则。
 *
 * 等价证据：case `harmony/cases/book-group-repository`（golden 10 场景 / 14 项，fidelity 100%）。
 */
export class BookGroupRepository {
  private readonly dao: BookGroupDao;

  constructor(dao: BookGroupDao) {
    this.dao = dao;
  }

  /** 上游 flowAll() */
  async flowAll(): Promise<BookGroup[]> {
    return await this.dao.queryAll();
  }

  /** 上游 flowSelect() */
  async flowSelect(): Promise<BookGroup[]> {
    return await this.dao.querySelect();
  }

  /** 上游 flowShow() */
  async flowShow(): Promise<BookGroup[]> {
    return await this.dao.queryShow();
  }

  /** 上游 update(vararg) */
  async update(bookGroups: BookGroup[]): Promise<void> {
    await this.dao.updateAll(bookGroups);
  }

  /** 上游 insert(vararg) */
  async insert(bookGroups: BookGroup[]): Promise<void> {
    await this.dao.insertAll(bookGroups);
  }

  /** 上游 delete(vararg) */
  async delete(bookGroups: BookGroup[]): Promise<void> {
    await this.dao.deleteRange(bookGroups);
  }

  /** 上游 getUnusedId() */
  async getUnusedId(): Promise<number> {
    return await this.dao.getUnusedId();
  }

  /** 上游 getMaxOrder(): Int（同步属性读） */
  async getMaxOrder(): Promise<number> {
    return await this.dao.maxOrder();
  }

  /** 上游 getByID(id) */
  async getByID(id: number): Promise<BookGroup | null> {
    return await this.dao.getByID(id);
  }

  /** 上游 getIdsSum() */
  async getIdsSum(): Promise<number> {
    return await this.dao.idsSum();
  }

  /** 上游 getGroupNames(id) */
  async getGroupNames(id: number): Promise<string[]> {
    return await this.dao.getGroupNames(id);
  }

  /** 上游 clearCover(groupId) */
  async clearCover(groupId: number): Promise<void> {
    await this.dao.clearCover(groupId);
  }

  /** 上游 DAO 默认方法 isInRules（仓储层透出，供 M2 分组位运算判定） */
  isInRules(id: number): boolean {
    return this.dao.isInRules(id);
  }
}
