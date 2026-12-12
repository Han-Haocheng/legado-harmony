import { BookChapterDao } from '../dao/BookChapterDao';
import { BookChapterCacheInfo } from '../model/BookChapterCacheInfo';
import { BookDao } from '../dao/BookDao';
import { BookGroupDao } from '../dao/BookGroupDao';
import { Book } from '../entities/Book';
import { BookGroup } from '../entities/BookGroup';
import { BookCacheManageRepository } from './BookCacheManageRepository';

/**
 * BookCacheManageRepositoryImpl —— 上游 data/repository/BookCacheManageRepository.kt（45 行）的产品落地。
 * 契约：BookCacheManageRepository.ets；DAO 面：BookDao + BookChapterDao + BookGroupDao。
 * 1:1 口径：7 个成员逐条对齐。形态差异（唯一允许）：Flow → Promise 数组；withContext(IO) → async。
 * 数据全部来自 chapters 表，不是替身。
 */
export class BookCacheManageRepositoryImpl implements BookCacheManageRepository {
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
