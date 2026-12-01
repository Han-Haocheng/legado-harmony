import { BookChapterDao } from '../dao/BookChapterDao';
import { BookChapterCacheInfo } from '../model/BookChapterCacheInfo';
import { BookDao } from '../dao/BookDao';
import { BookGroupDao } from '../dao/BookGroupDao';
import { Book } from '../entities/Book';
import { BookGroup } from '../entities/BookGroup';

/**
 * 缓存管理（书籍列表/分组/章节数）。上游：`app/src/main/java/io/legado/app/data/repository/BookCacheManageRepository.kt`（45 行）。
 *
 * 1:1 口径：Flow→Promise 数组、withContext(IO)→async。
 * 7 个成员全部有实现：getChapterCount / getVolumeCount / getChapterCacheInfo 接 BookChapterDao 的
 * 逐书查询（COUNT(url) / COUNT(url) and isVolume=1 / 四列投影，见 data/BookChapterDaoImpl.ets）。
 * 原实现在这三处留 TODO 是因为当时缺 BookChapterCacheInfo 类型与逐书 DAO 方法，2026-12-01
 * 缓存管理页接入时补齐；数据全部来自 chapters 表，不是替身。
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

  /** 上游 suspend fun getChapterCount(bookUrl: String): Int = bookChapterDao.getChapterCount(bookUrl) */
  async getChapterCount(bookUrl: string): Promise<number> {
    return await this.bookChapterDao.getChapterCount(bookUrl);
  }

  /** 上游 suspend fun getVolumeCount(bookUrl: String): Int = bookChapterDao.getVolumeCount(bookUrl) */
  async getVolumeCount(bookUrl: string): Promise<number> {
    return await this.bookChapterDao.getVolumeCount(bookUrl);
  }

  /**
   * 上游 suspend fun getChapterCacheInfo(bookUrl: String): List<BookChapterCacheInfo>
   *   = bookChapterDao.getChapterCacheInfoList(bookUrl)。
   * 本端该 DAO 方法改名为 getChapterCacheInfoListForBook：同名批量投影
   * getChapterCacheInfoList(bookUrls[]) 已被书架/序号换算占用（见 BookChapterDao.ets 文件头）。
   */
  async getChapterCacheInfo(bookUrl: string): Promise<BookChapterCacheInfo[]> {
    return await this.bookChapterDao.getChapterCacheInfoListForBook(bookUrl);
  }
}
