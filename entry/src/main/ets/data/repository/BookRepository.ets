import { Book } from '../entities/Book';
import { BookChapter } from '../entities/BookChapter';

/**
 * 书籍存储契约（上游 data/repository/BookRepository.kt）。实现见 data/BookRepositoryImpl.ets。
 *
 * 方法名对齐上游：getAll / getBook / insert / update / delete / upReadProgress /
 * updateAll（上游 update(vararg)）/ getChapterCount / getVolumeCount / getMinOrder /
 * insertChapters（上游 insertChapters(vararg)）。波 2（issue #140）补齐书架管理需要的方法。
 */
export interface BookRepository {
  insert(book: Book): Promise<number>;

  update(book: Book): Promise<void>;

  /** 上游 update(vararg book: Book)（BookRepository.kt:173）：逐行 UPDATE，语义与单本一致 */
  updateAll(books: Book[]): Promise<void>;

  delete(bookUrl: string): Promise<void>;

  getAll(): Promise<Book[]>;

  getBook(bookUrl: string): Promise<Book | null>;

  /** 累加阅读时长（毫秒） */
  addReadTime(bookUrl: string, millis: number): Promise<void>;

  /**
   * 本端包装方法（上游 BookRepository.kt 无对应物）：SQL 沿用 BookDao.upReadProgress 只写
   * index/pos/time；title 非空时追加 dur_chapter_title（#253 目录点章入口需要同步章名）。
   */
  upReadProgress(bookUrl: string, chapterIndex: number, chapterPos: number, chapterTitle?: string): Promise<void>;

  /** 上游 getChapterCount(bookUrl)（BookRepository.kt:149 → BookChapterDao.getChapterCount） */
  getChapterCount(bookUrl: string): Promise<number>;

  /** 上游 getVolumeCount(bookUrl)（BookRepository.kt:155 → BookChapterDao.getVolumeCount） */
  getVolumeCount(bookUrl: string): Promise<number>;

  /** 上游 getMinOrder()（BookRepository.kt:200 → BookDao.minOrder，`select min(order)`，空表 0） */
  getMinOrder(): Promise<number>;

  /** 上游 insertChapters(vararg chapters)（BookChapterDao.insert 的整本覆盖写） */
  insertChapters(bookUrl: string, chapters: BookChapter[]): Promise<void>;
}
