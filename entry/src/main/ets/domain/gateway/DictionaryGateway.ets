import { Book } from '../../data/entities/Book';
import { BookDictionary, DictPair } from '../model/TranslationModels';

/**
 * DictionaryGateway —— 上游 domain/gateway/DictionaryGateway.kt（11 行，3 个方法）逐项复刻。
 *
 * 形态差异：上游三个同步 fun（synchronized + File）-> 本端 Promise（见 DictionaryRepositoryImpl 文件头）。
 * BookDictionary / DictPair 取自 canonical domain/model/TranslationModels.ets。
 */
export interface DictionaryGateway {
  /** 上游 fun getBookDictionaries(book: Book): BookDictionary */
  getBookDictionaries(book: Book): Promise<BookDictionary>;

  /** 上游 fun mergeDiscoveredPairs(book: Book, newPairs: List<DictPair>): BookDictionary */
  mergeDiscoveredPairs(book: Book, newPairs: DictPair[]): Promise<BookDictionary>;

  /** 上游 fun clearBookDictionary(book: Book) */
  clearBookDictionary(book: Book): Promise<void>;
}
