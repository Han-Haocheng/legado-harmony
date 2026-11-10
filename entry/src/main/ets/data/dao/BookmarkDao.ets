import { Bookmark } from '../entities/Bookmark';

/**
 * 书签存储契约。实现见 data/BookmarkRepositoryImpl.ets。
 */
export interface BookmarkRepository {
  /** 全部书签（备份用） */
  queryAll(): Promise<Bookmark[]>;

  /** 清空（恢复备份用） */
  deleteAll(): Promise<void>;

  /** 某本书的全部书签，按章节升序 */
  queryByBook(bookUrl: string): Promise<Bookmark[]>;

  /** 是否已在同一章节的同一位置加过书签 */
  exists(bookUrl: string, chapterIndex: number, chapterPos: number): Promise<boolean>;

  insert(bookmark: Bookmark): Promise<void>;

  delete(time: number): Promise<void>;

  deleteByBook(bookUrl: string): Promise<void>;
}
