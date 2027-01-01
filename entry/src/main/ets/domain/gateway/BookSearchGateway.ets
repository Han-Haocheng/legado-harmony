import { BookSource } from '../../data/entities/BookSource';
import { BookSourcePart } from '../../data/entities/BookSourcePart';
import { SearchBook } from '../../data/entities/SearchBook';
import { BookSearchScope } from '../model/BookSearchScope';

/**
 * BookSearchGateway —— 上游 domain/gateway/BookSearchGateway.kt（12 行，3 个方法）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）；List<T> -> T[]；String? -> string | null。
 */
export interface BookSearchGateway {
  /** 上游 suspend fun getBookSourceParts(scope: BookSearchScope): List<BookSourcePart> */
  getBookSourceParts(scope: BookSearchScope): Promise<BookSourcePart[]>;

  /** 上游 suspend fun getBookSource(sourceUrl: String): BookSource? */
  getBookSource(sourceUrl: string): Promise<BookSource | null>;

  /** 上游 suspend fun saveSearchBooks(books: List<SearchBook>) */
  saveSearchBooks(books: SearchBook[]): Promise<void>;
}
