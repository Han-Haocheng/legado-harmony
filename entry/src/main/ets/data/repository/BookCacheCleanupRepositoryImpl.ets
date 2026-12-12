import { BookDao } from '../dao/BookDao';
import { Book } from '../entities/Book';
import { BookCacheCleanupGateway } from '../../domain/gateway/BookCacheCleanupGateway';
import { getBookFolderNameNoCache } from '../../help/book/BookExtensions';
import { FileUtils } from '../../utils/FileUtils';
import { BookCacheCleanupRepository } from './BookCacheCleanupRepository';

/**
 * BookCacheCleanupRepositoryImpl —— 上游 data/repository/BookCacheCleanupRepository.kt（20 行）的产品落地。
 * 契约：BookCacheCleanupRepository.ets；路径规则：help/book/BookExtensions.getBookFolderNameNoCache，
 * 缓存根由 AppModule 统一注入 filesDir + '/book_cache'。
 *
 * 为什么不调 help/book/BookHelp.ets 的 clearCache：本端那个 clearCache 是 sink 形态，
 * 装配方 service/localBook/import/ImportPlatform.ets:55-59 注入的是**空实现**。直接调用会静默
 * 什么都不删 —— 对「清缓存」这种破坏性且有反馈的动作，静默成功比报错更糟，故本类按上游同一路径规则自己删。
 */
export class BookCacheCleanupRepositoryImpl implements BookCacheCleanupRepository, BookCacheCleanupGateway {
  private readonly bookDao: BookDao;
  private readonly bookCacheRoot: string;

  constructor(bookDao: BookDao, bookCacheRoot: string) {
    this.bookDao = bookDao;
    this.bookCacheRoot = bookCacheRoot;
  }

  /** 上游 override fun clearAll() = BookHelp.clearCache()（本端 clearAll 统一成 Promise，见网关文件头） */
  async clearAll(): Promise<void> {
    FileUtils.delete(this.bookCacheRoot, true);
    FileUtils.createFolderIfNotExist(this.bookCacheRoot);
  }

  /**
   * 上游 override suspend fun clear(bookUrl: String): Boolean。
   * 语义逐字对齐：书不存在返回 false；存在则删该书的缓存目录并返回 true
   * （上游即使该目录本来为空也返回 true，本端不额外判断「有没有缓存」）。
   */
  async clear(bookUrl: string): Promise<boolean> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return false;
    }
    FileUtils.delete(this.bookCacheRoot + '/' + getBookFolderNameNoCache(book), true);
    return true;
  }
}
