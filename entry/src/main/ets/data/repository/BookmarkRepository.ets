import { Bookmark } from '../entities/Bookmark';

/**
 * 书签仓储契约 —— 上游 app/src/main/java/io/legado/app/data/repository/BookmarkRepository.kt（53 行）。
 * 唯一实现：BookmarkRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 形态差异（与上游逐条对齐后保留的唯一允许差异）：Flow → Promise 一次性快照；vararg → 单条/数组。
 */
export interface BookmarkRepository {
  /** 上游 fun flowAll(): Flow<List<Bookmark>> */
  flowAll(): Promise<Bookmark[]>;

  /** 上游 fun flowByBook(bookName, bookAuthor): Flow<List<Bookmark>> */
  flowByBook(bookName: string, bookAuthor: string): Promise<Bookmark[]>;

  /** 上游 suspend fun getAll(): List<Bookmark> */
  getAll(): Promise<Bookmark[]>;

  /** 上游 suspend fun getByBook(bookName, bookAuthor): List<Bookmark> */
  getByBook(bookName: string, bookAuthor: string): Promise<Bookmark[]>;

  /** 上游 suspend fun getByChapterRange(bookName, bookAuthor, chapterIndex, startPos, endPos) */
  getByChapterRange(bookName: string, bookAuthor: string, chapterIndex: number,
    startPos: number, endPos: number): Promise<Bookmark[]>;

  /** 上游 suspend fun save(bookmark) */
  save(bookmark: Bookmark): Promise<void>;

  /** 上游 suspend fun deleteAll(bookmarks: List<Bookmark>) */
  deleteAll(bookmarks: Bookmark[]): Promise<void>;

  /** 上游 suspend fun saveAll(bookmarks: List<Bookmark>) */
  saveAll(bookmarks: Bookmark[]): Promise<void>;

  /** 上游 suspend fun delete(bookmark) */
  delete(bookmark: Bookmark): Promise<void>;
}
