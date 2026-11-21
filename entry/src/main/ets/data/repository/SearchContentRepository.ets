// Kotlin 源: app/src/main/java/io/legado/app/data/repository/SearchContentRepository.kt（364 行）
//
// 逐行等价转写。与上游的四处形状差异都是平台边界（README §3）：
//  1. appDb.bookChapterDao.getChapterList → chapterListProvider
//  2. BookHelp.getContent → chapterContentProvider（null = 读不到正文）
//  3. BookHelp.getChapterFiles → chapterFilesProvider
//  4. Flow<List<SearchResult>> + flowOn(Default) → emit 回调（emit 点位与顺序不变）
//  5. Kotlin data class → class + withBookRevision/withProgress（copy 的替身）
//  6. historyDao 必填、历史方法去 suspend（DAO 注入是同步的）
// Kotlin 的 `javaClass.simpleName` 由各异常类的 name 属性承载，供 harness 渲染。
//
// 集成改动（集成方唯一改动，逐行逻辑未动）：正文读取是异步 IO（鸿蒙 parser.loadChapterContent
// 返回 Promise），因此 chapterContentProvider 返回 Promise，search / searchChapter 变成 async
// 并在取正文处 await。emit 点位、累计语义、逐章 ensureConsistent、进度计算全部保持原样；
// 内存里同一时刻只有一章正文（不是"先全量 await 再匹配"）。

import type { SearchContentHistoryDao } from "../dao/SearchContentHistoryDao";
import { Book } from "../entities/Book";
import { BookChapter } from "../entities/BookChapter";
import { SearchContentHistory } from "../entities/SearchContentHistory";
import type { OtherSettingsGateway, ReadSettingsGateway } from "../../service/search/domain/gateway/SettingsGateways";
import { SearchContentPipeline, settingsSnapshotEquals } from "../../service/SearchContentPipeline";
import type { SettingsSnapshot } from "../../help/book/ContentProcessor";
import { SemanticChapterBridge } from "../../help/book/SemanticChapterBridge";
import { SearchResult } from "../../ui/book/searchContent/SearchResult";
import { ChineseUtils } from "../../utils/ChineseUtils";
import {
  isHighSurrogate,
  isLowSurrogate,
  RegexDeadlineSequence,
  trimEndChars,
} from "../../utils/RegexDeadlineSequence";

/** Session invalidated by a settings/content change; the UI owns the localized message. */
export class SearchContentChangedException extends Error {
  constructor() {
    super("");
    this.name = "SearchContentChangedException";
  }
}

/** 上游 kotlinx.coroutines.CancellationException（JVM 上是 java.util.concurrent.CancellationException） */
export class CancellationException extends Error {
  constructor(message: string) {
    super(message);
    this.name = "CancellationException";
  }
}

export class SearchSession {
  readonly bookUrl: string;
  readonly query: string;
  readonly replaceEnabled: boolean;
  readonly regexReplace: boolean;
  readonly results: SearchResult[];

  constructor(
    bookUrl: string,
    query: string,
    replaceEnabled: boolean,
    regexReplace: boolean,
    results: SearchResult[],
  ) {
    this.bookUrl = bookUrl;
    this.query = query;
    this.replaceEnabled = replaceEnabled;
    this.regexReplace = regexReplace;
    this.results = results;
  }
}

/** 上游 private data class SearchKey */
class SearchKey {
  readonly bookUrl: string | null;
  readonly query: string;
  readonly replaceEnabled: boolean;
  readonly regexReplace: boolean;
  readonly titleMode: number;
  readonly settings: SettingsSnapshot;
  readonly useReplaceRule: boolean;
  readonly reSegment: boolean;
  readonly rulesRevision: number;
  readonly bookRevision: number;
  readonly paragraphIndent: string;

  constructor(
    bookUrl: string | null,
    query: string,
    replaceEnabled: boolean,
    regexReplace: boolean,
    titleMode: number,
    settings: SettingsSnapshot,
    useReplaceRule: boolean,
    reSegment: boolean,
    rulesRevision: number,
    bookRevision: number,
    paragraphIndent: string,
  ) {
    this.bookUrl = bookUrl;
    this.query = query;
    this.replaceEnabled = replaceEnabled;
    this.regexReplace = regexReplace;
    this.titleMode = titleMode;
    this.settings = settings;
    this.useReplaceRule = useReplaceRule;
    this.reSegment = reSegment;
    this.rulesRevision = rulesRevision;
    this.bookRevision = bookRevision;
    this.paragraphIndent = paragraphIndent;
  }

  /** 等价于 Kotlin `copy(bookRevision = value)` */
  withBookRevision(bookRevision: number): SearchKey {
    return new SearchKey(
      this.bookUrl,
      this.query,
      this.replaceEnabled,
      this.regexReplace,
      this.titleMode,
      this.settings,
      this.useReplaceRule,
      this.reSegment,
      this.rulesRevision,
      bookRevision,
      this.paragraphIndent,
    );
  }
}

function searchKeyEquals(a: SearchKey | null, b: SearchKey | null): boolean {
  if (a === null || b === null) {
    return a === b;
  }
  return a.bookUrl === b.bookUrl
    && a.query === b.query
    && a.replaceEnabled === b.replaceEnabled
    && a.regexReplace === b.regexReplace
    && a.titleMode === b.titleMode
    && settingsSnapshotEquals(a.settings, b.settings)
    && a.useReplaceRule === b.useReplaceRule
    && a.reSegment === b.reSegment
    && a.rulesRevision === b.rulesRevision
    && a.bookRevision === b.bookRevision
    && a.paragraphIndent === b.paragraphIndent;
}

/** 上游 getResultAndQueryIndex 的 Pair<Int, String> */
class QueryIndexResult {
  readonly queryIndexInResult: number;
  readonly text: string;

  constructor(queryIndexInResult: number, text: string) {
    this.queryIndexInResult = queryIndexInResult;
    this.text = text;
  }
}

/** 上游 private data class SearchMatch */
class SearchMatch {
  readonly position: number;
  readonly length: number;

  constructor(position: number, length: number) {
    this.position = position;
    this.length = length;
  }
}

const REGEX_SEARCH_TIMEOUT_MILLIS: number = 3000;

export class SearchContentRepository {
  private readonly titleModeProvider: () => number;
  private readonly historyDao: SearchContentHistoryDao;
  private readonly readSettingsGateway: ReadSettingsGateway | null;
  private readonly otherSettingsGateway: OtherSettingsGateway | null;
  private readonly rulesRevisionProvider: () => number;
  private readonly paragraphIndentProvider: () => string;
  private readonly chapterListProvider: (bookUrl: string) => BookChapter[];
  private readonly chapterContentProvider: (book: Book, chapter: BookChapter) => Promise<string | null>;
  private readonly chapterFilesProvider: (book: Book) => Set<string>;

  private lastSearchResults: SearchResult[] | null = null;
  private lastQueryKey: SearchKey | null = null;
  private sessionBook: Book | null = null;
  private lastSearchSession: SearchSession | null = null;

  /**
   * 每次 beginSearch / clearSession 自增。被取消的旧搜索可能还卡在不可中断的
   * BookHelp.getContent 里，回到主流程后不能再用旧结果覆盖新会话的缓存。
   * 上游用 @Volatile 保证跨线程可见性；TS 单线程，字段本身即可见。
   */
  private searchGeneration: number = 0;

  constructor(
    titleModeProvider: () => number,
    historyDao: SearchContentHistoryDao,
    readSettingsGateway: ReadSettingsGateway | null,
    otherSettingsGateway: OtherSettingsGateway | null,
    rulesRevisionProvider: () => number,
    paragraphIndentProvider: () => string,
    chapterListProvider: (bookUrl: string) => BookChapter[],
    chapterContentProvider: (book: Book, chapter: BookChapter) => Promise<string | null>,
    chapterFilesProvider: (book: Book) => Set<string>,
  ) {
    this.titleModeProvider = titleModeProvider;
    this.historyDao = historyDao;
    this.readSettingsGateway = readSettingsGateway;
    this.otherSettingsGateway = otherSettingsGateway;
    this.rulesRevisionProvider = rulesRevisionProvider;
    this.paragraphIndentProvider = paragraphIndentProvider;
    this.chapterListProvider = chapterListProvider;
    this.chapterContentProvider = chapterContentProvider;
    this.chapterFilesProvider = chapterFilesProvider;
  }

  private getEffectiveHistoryDao(): SearchContentHistoryDao {
    return this.historyDao;
  }

  /** 上游 saveHistory：同 (书, 作者, 关键词) 覆盖写；DAO 已是 Promise 形态，这里整体 await */
  async saveHistory(book: Book, query: string): Promise<void> {
    const existing: SearchContentHistory | null =
      await this.getEffectiveHistoryDao().get(book.name, book.author, query);
    const history: SearchContentHistory = existing !== null
      ? existing
      : new SearchContentHistory(0, book.name, book.author, query, SceneClock.now());
    history.time = SceneClock.now();
    await this.getEffectiveHistoryDao().insert(history);
  }

  async deleteHistory(id: number): Promise<void> {
    await this.getEffectiveHistoryDao().delete(id);
  }

  async clearHistory(book: Book | null, onlyThisBook: boolean): Promise<void> {
    if (onlyThisBook && book !== null) {
      await this.getEffectiveHistoryDao().deleteByBook(book.name, book.author);
    } else {
      await this.getEffectiveHistoryDao().deleteAll();
    }
  }

  getLastSession(bookUrl: string): SearchSession | null {
    const session: SearchSession | null = this.lastSearchSession;
    if (session === null || session.bookUrl !== bookUrl) {
      return null;
    }
    const key: SearchKey = this.searchKey(
      this.sessionBook, session.query, session.replaceEnabled, session.regexReplace);
    return searchKeyEquals(this.lastQueryKey, key) ? session : null;
  }

  beginSearch(
    book: Book | null,
    query: string,
    replaceEnabled: boolean,
    regexReplace: boolean,
  ): void {
    this.searchGeneration += 1;
    // 书还没加载好时只做代次失效，不要用空 bookUrl 覆盖可恢复的最近会话。
    if (book === null) {
      return;
    }
    this.cacheResults(book, query, replaceEnabled, regexReplace, []);
  }

  clearSession(bookUrl: string): void {
    if (this.lastSearchSession !== null && this.lastSearchSession.bookUrl === bookUrl) {
      this.searchGeneration += 1;
      this.lastSearchResults = null;
      this.lastQueryKey = null;
      this.lastSearchSession = null;
    }
  }

  getCache(
    book: Book | null,
    query: string,
    replaceEnabled: boolean,
    regexReplace: boolean,
  ): SearchResult[] | null {
    const key: SearchKey = this.searchKey(book, query, replaceEnabled, regexReplace);
    return searchKeyEquals(this.lastQueryKey, key) ? this.lastSearchResults : null;
  }

  /**
   * 上游是 `Flow<List<SearchResult>>`（冷流 + flowOn(Dispatchers.Default)）。
   * 这里保留「收集时才取代次 / 逐章 emit / 末尾再确认一次」的全部语义，只把收集器换成回调，
   * 并去掉协程调度与 ensureActive()（平台并发边界）。
   */
  async search(
    book: Book,
    query: string,
    replaceEnabled: boolean,
    regexReplace: boolean,
    emit: (results: SearchResult[]) => void,
  ): Promise<void> {
    // 冷流在收集时才拿到当前代次：收集前若已被新的 beginSearch 取代，本代次结果不再落缓存。
    const generation: number = this.searchGeneration;
    const contentProcessor: SearchContentPipeline = SearchContentPipeline.get(book.name, book.origin);
    const key: SearchKey = this.searchKey(book, query, replaceEnabled, regexReplace);
    const processingSettings: SettingsSnapshot = key.settings;
    const chapters: BookChapter[] = this.chapterListProvider(book.bookUrl);
    const totalChapters: number = chapters.length;
    const cacheChapterNames: Set<string> = new Set<string>(this.chapterFilesProvider(book));
    const visited: Map<number, number> = new Map<number, number>();
    let observedBookRevision: number = key.bookRevision;

    const ensureConsistent = (): void => {
      if (generation !== this.searchGeneration) {
        throw new CancellationException("Search replaced");
      }
      const current: SearchKey = this.searchKey(book, query, replaceEnabled, regexReplace);
      const processingChanged: boolean = !searchKeyEquals(current.withBookRevision(key.bookRevision), key);
      let bodyChanged: boolean = false;
      if (current.bookRevision !== observedBookRevision) {
        visited.forEach((revision: number, index: number) => {
          if (revision !== SearchContentPipeline.chapterRevision(book.bookUrl, index)) {
            bodyChanged = true;
          }
        });
      }
      if (processingChanged || bodyChanged) {
        this.clearSession(book.bookUrl);
        throw new SearchContentChangedException();
      }
      observedBookRevision = current.bookRevision;
    };

    const allResults: SearchResult[] = [];
    const publishCache = (results: SearchResult[]): void => {
      if (generation === this.searchGeneration
        && searchKeyEquals(key, this.searchKey(book, query, replaceEnabled, regexReplace))) {
        this.cacheResults(book, query, replaceEnabled, regexReplace, results, key);
      }
    };

    for (const bookChapter of chapters) {

      ensureConsistent();

      if (Book.isLocal(book) || cacheChapterNames.has(bookChapter.getFileName())) {
        visited.set(bookChapter.index, SearchContentPipeline.chapterRevision(book.bookUrl, bookChapter.index));
        const rawChapterResults: SearchResult[] = await this.searchChapter(
          query,
          book,
          bookChapter,
          contentProcessor,
          replaceEnabled,
          regexReplace,
          processingSettings,
          key.titleMode,
          key.paragraphIndent,
        );
        const chapterResults: SearchResult[] = [];
        for (const item of rawChapterResults) {
          if (totalChapters > 0) {
            const ratio: number = Math.fround(
              Math.fround(bookChapter.index + 1) / Math.fround(totalChapters));
            const progressPercent: number = Math.fround(ratio * 100);
            chapterResults.push(item.withProgress(progressPercent));
          } else {
            chapterResults.push(item);
          }
        }

        ensureConsistent();
        if (chapterResults.length > 0) {
          for (const item of chapterResults) {
            allResults.push(item);
          }
          publishCache(allResults);
          emit(allResults.slice());
        }
      }
    }
    ensureConsistent();
    publishCache(allResults);
    emit(allResults.slice());
    ensureConsistent();
  }

  private cacheResults(
    book: Book | null,
    query: string,
    replaceEnabled: boolean,
    regexReplace: boolean,
    results: SearchResult[],
    key: SearchKey | null = null,
  ): void {
    // Kotlin 的默认参数 `key: SearchKey = searchKey(...)`；TS 默认值不能引用 this，这里显式兜底
    const effectiveKey: SearchKey = key === null
      ? this.searchKey(book, query, replaceEnabled, regexReplace)
      : key;
    const cachedResults: SearchResult[] = results.slice();
    this.lastSearchResults = cachedResults;
    this.lastQueryKey = effectiveKey;
    this.sessionBook = book;
    this.lastSearchSession = new SearchSession(
      book === null ? "" : book.bookUrl,
      query,
      replaceEnabled,
      regexReplace,
      cachedResults,
    );
  }

  private searchKey(
    book: Book | null,
    query: string,
    replaceEnabled: boolean,
    regexReplace: boolean,
  ): SearchKey {
    const read = this.readSettingsGateway === null ? null : this.readSettingsGateway.currentSettings;
    const defaults: boolean = this.otherSettingsGateway === null
      ? true
      : this.otherSettingsGateway.currentSettings.replaceEnableDefault;
    const settings: SettingsSnapshot = {
      chineseConverterType: read === null ? 0 : read.chineseConverterType,
      adaptSpecialStyle: read === null ? true : read.adaptSpecialStyle,
      replaceEnableDefault: defaults,
    };
    return new SearchKey(
      book === null ? null : book.bookUrl,
      query,
      replaceEnabled,
      regexReplace,
      this.titleModeProvider(),
      settings,
      book === null ? defaults : book.getUseReplaceRule(defaults),
      book === null ? false : book.getReSegment(),
      this.rulesRevisionProvider(),
      book === null ? 0 : SearchContentPipeline.semanticRevision(book.bookUrl),
      this.paragraphIndentProvider(),
    );
  }

  private async searchChapter(
    query: string,
    book: Book,
    chapter: BookChapter,
    contentProcessor: SearchContentPipeline,
    replaceEnabled: boolean,
    regexReplace: boolean,
    settings: SettingsSnapshot,
    titleMode: number,
    paragraphIndent: string,
  ): Promise<SearchResult[]> {
    const chineseConverterType: number = settings.chineseConverterType;
    const defaultReplaceEnabled: boolean = settings.replaceEnableDefault;
    const searchResultsWithinChapter: SearchResult[] = [];
    const chapterContent: string | null = await this.chapterContentProvider(book, chapter);
    if (chapterContent === null) {
      return searchResultsWithinChapter;
    }

    // 不修改 DAO 返回的实体：缓存文件名、替换规则的标题匹配都还要用原始标题。
    let resultChapterTitle: string = chapter.title;
    if (chineseConverterType === 1) {
      resultChapterTitle = ChineseUtils.t2s(chapter.title);
    } else if (chineseConverterType === 2) {
      resultChapterTitle = ChineseUtils.s2t(chapter.title);
    }

    const bodyContent = contentProcessor.getContent(
      book,
      chapter,
      chapterContent,
      false,
      replaceEnabled,
      true,
      true,
      paragraphIndent,
      settings,
    );
    const includeTitle: boolean = titleMode !== 2
      || chapter.isVolume
      || bodyContent.textList.length === 0;
    const adaptSpecialStyle: boolean = settings.adaptSpecialStyle;
    const semanticBody: string = trimEndChars(
      SemanticChapterBridge.semanticBody(bodyContent.textList, adaptSpecialStyle), "\n");
    let mContent: string;
    if (includeTitle) {
      // 标题净化必须与阅读页一致（阅读页不看"搜索替换"开关）。若这里受开关影响，
      // 标题长度不同会让本章所有正文命中整体位移，直达下标就会落到另一个同词上。
      const title: string = chapter.getDisplayTitle(
        contentProcessor.getTitleReplaceRules(),
        book.getUseReplaceRule(defaultReplaceEnabled),
        true,
        chineseConverterType,
      );
      mContent = semanticBody.length === 0 ? title : title + "\n" + semanticBody;
    } else {
      mContent = semanticBody;
    }

    const matches: SearchMatch[] = this.searchPosition(mContent, query, regexReplace);

    for (let index = 0; index < matches.length; index++) {
      const match: SearchMatch = matches[index];
      const construct: QueryIndexResult = this.getResultAndQueryIndex(mContent, match.position, match.length);
      const result: SearchResult = new SearchResult(
        book.bookUrl,
        index,
        construct.text,
        resultChapterTitle,
        query,
        chapter.index,
        construct.queryIndexInResult,
        match.position,
        match.length,
        regexReplace,
      );
      searchResultsWithinChapter.push(result);
    }
    return searchResultsWithinChapter;
  }

  private searchPosition(content: string, pattern: string, regexReplace: boolean): SearchMatch[] {
    const positions: SearchMatch[] = [];
    // 空关键词下 indexOf 恒返回 0（死循环）、正则匹配每个位置；调用方负责挡掉空白查询。
    if (pattern.length === 0) {
      return positions;
    }
    if (regexReplace) { // 正则表达式搜索
      let regex: RegExp | null = null;
      try {
        regex = new RegExp(pattern, "g");
      } catch (error) {
        return positions;
      }
      // 正则无法被协程取消，只能靠字符访问时的截止时间抛出来打断指数回溯。
      const guarded: RegexDeadlineSequence = new RegexDeadlineSequence(content, REGEX_SEARCH_TIMEOUT_MILLIS);
      let match: RegExpExecArray | null = regex.exec(content);
      while (match !== null) {
        guarded.check();
        const start: number = match.index;
        const length: number = match[0].length;
        // 零宽匹配（a*、(?=x) 等）拼不出合法选区，focus 会落到 anchor 前一位。
        if (length > 0) {
          positions.push(new SearchMatch(start, length));
        }
        if (length === 0) {
          // JS 的 exec 在零宽命中时不会自动前进（Kotlin 的 Regex.find 会），手工推进一格。
          regex.lastIndex = start + 1;
        }
        match = regex.exec(content);
      }
    } else {
      let index: number = content.indexOf(pattern);
      while (index >= 0) {
        positions.push(new SearchMatch(index, pattern.length));
        index = content.indexOf(pattern, index + pattern.length);
      }
    }
    return positions;
  }

  private getResultAndQueryIndex(
    content: string,
    queryIndexInContent: number,
    matchLength: number,
  ): QueryIndexResult {
    const length: number = 12;
    let po1: number = Math.max(queryIndexInContent - length, 0);
    let po2: number = Math.min(queryIndexInContent + matchLength + length, content.length);
    // 不要在代理对中间切片段：resultText 里出现半个 emoji 会渲染成乱码。
    if (po1 >= 1 && po1 < content.length && isLowSurrogate(content.charCodeAt(po1))) {
      po1 -= 1;
    }
    if (po2 >= 1 && po2 < content.length && isHighSurrogate(content.charCodeAt(po2 - 1))) {
      po2 += 1;
    }
    const queryIndexInResult: number = queryIndexInContent - po1;
    const newText: string = content.substring(po1, po2);
    return new QueryIndexResult(queryIndexInResult, newText);
  }
}

/**
 * 历史写入的时钟。上游 SaveHistory 直接 System.currentTimeMillis()；golden 不能带时间戳，
 * 所以 harness 只需要一个可用值，生产集成时替换为真实时钟（README §3 边界 4）。
 */
class SceneClock {
  static now(): number {
    return Date.now();
  }
}