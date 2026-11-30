import { BookDao } from '../dao/BookDao';
import { Book } from '../entities/Book';
import { BookHelp } from '../../help/book/BookHelp';
import { BookCacheCleanupGateway } from '../../domain/gateway/BookCacheCleanupGateway';

/**
 * 书源缓存清理。上游：`app/src/main/java/io/legado/app/data/repository/BookCacheCleanupRepository.kt`（20 行）。
 *
 * TODO(依赖缺口)：产品 BookHelp 只有 `clearCache(book: Book)`，没有上游的 `BookHelp.clearCache()` 全量入口，
 *   clearAll() 暂留空实现，补无参 clearCache 后改为一行转发。
 */
export class BookCacheCleanupRepository implements BookCacheCleanupGateway {
  private readonly bookDao: BookDao;

  constructor(bookDao: BookDao) {
    this.bookDao = bookDao;
  }

  /** 上游 override fun clearAll() */
  async clearAll(): Promise<void> {
    // TODO(依赖缺口)：BookHelp.clearCache()（无参全量清理）尚未转写
  }

  /** 上游 override suspend fun clear(bookUrl: String): Boolean */
  async clear(bookUrl: string): Promise<boolean> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) {
      return false;
    }
    BookHelp.clearCache(book);
    return true;
  }
}
