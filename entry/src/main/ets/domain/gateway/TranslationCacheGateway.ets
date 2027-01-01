import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { TranslationCache } from '../../data/entities/TranslationCache';

/**
 * TranslationCacheGateway —— 上游 domain/gateway/TranslationCacheGateway.kt（70 行，15 个方法）逐项复刻。
 *
 * 形态差异（B1 局部替身）：上游 getCacheFile(...): java.io.File → 本端返回缓存文件路径 string
 * （实现类 TranslationCacheRepositoryImpl 用 @kit.CoreFileKit 按路径读写，见 docs/known-deviations.md 平台替身节）。
 * 其余：suspend -> async（Promise）；List<T> -> T[]；String? -> string | null；Long -> number。
 */
export interface TranslationCacheGateway {
  /** 上游 fun getCacheFile(book: Book, bookChapter: BookChapter, targetLanguage: String): File */
  getCacheFile(book: Book, bookChapter: BookChapter, targetLanguage: string): string;

  /** 上游 suspend fun readTranslation(book, bookChapter, targetLanguage): String? */
  readTranslation(book: Book, bookChapter: BookChapter, targetLanguage: string): Promise<string | null>;

  /** 上游 suspend fun writeTranslation(book, bookChapter, targetLanguage, content: String) */
  writeTranslation(book: Book, bookChapter: BookChapter, targetLanguage: string,
    content: string): Promise<void>;

  /** 上游 suspend fun deleteTranslation(book, bookChapter, targetLanguage) */
  deleteTranslation(book: Book, bookChapter: BookChapter, targetLanguage: string): Promise<void>;

  /** 上游 suspend fun deleteTranslationForBook(book, targetLanguage) */
  deleteTranslationForBook(book: Book, targetLanguage: string): Promise<void>;

  /** 上游 suspend fun deleteAllTranslation() */
  deleteAllTranslation(): Promise<void>;

  /** 上游 fun getTranslationCacheSize(): Long */
  getTranslationCacheSize(): number;

  /** 上游 fun computeContentHash(content: String): String */
  computeContentHash(content: string): string;

  /** 上游 fun computeCacheKey(bookUrl, chapterIndex, chunkIndex, targetLanguage): String */
  computeCacheKey(bookUrl: string, chapterIndex: number, chunkIndex: number,
    targetLanguage: string): string;

  /** 上游 suspend fun getCachedChunks(book, bookChapter, targetLanguage, contentHash): List<TranslationCache> */
  getCachedChunks(book: Book, bookChapter: BookChapter, targetLanguage: string,
    contentHash: string): Promise<TranslationCache[]>;

  /** 上游 suspend fun getCachedChunk(book, bookChapter, targetLanguage, chunkIndex): TranslationCache? */
  getCachedChunk(book: Book, bookChapter: BookChapter, targetLanguage: string,
    chunkIndex: number): Promise<TranslationCache | null>;

  /** 上游 suspend fun saveChunk(book, bookChapter, targetLanguage, chunkIndex, originalChunkContent, originalContentHash, provider, status, translatedContent, errorMessage) */
  saveChunk(book: Book, bookChapter: BookChapter, targetLanguage: string, chunkIndex: number,
    originalChunkContent: string, originalContentHash: string, provider: string, status: number,
    translatedContent: string | null, errorMessage: string | null): Promise<void>;

  /** 上游 suspend fun clearChunkCacheForChapter(book, bookChapter, targetLanguage) */
  clearChunkCacheForChapter(book: Book, bookChapter: BookChapter, targetLanguage: string): Promise<void>;

  /** 上游 suspend fun clearChunkCacheForBook(book, targetLanguage) */
  clearChunkCacheForBook(book: Book, targetLanguage: string): Promise<void>;

  /** 上游 suspend fun clearAllChunkCache() */
  clearAllChunkCache(): Promise<void>;
}
