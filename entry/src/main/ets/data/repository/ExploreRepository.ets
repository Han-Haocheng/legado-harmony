import { BookDao } from '../dao/BookDao';
import { BookSourceDao } from '../dao/BookSourceDao';
import { SearchBookDao } from '../dao/SearchBookDao';
import { BookShelfItem } from '../entities/BookShelfItem';
import { BookSource } from '../entities/BookSource';
import { BookSourcePart } from '../entities/BookSourcePart';
import { ExploreKind } from '../entities/rule/ExploreKind';
import { SearchBook } from '../entities/SearchBook';

/**
 * 发现/探索仓储。上游：`app/src/main/java/io/legado/app/data/repository/ExploreRepository.kt`（117 行）。
 *
 * 1:1 面：8 个方法名、参数、顺序与上游一致；两处网关/接口在本端缺位（见下），先就地声明。
 *
 * 形态差异：上游 3 个 `Flow`（书架项 / 发现分组 / 发现书源）→ 本端一次性 Promise 快照。
 *
 * TODO(跨域缺位)：`domain/gateway/ExploreBooksGateway` 尚未建立，本文件就地声明同名接口
 *   （只含 exploreBooks + saveSearchBooks，与上游该网关的方法面一致）；落地后删掉这里的声明改 import。
 *   `ExploreRepository` 上游是定义在同一个 .kt 里的接口，本端同样就地声明。
 *
 * TODO(依赖缺口·三处显式失败，不造替身)：
 *   1. `exploreBooks` 依赖 `WebBook.exploreBookSuspend`（web-impl 正在转写 WebBook）→ 本端抛错；
 *   2. `deleteSource` 依赖 `SourceHelp.deleteBookSource`（help 层未移植，且它会连带清书/分组）→ 抛错；
 *   3. `refreshSourceExploreKinds` 上游先 `clearExploreKindsCache()` 再解析；产品 BaseSource 只有
 *      `refreshExplore()` 接口声明、没有缓存清理实现 → 这里只重新解析并留 TODO（**缓存未清，可能与上游结果不同**）。
 *
 * ⚠️ 行为差异（类头重复一次，避免扫读漏看）：`refreshSourceExploreKinds` **没有清发现缓存**——
 *   产品的 BaseSource 只有 refreshExplore() 接口声明、无 clearExploreKindsCache 实现，
 *   因此刷新后仍可能读到旧缓存结果（与上游不等价，等 cache 层落地后补一行）。
 *
 * TODO(映射差异)：上游 `book.isNotShelf` 过滤；产品 `BookShelfItem` 投影没有该列，
 *   且 `BookShelfItem.type` 是 number（上游 Book.type 是 String）→ 映射按数值直传，等投影补列后校正。
 */

/** 上游 domain/gateway/ExploreBooksGateway（本端暂缺，落地后改为 import） */
export interface ExploreBooksGateway {
  exploreBooks(bookSource: BookSource, url: string, page: number, key: string | null): Promise<SearchBook[]>;

  saveSearchBooks(books: SearchBook[]): Promise<void>;
}

/** 上游 ExploreRepository.kt 内定义的同名接口 */
export interface ExploreRepository {
  getBookshelfItems(): Promise<SearchBook[]>;

  getExploreGroups(): Promise<string[]>;

  getExploreSources(query: string, selectedGroup: string): Promise<BookSourcePart[]>;

  getBookSource(sourceUrl: string): Promise<BookSource | null>;

  getSourceExploreKinds(sourceUrl: string): Promise<ExploreKind[]>;

  refreshSourceExploreKinds(sourceUrl: string): Promise<ExploreKind[]>;

  topSource(bookSource: BookSourcePart): Promise<void>;

  deleteSource(sourceUrl: string): Promise<void>;
}

export class ExploreRepositoryImpl implements ExploreRepository, ExploreBooksGateway {
  private readonly bookDao: BookDao;
  private readonly bookSourceDao: BookSourceDao;
  private readonly searchBookDao: SearchBookDao;

  constructor(bookDao: BookDao, bookSourceDao: BookSourceDao, searchBookDao: SearchBookDao) {
    this.bookDao = bookDao;
    this.bookSourceDao = bookSourceDao;
    this.searchBookDao = searchBookDao;
  }

  /** 上游 override fun getBookshelfItems(): Flow<List<SearchBook>> */
  async getBookshelfItems(): Promise<SearchBook[]> {
    const books: BookShelfItem[] = await this.bookDao.flowBookShelf();
    const result: SearchBook[] = [];
    for (const book of books) {
      // TODO：上游在这里 filterNot { it.isNotShelf }，产品投影无该列（见文件头）
      const item = new SearchBook();
      item.bookUrl = book.bookUrl;
      item.name = book.name;
      item.author = book.author;
      item.originName = book.originName;
      item.type = book.type;
      item.coverUrl = book.coverUrl;
      item.latestChapterTitle = book.latestChapterTitle ?? '';
      result.push(item);
    }
    return result;
  }

  /** 上游 override fun getExploreGroups(): Flow<List<String>> */
  async getExploreGroups(): Promise<string[]> {
    return await this.bookSourceDao.flowExploreGroups();
  }

  /** 上游 override fun getExploreSources(query, selectedGroup) */
  async getExploreSources(query: string, selectedGroup: string): Promise<BookSourcePart[]> {
    if (query.trim().length > 0) {
      if (query.startsWith('group:')) {
        // 上游 substringAfter("group:")
        return await this.bookSourceDao.flowGroupExplore(query.substring('group:'.length));
      }
      // TODO(方法面)：上游走 flowExplore(query) 的带键重载；产品拆成 flowExploreByKey(key)，这里对应
      return await this.bookSourceDao.flowExploreByKey(query);
    }
    if (selectedGroup.trim().length > 0) {
      return await this.bookSourceDao.flowGroupExplore(selectedGroup);
    }
    return await this.bookSourceDao.flowExplore();
  }

  /** 上游 override suspend fun getBookSource(sourceUrl): BookSource? */
  async getBookSource(sourceUrl: string): Promise<BookSource | null> {
    return await this.bookSourceDao.getBookSource(sourceUrl);
  }

  /** 上游 override suspend fun exploreBooks(...)：依赖 WebBook（见文件头 TODO） */
  async exploreBooks(bookSource: BookSource, url: string, page: number,
                     key: string | null): Promise<SearchBook[]> {
    throw new Error('ExploreRepositoryImpl.exploreBooks: WebBook.exploreBookSuspend 未转写');
  }

  /** 上游 override suspend fun saveSearchBooks(books) */
  async saveSearchBooks(books: SearchBook[]): Promise<void> {
    if (books.length === 0) return;
    await this.searchBookDao.insert(books);
  }

  /** 上游 override suspend fun getSourceExploreKinds(sourceUrl) */
  async getSourceExploreKinds(sourceUrl: string): Promise<ExploreKind[]> {
    const source: BookSource | null = await this.bookSourceDao.getBookSource(sourceUrl);
    return source === null ? [] : await source.exploreKinds();
  }

  /** 上游 override suspend fun refreshSourceExploreKinds(sourceUrl) */
  async refreshSourceExploreKinds(sourceUrl: string): Promise<ExploreKind[]> {
    const source: BookSource | null = await this.bookSourceDao.getBookSource(sourceUrl);
    if (source === null) return [];
    // TODO：上游先 source.clearExploreKindsCache()（产品无该实现，见文件头第 3 条）
    return await source.exploreKinds();
  }

  /** 上游 override suspend fun topSource(bookSource: BookSourcePart) */
  async topSource(bookSource: BookSourcePart): Promise<void> {
    // 上游：minOrder 后 upOrder(copy(customOrder = minOrder - 1))；
    // 产品 DAO 已把这两步合成 @Transaction moveToTop(sourceUrl)（customOrder = minOrder - 1），直接调用
    await this.bookSourceDao.moveToTop(bookSource.bookSourceUrl);
  }

  /** 上游 override suspend fun deleteSource(sourceUrl)：依赖 SourceHelp（见文件头 TODO） */
  async deleteSource(sourceUrl: string): Promise<void> {
    throw new Error('ExploreRepositoryImpl.deleteSource: SourceHelp.deleteBookSource 未转写');
  }
}
