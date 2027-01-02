import { Book } from '../entities/Book';
import { BookChapter } from '../entities/BookChapter';
import { BookCacheMaintenanceGateway } from '../../domain/gateway/BookCacheMaintenanceGateway';

/**
 * 缓存维护（孤儿章节扫描/删除/字数重算）契约 —— 上游 app/src/main/java/io/legado/app/data/repository/
 * BookCacheMaintenanceRepository.kt（248 行，实现 BookCacheMaintenanceGateway，4 个方法 + 6 个私有助手）。
 * 唯一实现：BookCacheMaintenanceRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 4 个方法面与 BookCacheMaintenanceGateway 一致（scanOrphanedChapters / deleteOrphanedChapters /
 * scanRecountTargets / recountWordCounts），此处仅收敛命名；CacheEntry / RecountResult / RecountStats /
 * CacheMaintenanceGap 与 busyBookUrlsProvider 接线点属实现细节，在实现文件内。
 * 缓存根 C 类偏差（externalFilesDir/book_cache → filesDir/book_cache）与依赖缺口（BMC-GAP-1/2/3）
 * 登记见实现文件头。
 */
export interface BookCacheMaintenanceRepository extends BookCacheMaintenanceGateway {
  /** 本端 BookHelp 等价面（上游 BookHelp.kt:775-779 countCachedChapters 等的承载者；消费方
   *  AppModule sink / BookshelfManageController / CacheBook.MaintenanceSavePort 经此类型调用）。 */
  getCachedFileNames(book: Book): Promise<string[]>;

  countCachedChapters(book: Book): Promise<number>;

  /** 上游 BookHelp.clearCache(book) 等价（AppModule BookHelp.setSinks 的 sink 落点） */
  clearBookCacheDir(book: Book): boolean;

  /** 上游 BookHelp.updateCacheFolder(oldBook, newBook) 等价（换源/改名迁移缓存目录） */
  moveBookCacheDir(oldBook: Book, newBook: Book): boolean;

  /** 上游 BookHelp.saveText(book, bookChapter, content) 等价（CacheBook.MaintenanceSavePort 落盘） */
  saveChapterText(book: Book, chapter: BookChapter, content: string): void;

  /** 上游 BookHelp.hasContent(book, bookChapter) 等价（BookHelp.kt:789，CacheSavePort 面） */
  hasChapterContent(book: Book, chapter: BookChapter): boolean;

  /** 缓存管理屏：整书缓存字节（上游 CacheManageViewModel 字节统计承载） */
  bookCacheBytes(book: Book): number;

  /** 缓存管理屏：单章是否已缓存（上游 BookHelp.hasContent 公开入口） */
  isChapterContentCached(book: Book, chapter: BookChapter): boolean;

  /** 缓存管理：单章已缓存正文文件字节（本端平台补充，无上游同名方法；卷/未缓存/无文件为 0，仅正文面不含图片） */
  chapterCacheBytes(book: Book, chapter: BookChapter): number;

  /** 缓存管理屏：删除单章正文缓存 */
  deleteChapterContent(book: Book, chapter: BookChapter): boolean;
}
