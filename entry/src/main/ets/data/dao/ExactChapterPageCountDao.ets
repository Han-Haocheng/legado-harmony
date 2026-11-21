import { ExactChapterPageCountEntity } from '../entities/ExactChapterPageCountEntity';

/**
 * ExactChapterPageCountDao 存储契约 —— 上游 data/dao/ExactChapterPageCountDao.kt（3 个方法）逐方法复刻。
 * 上游是 Room 的同步 / Flow 形态，本端统一 Promise；方法注释保留上游 @Query 原文。
 */
export interface ExactChapterPageCountDao {
  /** 上游 Query：select * from exact_chapter_page_counts ；返回 List<ExactChapterPageCountEntity> */
  getByLayout(bookId: string, layoutSignature: number, engineVersion: number): Promise<ExactChapterPageCountEntity[]>;
  /** 上游 Insert；返回 Unit */
  upsert(entity: ExactChapterPageCountEntity): Promise<void>;
  /** 上游 Query：delete from exact_chapter_page_counts where bookId = :bookId and chapterId = :chapterId；返回 Unit */
  deleteChapter(bookId: string, chapterId: string): Promise<void>;
}
