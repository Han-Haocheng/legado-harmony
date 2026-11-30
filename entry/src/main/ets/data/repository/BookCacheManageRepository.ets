import { BookChapterDao } from '../dao/BookChapterDao';
import { BookDao } from '../dao/BookDao';
import { BookGroupDao } from '../dao/BookGroupDao';
import { Book } from '../entities/Book';
import { BookGroup } from '../entities/BookGroup';

/**
 * 缓存管理（书籍列表/分组/章节数）。上游：`app/src/main/java/io/legado/app/data/repository/BookCacheManageRepository.kt`（45 行）。
 *
 * 1:1 口径：Flow→Promise 数组、withContext(IO)→async。
 * TODO(依赖缺口)：缺 `data/model/BookChapterCacheInfo`（上游 data/model/BookChapterCacheInfo.kt）与
 *   BookChapterDao.getChapterCount/getVolumeCount/getChapterCacheInfoList 的逐书版本，
 *   故 getChapterCount/getVolumeCount/getChapterCacheInfo 三个方法保留签名、体内留 TODO。
 */
export class BookCacheManageRepository {
  private readonly bookDao: BookDao;
  private readonly bookChapterDao: BookChapterDao;
  private readonly bookGroupDao: BookGroupDao;

  constructor(bookDao: BookDao, bookChapterDao: BookChapterDao, bookGroupDao: BookGroupDao) {
    this.bookDao = bookDao;
    this.bookChapterDao = bookChapterDao;
    this.bookGroupDao = bookGroupDao;
  }

  /** 上游 fun flowBooks(): Flow<List<Book>> */
  async flowBooks(): Promise<Book[]> {
    return await this.bookDao.flowAll();
  }

  /** 上游 fun flowSelectableGroups(): Flow<List<BookGroup>> */
  async flowSelectableGroups(): Promise<BookGroup[]> {
    return await this.bookGroupDao.querySelect();
  }

  /** 上游 suspend fun getAllBooks(): List<Book> */
  async getAllBooks(): Promise<Book[]> {
    return await this.bookDao.all();
  }

  /** 上游 suspend fun getBook(bookUrl: String): Book? */
  async getBook(bookUrl: string): Promise<Book | null> {
    return await this.bookDao.getBook(bookUrl);
  }

  /** 上游 suspend fun getChapterCount(bookUrl: String): Int */
  async getChapterCount(bookUrl: string): Promise<number> {
    // TODO(依赖缺口)：BookChapterDao.getChapterCount(bookUrl) 尚未转写
    return 0;
  }

  /** 上游 suspend fun getVolumeCount(bookUrl: String): Int */
  async getVolumeCount(bookUrl: string): Promise<number> {
    // TODO(依赖缺口)：BookChapterDao.getVolumeCount(bookUrl) 尚未转写
    return 0;
  }

  /** 上游 suspend fun getChapterCacheInfo(bookUrl: String): List<BookChapterCacheInfo> */
  async getChapterCacheInfo(bookUrl: string): Promise<Map<string, Book[]> | null> {
    // TODO(依赖缺口)：缺 BookChapterCacheInfo 类型；BookChapterDao 只有分批版 getChapterCacheInfoList(bookUrls)
    return null;
  }
}
