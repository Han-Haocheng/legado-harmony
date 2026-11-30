import { SearchBook } from '../../data/entities/SearchBook';

/**
 * 上游 domain/usecase/SaveSearchBooksUseCase.kt（11 行）的 1:1 落地。
 *
 * TODO(接入): 上游 data/repository/SearchRepository.kt 未移植（产品只有 data/dao/SearchBookDao.ets +
 * data/SearchBookDaoImpl.ets）。这里只声明本用例用到的 saveSearchBooks；Repository 落地后换成 import，
 * 方法签名不变。
 */
export interface SearchRepository {
  saveSearchBooks(books: SearchBook[]): Promise<void>;
}

export class SaveSearchBooksUseCase {
  private readonly searchRepository: SearchRepository;

  constructor(searchRepository: SearchRepository) {
    this.searchRepository = searchRepository;
  }

  /** 上游 `suspend fun save(book: SearchBook) = save(listOf(book))` */
  async save(book: SearchBook): Promise<void> {
    await this.saveMany([book]);
  }

  /** 上游 `suspend fun save(books: List<SearchBook>)`：ArkTS 没有重载，改名为 saveMany，语义不变。 */
  async saveMany(books: SearchBook[]): Promise<void> {
    await this.searchRepository.saveSearchBooks(books);
  }
}
