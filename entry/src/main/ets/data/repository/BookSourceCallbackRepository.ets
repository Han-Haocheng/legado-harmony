import { BookDao } from '../dao/BookDao';
import { BookSourceDao } from '../dao/BookSourceDao';
import { Book } from '../entities/Book';
import { BookSource } from '../entities/BookSource';
import { BookSourceCallbackGateway } from '../../domain/gateway/BookSourceCallbackGateway';

/**
 * 书架删除回调（通知书源钩子）。上游：`app/src/main/java/io/legado/app/data/repository/BookSourceCallbackRepository.kt`（17 行）。
 *
 * TODO(依赖缺口)：`model/SourceCallBack`（SourceCallBack.callBackBook / DEL_BOOK_SHELF）尚未转写，
 *   本方法的回调调用先留 TODO；书与书源的查询顺序保持上游一致（书不存在直接返回，不查书源）。
 */
export class BookSourceCallbackRepository implements BookSourceCallbackGateway {
  private readonly bookDao: BookDao;
  private readonly bookSourceDao: BookSourceDao;

  constructor(bookDao: BookDao, bookSourceDao: BookSourceDao) {
    this.bookDao = bookDao;
    this.bookSourceDao = bookSourceDao;
  }

  /** 上游 override suspend fun onDeleteFromShelf(bookUrl: String) */
  async onDeleteFromShelf(bookUrl: string): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) return;
    const source: BookSource | null = await this.bookSourceDao.getBookSource(book.origin);
    // TODO(依赖缺口)：SourceCallBack.callBackBook(SourceCallBack.DEL_BOOK_SHELF, source, book)
  }
}
