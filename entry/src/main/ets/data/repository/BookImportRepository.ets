import { BookDao } from '../dao/BookDao';
import { BookChapterDao } from '../dao/BookChapterDao';
import { Book } from '../entities/Book';
import { BookHelp } from '../../help/book/BookHelp';

/**
 * 本地书导入（防抖查询 + 迁移重绑）。上游：`app/src/main/java/io/legado/app/data/repository/BookImportRepository.kt`（53 行）。
 *
 * TODO(依赖缺口)：上游 flowLocalBooks 用 `Room invalidationTrackerFlow("books")` + 防抖 + mapLatest 做
 *   被动刷新；产品 AppDatabase 是静态句柄、没有 invalidationTracker，先降级为一次性查询
 *   （调用方仍可轮询重取），不造假 Flow。
 * TODO(依赖缺口)：`Book.canSafelyRebindTo(filePath)`（help/book/BookExtensions.kt）尚未转写，
 *   findAndRebind 暂不加该守卫，只判 bookUrl == filePath。
 * TODO(依赖缺口)：`appDb.runInTransaction {}` 无产品等价物（AppDatabase 无 getter），
 *   两步写（delByBook / replace）暂未包事务。
 */
export class BookImportRepository {
  private readonly bookDao: BookDao;
  private readonly bookChapterDao: BookChapterDao;

  constructor(bookDao: BookDao, bookChapterDao: BookChapterDao) {
    this.bookDao = bookDao;
    this.bookChapterDao = bookChapterDao;
  }

  /** 上游 fun flowLocalBooks(): Flow<List<Book>>（本端一次性读取，见文件头 TODO） */
  async flowLocalBooks(): Promise<Book[]> {
    return await this.bookDao.getLocal();
  }

  /** 上游 suspend fun findByFileName(fileName): Book? */
  async findByFileName(fileName: string): Promise<Book | null> {
    return await this.bookDao.getBookByFileName(fileName);
  }

  /** 上游 suspend fun findAndRebind(fileName, filePath): Book? */
  async findAndRebind(fileName: string, filePath: string): Promise<Book | null> {
    const book: Book | null = await this.bookDao.getBookByFileName(fileName);
    if (book === null) return null;
    if (book.bookUrl === filePath) return book;
    // 迁主键后旧目录的正文偏移对新文件没有意义：latestChapterTime 归零让 isLocalModified() 为真
    const reboundBook: Book = Book.copyOf(book);
    reboundBook.bookUrl = filePath;
    reboundBook.latestChapterTime = 0;
    // TODO(依赖缺口)：缺 appDb.runInTransaction，下面两步未包事务
    await this.bookChapterDao.delByBook(book.bookUrl);
    await this.bookDao.replace(book, reboundBook);
    BookHelp.updateCacheFolder(book, reboundBook);
    return reboundBook;
  }
}
