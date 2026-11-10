import { BookMarking } from '../entities/BookMarking';

/**
 * 划线笔记存储契约。实现见 data/BookMarkingRepositoryImpl.ets。
 *
 * 只按 bookUrl（本地书）查询：本端 MVP 只有本地书，上游「书名+作者」的跨源关联
 * 留到有网络书源时再补。
 */
export interface BookMarkingRepository {
  /** 某本书的全部划线，按章节升序 */
  queryByBook(bookUrl: string): Promise<BookMarking[]>;

  /** 某本书某章的全部划线，按章内偏移升序 */
  queryByChapter(bookUrl: string, chapterIndex: number): Promise<BookMarking[]>;

  insert(marking: BookMarking): Promise<void>;

  /** 按主键 time 覆盖可编辑字段（摘录 / 笔记 / 备注 / 章节与偏移） */
  update(marking: BookMarking): Promise<void>;

  delete(time: number): Promise<void>;
}
