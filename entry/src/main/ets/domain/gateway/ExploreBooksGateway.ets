import { BookSource } from '../../data/entities/BookSource';
import { SearchBook } from '../../data/entities/SearchBook';

/**
 * ExploreBooksGateway —— 上游 domain/gateway/ExploreBooksGateway.kt（15 行，3 个方法）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）；上游 key: String? = null 的默认参数 → 可选参数 key?: string | null。
 */
export interface ExploreBooksGateway {
  /** 上游 suspend fun getBookSource(sourceUrl: String): BookSource? */
  getBookSource(sourceUrl: string): Promise<BookSource | null>;

  /** 上游 suspend fun exploreBooks(bookSource: BookSource, url: String, page: Int, key: String? = null): List<SearchBook> */
  exploreBooks(bookSource: BookSource, url: string, page: number, key?: string | null): Promise<SearchBook[]>;

  /** 上游 suspend fun saveSearchBooks(books: List<SearchBook>) */
  saveSearchBooks(books: SearchBook[]): Promise<void>;
}
