import { BookDao } from '../dao/BookDao';
import { BookSourceDao } from '../dao/BookSourceDao';
import { SearchBookDao } from '../dao/SearchBookDao';
import { SearchKeywordDao } from '../dao/SearchKeywordDao';
import { Book } from '../entities/Book';
import { BookShelfItem } from '../entities/BookShelfItem';
import { BookSource } from '../entities/BookSource';
import { BookSourcePart } from '../entities/BookSourcePart';
import { SearchBook } from '../entities/SearchBook';
import { SearchKeyword } from '../entities/SearchKeyword';
import { BookSearchScope } from '../../domain/model/BookSearchScope';
import { BookShelfKey } from '../../domain/usecase/ResolveBookShelfStateUseCase';
import { BookType } from '../../constant/BookType';

/**
 * 上游 data/repository/SearchRepository.kt（171 行）—— 搜索页的数据面（范围、历史、搜索书缓存、书源投影）。
 * 本文件 1:1 保留上游的「接口 + 实现」两段（同一文件），类名 SearchRepository / SearchRepositoryImpl 不变。
 *
 * 形状映射（平台差异）：
 *   - Flow<List<T>> / Flow<Set<T>> → Promise<T[]> / Promise<Set<T>>：本端无 Flow，订阅语义归调用方；
 *     上游三个 val（enabledGroups / enabledSources / bookshelfKeys）因此改成同名方法。
 *   - withContext(Dispatchers.IO) → 直接 await；vararg → 数组；List → 数组。
 *   - 构造参数 AppDatabase（上游 appDb 的 dao 聚合口）→ 本端按 4 个 DAO 注入：
 *     appDb.bookSourceDao / bookDao / searchKeywordDao / searchBookDao（本端 AppDatabase 不暴露 dao 聚合属性）。
 *   - BookSearchScope（上游 domain/model，本端在 domain/model/BookSearchScope.ets）的判定方法名不同：
 *     上游 scope.isAll / isSource / sourceUrls / groupNames → 本端 parsed.isAll() / sources[] / groups[]。
 *
 * TODO(缺 domain/gateway/BookSearchGateway)：本端 gateway 层只有 BookKnowledgeGateway.ets，故不写 implements。
 */
export interface SearchRepository {
  /** 上游 val enabledGroups: Flow<List<String>>（dao.flowEnabledGroups） */
  enabledGroups(): Promise<string[]>;
  /** 上游 val enabledSources: Flow<List<BookSourcePart>>（dao.flowEnabled） */
  enabledSources(): Promise<BookSourcePart[]>;
  /** 上游 val bookshelfKeys: Flow<Set<BookShelfKey>>（flowBookShelf 过滤 isNotShelf 后映射） */
  bookshelfKeys(): Promise<Set<BookShelfKey>>;

  /** 上游 fun searchBookshelf(query): Flow<List<BookShelfItem>> */
  searchBookshelf(query: string): Promise<BookShelfItem[]>;
  /** 上游 fun searchHistory(query): Flow<List<SearchKeyword>> */
  searchHistory(query: string): Promise<SearchKeyword[]>;

  saveSearchKeyword(keyword: string): Promise<void>;
  deleteSearchKeyword(item: SearchKeyword): Promise<void>;
  clearSearchKeywords(): Promise<void>;
  getEnableHasCover(name: string, author: string): Promise<SearchBook[]>;
  getSearchBook(bookUrl: string): Promise<SearchBook | null>;
  saveSearchBooks(books: SearchBook[]): Promise<void>;
  saveSearchBook(book: SearchBook): Promise<void>;
  updateSearchBook(book: SearchBook): Promise<void>;
  findChangeSourceBooks(name: string, author: string, screenKey: string, group: string): Promise<SearchBook[]>;
  deleteSearchBooks(books: SearchBook[]): Promise<void>;
  getBookSourcePart(sourceUrl: string): Promise<BookSourcePart | null>;
  getBookSource(sourceUrl: string): Promise<BookSource | null>;
}

export class SearchRepositoryImpl implements SearchRepository {
  private readonly bookSourceDao: BookSourceDao;
  private readonly bookDao: BookDao;
  private readonly searchKeywordDao: SearchKeywordDao;
  private readonly searchBookDao: SearchBookDao;

  constructor(bookSourceDao: BookSourceDao, bookDao: BookDao,
    searchKeywordDao: SearchKeywordDao, searchBookDao: SearchBookDao) {
    this.bookSourceDao = bookSourceDao;
    this.bookDao = bookDao;
    this.searchKeywordDao = searchKeywordDao;
    this.searchBookDao = searchBookDao;
  }

  /** 上游 override val enabledGroups（appDb.bookSourceDao.flowEnabledGroups()） */
  async enabledGroups(): Promise<string[]> {
    return this.bookSourceDao.flowEnabledGroups();
  }

  /** 上游 override val enabledSources（appDb.bookSourceDao.flowEnabled()） */
  async enabledSources(): Promise<BookSourcePart[]> {
    return this.bookSourceDao.flowEnabled();
  }

  /** 上游 override val bookshelfKeys：filterNot { it.isNotShelf } → map { BookShelfKey(name, author, bookUrl) } → toSet() */
  async bookshelfKeys(): Promise<Set<BookShelfKey>> {
    const items: BookShelfItem[] = await this.bookDao.flowBookShelf();
    const keys: Set<BookShelfKey> = new Set<BookShelfKey>();
    for (let i: number = 0; i < items.length; i++) {
      const item: BookShelfItem = items[i];
      // 上游 Book.isNotShelf 是成员属性；本端 BookShelfItem 不是 Book，按同一判据取位（BookType.notShelf）
      if ((item.type & BookType.notShelf) !== 0) {
        continue;
      }
      keys.add(new BookShelfKey(item.name, item.author, item.bookUrl));
    }
    return keys;
  }

  /** 上游 override fun searchBookshelf(query)：keyword 空 → 空列表（flowOf(emptyList())），否则按关键字查书架 */
  async searchBookshelf(query: string): Promise<BookShelfItem[]> {
    const keyword: string = query.trim();
    if (keyword.length === 0) {
      return [];
    }
    return this.bookDao.flowBookShelfSearch(keyword);
  }

  /** 上游 override fun searchHistory(query)：keyword 空 → 全部（flowByTime），否则按关键字（flowSearch） */
  async searchHistory(query: string): Promise<SearchKeyword[]> {
    const keyword: string = query.trim();
    if (keyword.length === 0) {
      return this.searchKeywordDao.flowByTime();
    }
    return this.searchKeywordDao.flowSearch(keyword);
  }

  /** 上游 override suspend fun saveSearchKeyword：已存在则 usage+1 且刷新 lastUseTime，否则新插 usage = 1 */
  async saveSearchKeyword(keyword: string): Promise<void> {
    const key: string = keyword.trim();
    if (key.length === 0) {
      return;
    }
    const history: SearchKeyword | null = await this.searchKeywordDao.get(key);
    if (history !== null) {
      history.usage += 1;
      history.lastUseTime = Date.now();
      await this.searchKeywordDao.update(history);
    } else {
      const created: SearchKeyword = new SearchKeyword();
      created.word = key;
      created.usage = 1;
      await this.searchKeywordDao.insert(created);
    }
  }

  /** 上游 override suspend fun deleteSearchKeyword(item) */
  async deleteSearchKeyword(item: SearchKeyword): Promise<void> {
    await this.searchKeywordDao.delete(item);
  }

  /** 上游 override suspend fun clearSearchKeywords()（deleteAll） */
  async clearSearchKeywords(): Promise<void> {
    await this.searchKeywordDao.deleteAll();
  }

  /**
   * 上游 override suspend fun getBookSourceParts(scope: BookSearchScope): List<BookSourcePart>
   * （本端接口未声明该方法：搜索范围的选择逻辑已由 ui/book/search 的 SearchScope + 模型侧承担；
   *   这里 1:1 保留实现，便于上层在接入 BookSearchGateway 时直接用）
   */
  async getBookSourceParts(scope: BookSearchScope): Promise<BookSourcePart[]> {
    const selected: Set<BookSourcePart> = new Set<BookSourcePart>();
    if (scope.isAll()) {
      const all: BookSourcePart[] = await this.bookSourceDao.allEnabledPart();
      for (let i: number = 0; i < all.length; i++) {
        selected.add(all[i]);
      }
    } else if (scope.isSource()) {
      // parsed 是 BookSearchScope 的私有缓存，对外只有 sourceUrls()/groupNames() 这组访问器
      const urls: string[] = scope.sourceUrls();
      for (let i: number = 0; i < urls.length; i++) {
        const part: BookSourcePart | null = await this.bookSourceDao.getBookSourcePart(urls[i]);
        if (part !== null) {
          selected.add(part);
        }
      }
    } else {
      const groups: string[] = scope.groupNames();
      for (let i: number = 0; i < groups.length; i++) {
        const parts: BookSourcePart[] = await this.bookSourceDao.getEnabledPartByGroup(groups[i]);
        for (let j: number = 0; j < parts.length; j++) {
          selected.add(parts[j]);
        }
      }
    }
    if (selected.size === 0) {
      return this.bookSourceDao.allEnabledPart();
    }
    const list: BookSourcePart[] = Array.from(selected);
    list.sort((a: BookSourcePart, b: BookSourcePart): number => a.customOrder - b.customOrder);
    return list;
  }

  /** 上游 override suspend fun getBookSource(sourceUrl): BookSource? */
  async getBookSource(sourceUrl: string): Promise<BookSource | null> {
    return this.bookSourceDao.getBookSource(sourceUrl);
  }

  /** 上游 override suspend fun getEnableHasCover(name, author): List<SearchBook> */
  async getEnableHasCover(name: string, author: string): Promise<SearchBook[]> {
    return this.searchBookDao.getEnableHasCover(name, author);
  }

  /** 上游 override suspend fun getSearchBook(bookUrl): SearchBook? */
  async getSearchBook(bookUrl: string): Promise<SearchBook | null> {
    return this.searchBookDao.getSearchBook(bookUrl);
  }

  /** 上游 override suspend fun saveSearchBooks(books)：空列表提前返回（不写库） */
  async saveSearchBooks(books: SearchBook[]): Promise<void> {
    if (books.length === 0) {
      return;
    }
    await this.searchBookDao.insert(books);
  }

  /** 上游 override suspend fun saveSearchBook(book) */
  async saveSearchBook(book: SearchBook): Promise<void> {
    await this.searchBookDao.insert([book]);
  }

  /** 上游 override suspend fun updateSearchBook(book) */
  async updateSearchBook(book: SearchBook): Promise<void> {
    await this.searchBookDao.update([book]);
  }

  /** 上游 override suspend fun findChangeSourceBooks：screenKey 空 → changeSourceByGroup，否则 changeSourceSearch */
  async findChangeSourceBooks(name: string, author: string, screenKey: string, group: string): Promise<SearchBook[]> {
    if (screenKey.length === 0) {
      return this.searchBookDao.changeSourceByGroup(name, author, group);
    }
    return this.searchBookDao.changeSourceSearch(name, author, screenKey, group);
  }

  /** 上游 override suspend fun deleteSearchBooks(books)：空列表提前返回 */
  async deleteSearchBooks(books: SearchBook[]): Promise<void> {
    if (books.length === 0) {
      return;
    }
    await this.searchBookDao.delete(books);
  }

  /** 上游 override suspend fun getBookSourcePart(sourceUrl): BookSourcePart? */
  async getBookSourcePart(sourceUrl: string): Promise<BookSourcePart | null> {
    return this.bookSourceDao.getBookSourcePart(sourceUrl);
  }
}
