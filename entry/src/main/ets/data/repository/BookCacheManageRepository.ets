import { Book } from '../entities/Book';
import { BookGroup } from '../entities/BookGroup';
import { BookChapterCacheInfo } from '../model/BookChapterCacheInfo';

/**
 * 缓存管理（书籍列表/分组/章节数）契约 —— 上游 app/src/main/java/io/legado/app/data/repository/
 * BookCacheManageRepository.kt（45 行）。
 * 唯一实现：BookCacheManageRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 1:1 口径：7 个成员逐条对齐。形态差异（唯一允许）：Flow → Promise 数组；withContext(IO) → async。
 */
export interface BookCacheManageRepository {
  /** 上游 fun flowBooks(): Flow<List<Book>> */
  flowBooks(): Promise<Book[]>;

  /** 上游 fun flowSelectableGroups(): Flow<List<BookGroup>> */
  flowSelectableGroups(): Promise<BookGroup[]>;

  /** 上游 suspend fun getAllBooks(): List<Book> */
  getAllBooks(): Promise<Book[]>;

  /** 上游 suspend fun getBook(bookUrl: String): Book? */
  getBook(bookUrl: string): Promise<Book | null>;

  /** 上游 suspend fun getChapterCount(bookUrl: String): Int */
  getChapterCount(bookUrl: string): Promise<number>;

  /** 上游 suspend fun getVolumeCount(bookUrl: String): Int */
  getVolumeCount(bookUrl: string): Promise<number>;

  /** 上游 suspend fun getChapterCacheInfo(bookUrl: String): List<BookChapterCacheInfo> */
  getChapterCacheInfo(bookUrl: string): Promise<BookChapterCacheInfo[]>;
}
