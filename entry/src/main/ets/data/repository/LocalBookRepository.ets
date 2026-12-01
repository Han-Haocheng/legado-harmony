import { BookDao } from '../dao/BookDao';
import { Book } from '../entities/Book';
import { LocalBookGateway } from '../../domain/gateway/LocalBookGateway';

/** 删除本地书的最小能力（LocalBook.deleteBook 的实例方法投影） */
export type LocalBookDeleter = (book: Book, deleteOriginal: boolean) => void;

/**
 * 本地书删除。上游：`app/src/main/java/io/legado/app/data/repository/LocalBookRepository.kt`（14 行）。
 * 1:1：书不存在直接返回；否则把 deleteOriginal 透传给 LocalBook.deleteBook。
 *
 * 形态差异：上游 `LocalBook` 是 object（静态入口），产品 `LocalBook` 是需要 11 项依赖的实例
 * （model/localBook/LocalBook.ets 的 LocalBookDeps，装配见 service/localBook/import/ImportPlatform.ets），
 * 仓储层无法自行 new 出来，故按「能力注入」处理：装配点传 LocalBook 实例的 deleteBook 绑定。
 */
export class LocalBookRepository implements LocalBookGateway {
  private readonly bookDao: BookDao;
  private readonly deleteLocalBook: LocalBookDeleter;

  constructor(bookDao: BookDao, deleteLocalBook: LocalBookDeleter) {
    this.bookDao = bookDao;
    this.deleteLocalBook = deleteLocalBook;
  }

  /** 上游 override suspend fun deleteBook(bookUrl, deleteOriginal) */
  async deleteBook(bookUrl: string, deleteOriginal: boolean): Promise<void> {
    const book: Book | null = await this.bookDao.getBook(bookUrl);
    if (book === null) return;
    this.deleteLocalBook(book, deleteOriginal);
  }
}
