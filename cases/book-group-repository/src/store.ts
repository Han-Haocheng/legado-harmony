// BookGroupRepository 的 TS 转写主体（L2c 产物）：薄转发，DAO 由调用方注入。
//
// 语义边界：
//   - 上游 suspend 方法在 TS 侧是同步函数（协程调度在边界 stub 里直接执行块，见 manual-extractions.json）；
//   - kotlinx Flow<List<T>> 在 TS 侧是只带行数的替身类型（收集/变换语义不在本切片范围）；
//   - DAO 的 @Query SQL、Room 会话、数据库约束都在证据范围外（见 README 边界声明）。

export type BookGroup = {
  groupId: number;
  groupName: string;
  cover: string | null;
  order: number;
  enableRefresh: boolean;
  show: boolean;
  bookSort: number;
  isPrivate: boolean;
};

/** kotlinx Flow<List<BookGroup>> 的替身：只保留行数 */
export type BookGroupFlow = {
  size: number;
};

export type BookGroupDao = {
  getByID(id: number): BookGroup | null;
  getByName(groupName: string): BookGroup | null;
  flowAll(): BookGroupFlow;
  flowShow(): BookGroupFlow;
  flowSelect(): BookGroupFlow;
  idsSum: number;
  maxOrder: number;
  all: BookGroup[];
  canAddGroup: boolean;
  enableGroup(groupId: number): void;
  getGroupNames(id: number): string[];
  insert(bookGroups: BookGroup[]): void;
  deleteAll(): void;
  update(bookGroups: BookGroup[]): void;
  delete(bookGroups: BookGroup[]): void;
  clearCover(groupId: number): void;
  /** 上游是 DAO 接口里的默认方法（用 idsSum 找最小未占用位） */
  getUnusedId(): number;
};

export class BookGroupRepository {
  private readonly dao: BookGroupDao;

  constructor(dao: BookGroupDao) {
    this.dao = dao;
  }

  flowAll(): BookGroupFlow {
    return this.dao.flowAll();
  }

  flowSelect(): BookGroupFlow {
    return this.dao.flowSelect();
  }

  flowShow(): BookGroupFlow {
    return this.dao.flowShow();
  }

  update(bookGroups: BookGroup[]): void {
    this.dao.update(bookGroups);
  }

  insert(bookGroups: BookGroup[]): void {
    this.dao.insert(bookGroups);
  }

  delete(bookGroups: BookGroup[]): void {
    this.dao.delete(bookGroups);
  }

  getUnusedId(): number {
    return this.dao.getUnusedId();
  }

  getMaxOrder(): number {
    return this.dao.maxOrder;
  }

  getByID(id: number): BookGroup | null {
    return this.dao.getByID(id);
  }

  getIdsSum(): number {
    return this.dao.idsSum;
  }

  getGroupNames(id: number): string[] {
    return this.dao.getGroupNames(id);
  }

  clearCover(groupId: number): void {
    this.dao.clearCover(groupId);
  }
}
