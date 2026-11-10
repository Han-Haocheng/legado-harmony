import { Book } from '../data/entities/Book';
import { BookChapter } from '../data/entities/BookChapter';
import { ReadConfig } from '../help/config/ReadBookConfig';
import { ReplaceRule } from '../data/entities/ReplaceRule';
import { AppServices } from './AppServices';
import { bookReSegment, bookUseReplaceRule } from './BookContentAdapter';
import { Logger } from '../utils/AppLog';
import { SearchContentRepository } from '../data/repository/SearchContentRepository';
import { SearchResult as ContentSearchResult } from '../ui/book/searchContent/SearchResult';
import { Book as SearchBook } from './search/data/entities/Book';
import { BookChapter as SearchBookChapter } from './search/data/entities/BookChapter';
import { SearchContentHistory } from '../data/entities/SearchContentHistory';
import { SearchContentHistoryDao } from '../data/dao/SearchContentHistoryDao';
import { SearchContentPipeline } from './SearchContentPipeline';
import { OtherSettingsGateway, ReadSettingsGateway } from './search/domain/gateway/SettingsGateways';
import { OtherSettings, ReadSettings } from './search/domain/model/settings/Settings';

/**
 * 书内搜索命中的对外契约。view/ReaderView 只用 chapterIndex / chapterTitle / snippet / position
 * 四个字段，签名与手写版保持一致（调用点不改）。
 *
 * 命名：上游 ui/book/searchContent/SearchResult.kt 的翻译产物是另一个类
 * （ui/book/searchContent/SearchResult.ets，字段 resultText/queryIndexInChapter/…，仓储内部用），
 * 本类是本端 UI 的扁平命中契约，批 1 改名 SearchHit 以消除同名不同义。
 */
export class SearchHit {
  chapterIndex: number = 0;
  chapterTitle: string = '';
  /** 命中位置前后各 12 字的原文切片（保留换行，与阅读页正文是同一份文本） */
  snippet: string = '';
  /**
   * 命中词在本章搜索文本中的字符下标。
   * 注意：搜索文本按上游口径在正文前拼了净化后的标题（titleMode≠2 时），
   * 所以正文命中的下标会带标题前缀长度；当前 UI 只用 chapterIndex 定位，不消费该值。
   */
  position: number = 0;
}

/**
 * 结果条数上限。上游 SearchContentRepository 没有上限（逐章累计 emit），
 * 上限属于调用方：这里在适配层截断，仓储里一条都不截（差异 2）。
 */
const RESULT_LIMIT: number = 80;

/**
 * 平台边界：与 service/BookContentAdapter.ets 里的 SETTINGS 常量逐项一致（那里没有导出）。
 * chineseConverterType / adaptSpecialStyle 由阅读设置决定，鸿蒙端还没接进管线；
 * 接入时两处必须一起改，否则 SearchKey 的缓存身份与实际管线行为不符。
 */
const READ_SETTINGS: ReadSettings = { chineseConverterType: 0, adaptSpecialStyle: false };
const OTHER_SETTINGS: OtherSettings = { replaceEnableDefault: true };

class FixedReadSettingsGateway implements ReadSettingsGateway {
  currentSettings: ReadSettings = READ_SETTINGS;
}

class FixedOtherSettingsGateway implements OtherSettingsGateway {
  currentSettings: OtherSettings = OTHER_SETTINGS;
}

/**
 * 搜索历史 DAO。上游落 Room（search_content_history 表），鸿蒙端暂无该表，
 * 先用内存实现满足仓储的必填注入；重启即丢，且当前 UI 还没有历史面板（已知限制）。
 * 冲突策略对齐上游 @Insert(onConflict = REPLACE)。
 */
class InMemorySearchContentHistoryDao implements SearchContentHistoryDao {
  private rows: SearchContentHistory[] = [];
  private nextId: number = 1;

  insert(history: SearchContentHistory): void {
    if (history.id > 0) {
      for (let i = 0; i < this.rows.length; i++) {
        if (this.rows[i].id === history.id) {
          this.rows[i] = history;
          return;
        }
      }
    }
    history.id = this.nextId;
    this.nextId += 1;
    this.rows.push(history);
  }

  delete(id: number): void {
    const kept: SearchContentHistory[] = [];
    for (const row of this.rows) {
      if (row.id !== id) {
        kept.push(row);
      }
    }
    this.rows = kept;
  }

  deleteByBook(bookName: string | null, bookAuthor: string | null): void {
    // 上游 SQL 是 bookName = :bookName AND bookAuthor = :bookAuthor，参数为 NULL 时不命中（三值逻辑）
    if (bookName === null || bookAuthor === null) {
      return;
    }
    const kept: SearchContentHistory[] = [];
    for (const row of this.rows) {
      if (row.bookName !== bookName || row.bookAuthor !== bookAuthor) {
        kept.push(row);
      }
    }
    this.rows = kept;
  }

  deleteAll(): void {
    this.rows = [];
  }

  get(bookName: string | null, bookAuthor: string | null, query: string): SearchContentHistory | null {
    if (bookName === null || bookAuthor === null) {
      return null;
    }
    for (const row of this.rows) {
      if (row.bookName === bookName && row.bookAuthor === bookAuthor && row.query === query) {
        return row;
      }
    }
    return null;
  }
}

/**
 * 达到上限时从 emit 回调里抛出的哨兵。仓储无上限，截断是调用方的事：
 * 用它提前结束扫描，等价于手写版在章节循环里的 break，不必先把整本书读完再截 80 条。
 */
class SearchResultLimitReached extends Error {
  constructor() {
    super('');
    this.name = 'SearchResultLimitReached';
  }
}

/**
 * 书内搜索。内部换成 .refs/search-case 验证过的 SearchContentRepository 逐行翻译产物
 * （28 场景 / 72 页 100% 保真），本类只做平台适配，不再自己写匹配逻辑。
 *
 * 适配层处理的六条差异（对照 .refs/search-case/README.md §6）：
 *  1. 关键词不 trim：按字面搜，空格就是搜空格；只有空串直接返回（上游空 pattern 会死循环 / 每位置命中）。
 *  2. 无结果上限：仓储逐章累计 emit、一条不截；RESULT_LIMIT 只在这里生效。
 *  3. 标题参与搜索：titleMode≠2 / 卷名 / 正文为空时，仓储把净化后的标题拼进正文；
 *     titleMode 取自 ReadConfig，与阅读页同源。
 *  4. 上下文 12 字、保留换行：仓储按原文切片，适配层不再压平空白。
 *  5. 章节范围：上游只搜「本地书或正文已缓存章节」。鸿蒙端没有下载缓存，
 *     chapterFilesProvider 返回全部章节文件名（本地书本来就走 isLocal 全扫）。
 *  6. 同步 emit -> 异步正文：仓储的 search 已改为 async（emit 点位不变），正文逐章 await，
 *     内存里同一时刻只有一章，不是「先全量 await 再匹配」。
 *
 * 正文管线复用现有 help/book/ContentProcessor.ets（经 service/BookContentAdapter.ets 的
 * per-chapter 工厂），规则过滤 / 段首缩进 / img 标签剥离与阅读页完全同一条路径，
 * 保证 resultText 的下标和阅读页正文对齐。
 *
 * 已知取舍：仓储实例按调用创建（上游是单例），所以 getCache / getLastSession 的跨次复用
 * 在本适配层不可用；UI 目前每次打开搜索面板都清空结果，不需要该缓存。
 */
export class BookSearchService {
  static async search(book: Book, chapters: BookChapter[], keyword: string): Promise<SearchHit[]> {
    // 差异 1：不 trim。空串直接返回（省去整书 IO；仓储对空 pattern 本来就返回 0 条）。
    if (keyword.length === 0) {
      return [];
    }
    const config: ReadConfig = await AppServices.settings.loadReadConfig();
    const rules: ReplaceRule[] = await AppServices.replaceRules.queryAll();
    const parser = AppServices.parserOf(book);

    const searchBook: SearchBook = BookSearchService.toSearchBook(book);
    const searchChapters: SearchBookChapter[] = [];
    const sourceChapters: Map<number, BookChapter> = new Map<number, BookChapter>();
    for (const chapter of chapters) {
      searchChapters.push(BookSearchService.toSearchChapter(chapter));
      sourceChapters.set(chapter.index, chapter);
    }

    // 差异 3/4 的取值来源：titleMode 决定标题是否拼进正文，paragraphIndent 决定每段行首缩进，
    // 两者都必须和阅读页同源（ReaderView 读的也是这份 ReadConfig）。
    SearchContentPipeline.configure(book, rules, config.paragraphIndent);
    try {
      const repository: SearchContentRepository = new SearchContentRepository(
        (): number => config.titleMode,
        new InMemorySearchContentHistoryDao(),
        new FixedReadSettingsGateway(),
        new FixedOtherSettingsGateway(),
        (): number => SearchContentPipeline.getRulesRevision(),
        (): string => config.paragraphIndent,
        (bookUrl: string): SearchBookChapter[] => searchChapters,
        async (contentBook: SearchBook, contentChapter: SearchBookChapter): Promise<string | null> => {
          const source: BookChapter | undefined = sourceChapters.get(contentChapter.index);
          if (source === undefined) {
            return null;
          }
          try {
            return await parser.loadChapterContent(book, source);
          } catch (err) {
            // 上游 BookHelp.getContent 读不到正文返回 null -> 本章空结果（不中断整次搜索）；
            // 手写版也是逐章 catch 后 continue。
            Logger.warn('search loadChapter failed at ' + contentChapter.index.toString()
              + ': ' + (err as Error).message);
            return null;
          }
        },
        (filesBook: SearchBook): Set<string> => {
          // 差异 5：鸿蒙端没有下载缓存，所有章节都视为「正文已缓存」；
          // 返回空集会让在线书永远搜不到（本地书靠 isLocal 短路，不依赖这个集合）。
          const names: Set<string> = new Set<string>();
          for (const chapter of searchChapters) {
            names.add(chapter.getFileName());
          }
          return names;
        },
      );

      let collected: ContentSearchResult[] = [];
      try {
        await repository.search(searchBook, keyword, true, false, (results: ContentSearchResult[]): void => {
          collected = results;
          if (results.length >= RESULT_LIMIT) {
            throw new SearchResultLimitReached();
          }
        });
      } catch (err) {
        // 用 name 判断而不是 instanceof：Error 子类在转译/运行时的原型链不保证一致
        if ((err as Error).name !== 'SearchResultLimitReached') {
          throw err as Error;
        }
      }
      return BookSearchService.toPublicResults(collected);
    } finally {
      SearchContentPipeline.reset();
    }
  }

  /**
   * 鸿蒙 model/Book -> 转写仓储的 Book。仓储只用 isLocal / getUseReplaceRule / getReSegment /
   * name / origin / originName / type / bookUrl。
   */
  private static toSearchBook(book: Book): SearchBook {
    const searchBook: SearchBook = new SearchBook(
      book.bookUrl,
      book.name,
      book.author,
      book.originName,
      book.origin,
      book.type,
    );
    // 上游 getUseReplaceRule / getReSegment 读的是 BookConfig，鸿蒙端存在 readConfig 里。
    // 用 BookContentAdapter 的同名实现（含 epub 旧行的 bookUrl 兜底），并把生效值钉死，
    // 保证仓储算标题净化开关时与阅读页管线取到同一个值。
    searchBook.useReplaceRule = bookUseReplaceRule(book, OTHER_SETTINGS.replaceEnableDefault);
    searchBook.setReSegment(bookReSegment(book));
    return searchBook;
  }

  private static toSearchChapter(chapter: BookChapter): SearchBookChapter {
    return new SearchBookChapter(
      chapter.url,
      chapter.title,
      chapter.isVolume,
      chapter.bookUrl,
      chapter.index,
    );
  }

  /** 转写仓储的 SearchResult -> 对外契约（字段名不同，语义一一对应） */
  private static toPublicResults(results: ContentSearchResult[]): SearchHit[] {
    const limit: number = Math.min(results.length, RESULT_LIMIT);
    const mapped: SearchHit[] = [];
    for (let i = 0; i < limit; i++) {
      const item: ContentSearchResult = results[i];
      const result: SearchHit = new SearchHit();
      result.chapterIndex = item.chapterIndex;
      result.chapterTitle = item.chapterTitle;
      // 差异 4：仓储已按原文切前后 12 字并保留换行，这里不再压平空白
      result.snippet = item.resultText;
      result.position = item.queryIndexInChapter;
      mapped.push(result);
    }
    return mapped;
  }
}
