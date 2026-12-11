import { BookGroup } from './entities/BookGroup';

/**
 * 书架分组仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/BookGroupRepository.kt（56 行）。
 * 唯一实现：data/repository/BookGroupRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 等价证据：case `cases/book-group-repository`（golden 10 场景 / 14 项，fidelity 100%）。
 * 形态差异（唯一允许）：Flow → Promise；同步属性 getMaxOrder → Promise；vararg → 数组。
 */
export interface BookGroupRepository {
  /** 上游 flowAll(): Flow<List<BookGroup>> */
  flowAll(): Promise<BookGroup[]>;

  /** 上游 flowSelect(): Flow<List<BookGroup>> */
  flowSelect(): Promise<BookGroup[]>;

  /** 上游 flowShow(): Flow<List<BookGroup>> */
  flowShow(): Promise<BookGroup[]>;

  /** 上游 update(vararg bookGroup) */
  update(bookGroups: BookGroup[]): Promise<void>;

  /** 上游 insert(vararg bookGroup) */
  insert(bookGroups: BookGroup[]): Promise<void>;

  /** 上游 delete(vararg bookGroup) */
  delete(bookGroups: BookGroup[]): Promise<void>;

  /** 上游 suspend fun getUnusedId(): Long（DAO 默认方法：idsSum 位算法） */
  getUnusedId(): Promise<number>;

  /** 上游 fun getMaxOrder(): Int（同步属性读 → Promise） */
  getMaxOrder(): Promise<number>;

  /** 上游 suspend fun getByID(id): BookGroup? */
  getByID(id: number): Promise<BookGroup | null>;

  /** 上游 suspend fun getIdsSum(): Long */
  getIdsSum(): Promise<number>;

  /** 上游 suspend fun getGroupNames(id): List<String> */
  getGroupNames(id: number): Promise<string[]>;

  /** 上游 suspend fun clearCover(groupId) */
  clearCover(groupId: number): Promise<void>;

  /** 上游 DAO 默认方法 isInRules（仓储层透出，供 M2 分组位运算判定） */
  isInRules(id: number): boolean;
}
