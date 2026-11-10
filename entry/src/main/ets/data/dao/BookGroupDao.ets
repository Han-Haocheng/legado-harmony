import { BookGroup } from '../entities/BookGroup';

/**
 * 分组存储契约。实现见 data/BookGroupRepositoryImpl.ets。
 */
export interface BookGroupRepository {
  /** 全部分组，按 order 升序 */
  queryAll(): Promise<BookGroup[]>;

  insert(group: BookGroup): Promise<number>;

  update(group: BookGroup): Promise<void>;

  delete(groupId: number): Promise<void>;

  /** 把某本书移到指定分组 */
  moveBook(bookUrl: string, groupId: number): Promise<void>;

  /** 各分组的书数（含「全部」），key 为 groupId */
  countByGroup(): Promise<Map<number, number>>;
}
