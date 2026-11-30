import { BookDao } from '../dao/BookDao';
import { Book } from '../entities/Book';
import { LocalBookGateway } from '../../domain/gateway/LocalBookGateway';
import { LocalBook } from '../../model/localBook/LocalBook';

/**
 * 本地书删除。上游：`app/src/main/java/io/legado/app/data/repository/LocalBookRepository.kt`（14 行）。
 * 1:1：书不存在直接返回；否则把 deleteOriginal 透传给 LocalBook.deleteBook（产品同名方法已存在）。
 */
export class LocalBookRepository implements LocalBookGateway {
  private readonly bookDao: BookDao;

  constructor(bookDao: BookDao) {
    this.bookDao = bookDao;
  }

  /** 上游 override suspend fun deleteBook(bookUrl, deleteOriginal) */
  async deleteBook(bookUrl: string, deleteOriginal: boolean): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) return;
    LocalBook.deleteBook(book, deleteOriginal);
  }
}
