import { SearchBook } from '../../data/entities/SearchBook';
import { SearchRepository } from '../../data/repository/SearchRepository';

/**
 * 上游 domain/usecase/SaveSearchBooksUseCase.kt（11 行）逐项复刻。
 *
 * 形态差异：两个 save 重载在 ArkTS 里合并为 save(book) 与 saveMany(books)（ArkTS 不做同名参数重载）；
 * suspend -> async（Promise）。委托目标 = data/repository/SearchRepository（已落地，saveSearchBooks 在场）。
 */
export class SaveSearchBooksUseCase {
  private readonly searchRepository: SearchRepository;

  constructor(searchRepository: SearchRepository) {
    this.searchRepository = searchRepository;
  }

  /** 上游 suspend fun save(book: SearchBook) = save(listOf(book)) */
  async save(book: SearchBook): Promise<void> {
    await this.saveMany([book]);
  }

  /** 上游 suspend fun save(books: List<SearchBook>) = searchRepository.saveSearchBooks(books) */
  async saveMany(books: SearchBook[]): Promise<void> {
    await this.searchRepository.saveSearchBooks(books);
  }
}
