/**
 * 搜索页状态机：上游 `ui/book/search/SearchViewModel.kt`（1105 行）的本批子集。
 *
 * 本批实现（与上游同名同序）：
 *  - initialize / updateQuery / submitSearch / loadMore / stopSearch / clearSearchResults；
 *  - 范围：toggleScopeGroup / toggleScopeSource / selectAllScope / removeScopeItem / 范围解析成书源；
 *  - 历史：saveSearchKeyword / deleteHistory / confirmClearHistory；
 *  - 结果：mergeSearchResults（按 name+author 合并多源）、sortedWithSearchPriority、按源分组；
 *  - 加书架：查重 + 写 books 表（在线书 origin = 书源主键）。
 *
 * 本批不实现（见 SearchContract 文件头）：内容质量抽样、加书架冲突共存/迁移、按源「查看全部」弹层、
 * 搜索建议（书架书名）、源类型过滤、布局模式切换。
 *
 * 与上游的调度差异：上游 SearchBooksUseCase 逐源 emit Progress 事件（可中断的 Flow）；本端用
 * SourceScheduler 的 per-source Promise，每个源完成时立刻 publish 一次，同样做到「进度 + 结果流式出现」，
 * 中断靠 token + isSearching 标记（平台请求本身不可中断，见 help/http 文件头）。
 */
import { BookSource } from '../../../data/entities/BookSource';
import { BookSourcePart } from '../../../data/entities/BookSourcePart';
import { BookShelfKey } from '../../../domain/usecase/ResolveBookShelfStateUseCase';
import { Book } from '../../../data/entities/Book';
import { BookType } from '../../../constant/BookType';
import { AppModule } from '../../../di/AppModule';
import { Logger } from '../../../utils/AppLog';
import { SearchBook, SourceScheduler } from '../../../service/source/schedule/SourceScheduler';
import { UnsupportedRuleModeException } from '../../../model/analyzeRule/AnalyzeRule';
import {
  AddToShelfIntent, ClearSearchResultsIntent, ConfirmClearHistoryIntent, DeleteHistoryIntent,
  InitializeIntent, LoadMoreIntent, MatchMode, OpenBookInfoEffect, OpenSearchBookIntent,
  OpenSourceManageEffect,
  OpenSourceManageIntent, RemoveScopeItemIntent, SearchEffect, SearchEmptyScopeAction,
  SearchIntent, SearchResultItemUi, SearchUiState, SelectAllScopeIntent, SetClearHistoryDialogVisibleIntent,
  SetScopeSheetVisibleIntent, ShowMessageEffect, SourceFailure, StopSearchIntent, SubmitSearchIntent,
  ToggleScopeGroupIntent, ToggleScopeSourceIntent, UpdateQueryIntent, UseHistoryKeywordIntent
} from './SearchContract';
import { BookSearchScope, SearchScope, ScopeSourceItem } from './SearchScope';
import { SearchHistoryStore } from './SearchHistoryStore';
import {
  groupBySource, mergeSearchResults, removeSearchResults, resolveShelfState, resultKeyOf,
  sortedWithSearchPriority, withShelfState
} from './SearchResultMerge';
import { SearchKeyword } from '../../../data/entities/SearchKeyword';

/** 结果错误文本上限：真机日志里书源异常可能带整段 HTML，UI 只展示前 200 字 */
const MAX_ERROR_TEXT: number = 200;
/** 翻页上限：防 nextPage 规则成环（上游靠引擎内部 order 保护，本端在调度层兜底） */
const MAX_SEARCH_PAGE: number = 10;
/** 「全部书源」的显示文案（上游 R.string.all_source） */
const ALL_SOURCE_LABEL: string = '全部书源';
const UNKNOWN_SOURCE_LABEL: string = '未知书源';

/** 单源搜索结果（success=false 时 message 是失败原因） */
class SourceOutcome {
  sourceUrl: string = '';
  sourceName: string = '';
  books: SearchBook[] = [];
  message: string = '';

  success(): boolean {
    return this.message.length === 0;
  }
}

/** 单页搜索结果（用于算 hasMore / 是否新书） */
class PageOutcome {
  newBookCount: number = 0;
  fulfilledSources: number = 0;
}

export class BookSearchModel {
  readonly state: SearchUiState = new SearchUiState();
  private readonly scope: SearchScope = new SearchScope('');
  private readonly history: SearchHistoryStore;
  private readonly scheduler: SourceScheduler;
  private onStateChanged: () => void = () => {};
  private onEffect: (effect: SearchEffect) => void = () => {};
  private onBookAdded: (bookName: string) => void = () => {};

  /** (name,author) -> 结果项；保持插入顺序 */
  private readonly resultMap: Map<string, SearchResultItemUi> = new Map<string, SearchResultItemUi>();
  /** bookUrl -> (name,author) 键，用于「同 url 异名项」的合并判定 */
  private readonly bookUrlIndex: Map<string, string> = new Map<string, string>();
  /** 已启用的全部书源（按 customOrder 排序），范围解析的兜底数据源 */
  private allEnabled: BookSource[] = [];
  /** 当前搜索 token：每次 submit/stop/clear 自增，用来丢弃过期源的返回 */
  private token: number = 0;
  private currentPage: number = 0;
  /** 本页开始前的结果数，用于「本页是否有新书」判定 */
  private countBeforePage: number = 0;

  constructor(history: SearchHistoryStore, scheduler: SourceScheduler = new SourceScheduler()) {
    this.history = history;
    this.scheduler = scheduler;
  }

  bind(onStateChanged: () => void, onEffect: (effect: SearchEffect) => void,
    onBookAdded: (bookName: string) => void): void {
    this.onStateChanged = onStateChanged;
    this.onEffect = onEffect;
    this.onBookAdded = onBookAdded;
  }

  /**
   * 上游 initialize(key, scopeRaw)：载入书源/历史/书架，恢复范围与关键字，
   * 有初始关键字时立即发起一次搜索（上游 initializeAfterScopeLoaded 同义）。
   */
  async initialize(key: string, scopeRaw: string): Promise<void> {
    await this.reloadSources();
    this.scope.update(scopeRaw);
    this.state.query = key;
    await this.reloadHistory();
    await this.reloadBookshelf();
    this.syncScopeState();
    this.publish();
    const keyword: string = key.trim();
    if (keyword.length > 0) {
      this.state.query = keyword;
      await this.submitSearch(keyword);
    }
  }

  /** 上游 onIntent(intent)：唯一入口，按意图类型分发 */
  onIntent(intent: SearchIntent): void {
    if (intent instanceof InitializeIntent) {
      const init: InitializeIntent = intent as InitializeIntent;
      this.initialize(init.key, init.scopeRaw).catch((err: Error) => {
        Logger.error('search initialize failed: ' + err.message);
      });
      return;
    }
    if (intent instanceof UpdateQueryIntent) {
      const update: UpdateQueryIntent = intent as UpdateQueryIntent;
      this.updateQuery(update.query, update.showSuggestions);
      return;
    }
    if (intent instanceof SubmitSearchIntent) {
      this.submitSearch(this.state.query).catch((err: Error) => {
        Logger.error('submit search failed: ' + err.message);
      });
      return;
    }
    if (intent instanceof LoadMoreIntent) {
      this.loadMore().catch((err: Error) => {
        Logger.error('load more failed: ' + err.message);
      });
      return;
    }
    if (intent instanceof StopSearchIntent) {
      this.stopSearch(true);
      return;
    }
    if (intent instanceof ClearSearchResultsIntent) {
      this.clearSearchResults();
      return;
    }
    if (intent instanceof UseHistoryKeywordIntent) {
      const use: UseHistoryKeywordIntent = intent as UseHistoryKeywordIntent;
      this.state.query = use.keyword;
      this.submitSearch(use.keyword).catch((err: Error) => {
        Logger.error('history search failed: ' + err.message);
      });
      return;
    }
    if (intent instanceof DeleteHistoryIntent) {
      const del: DeleteHistoryIntent = intent as DeleteHistoryIntent;
      this.deleteHistory(del.item);
      return;
    }
    if (intent instanceof SetClearHistoryDialogVisibleIntent) {
      this.state.showClearHistoryDialog =
        (intent as SetClearHistoryDialogVisibleIntent).visible;
      this.publish();
      return;
    }
    if (intent instanceof ConfirmClearHistoryIntent) {
      this.confirmClearHistory();
      return;
    }
    if (intent instanceof SetScopeSheetVisibleIntent) {
      this.state.showScopeSheet = (intent as SetScopeSheetVisibleIntent).visible;
      this.publish();
      return;
    }
    if (intent instanceof ToggleScopeGroupIntent) {
      this.toggleScopeGroup((intent as ToggleScopeGroupIntent).groupName);
      return;
    }
    if (intent instanceof ToggleScopeSourceIntent) {
      this.toggleScopeSource((intent as ToggleScopeSourceIntent).source);
      return;
    }
    if (intent instanceof SelectAllScopeIntent) {
      this.selectAllScope();
      return;
    }
    if (intent instanceof RemoveScopeItemIntent) {
      this.removeScopeItem((intent as RemoveScopeItemIntent).scopeName);
      return;
    }
    if (intent instanceof AddToShelfIntent) {
      const add: AddToShelfIntent = intent as AddToShelfIntent;
      this.addToShelf(add.book).catch((err: Error) => {
        Logger.error('add to shelf failed: ' + err.message);
      });
      return;
    }
    if (intent instanceof OpenSearchBookIntent) {
      this.onEffect(new OpenBookInfoEffect((intent as OpenSearchBookIntent).book));
      return;
    }
    if (intent instanceof OpenSourceManageIntent) {
      this.onEffect(new OpenSourceManageEffect());
      return;
    }
  }

  // ------------------------------------------------------------ 范围

  private async reloadSources(): Promise<void> {
    try {
      // 上游 observeEnabledGroups：repository.enabledGroups（已启用书源的分组名）
      this.state.enabledGroups = await AppModule.searchRepository.enabledGroups();
      // 上游 observeEnabledSources：repository.enabledSources（BookSourcePart 投影）。
      // 搜索执行要「带规则的整源」：上游由 SearchBooksUseCase 经 BookSearchGateway 取，
      // 本端网关未移植（SearchRepository.ets 文件头 TODO），这里按 url 逐个回取——仍然是同一仓储，不直连 DAO。
      const parts: BookSourcePart[] = await AppModule.searchRepository.enabledSources();
      const enabled: BookSource[] = [];
      for (const part of parts) {
        const source: BookSource | null = await AppModule.searchRepository.getBookSource(part.bookSourceUrl);
        if (source !== null) {
          enabled.push(source);
        }
      }
      enabled.sort((left: BookSource, right: BookSource) => left.customOrder - right.customOrder);
      this.allEnabled = enabled;
      this.state.enabledSources = enabled;
    } catch (err) {
      Logger.error('加载书源失败：' + (err as Error).message);
      this.allEnabled = [];
      this.state.enabledGroups = [];
      this.state.enabledSources = [];
    }
  }

  /** 上游 SearchScope.getBookSourceParts：把范围串解析成书源列表（空范围 = 全部启用） */
  private async scopeSources(): Promise<BookSource[]> {
    const parsed: BookSearchScope = new BookSearchScope(this.scope.raw());
    if (parsed.isAll()) {
      return this.allEnabled.slice();
    }
    const list: BookSource[] = [];
    if (parsed.isSource()) {
      for (const url of parsed.sourceUrls()) {
        const source: BookSource | null = await this.findSource(url);
        if (source !== null) {
          list.push(source);
        }
      }
    } else {
      const keptGroups: string[] = [];
      for (const group of parsed.groupNames()) {
        // 上游 BookSearchScope 的分组判定 = BookSource.hasGroup（按 [,;，；] 切分），不再走 DAO 的 LIKE
        const sources: BookSource[] = [];
        for (const candidate of this.allEnabled) {
          if (candidate.hasGroup(group)) {
            sources.push(candidate);
          }
        }
        if (sources.length > 0) {
          keptGroups.push(group);
          for (const source of sources) {
            list.push(source);
          }
        }
      }
      // 上游：分组被删空后回写范围（旧范围里失效的分组剔除）
      if (keptGroups.length !== parsed.groupNames().length) {
        this.scope.updateGroups(keptGroups);
      }
    }
    if (list.length === 0) {
      // 上游：范围解析不出任何源时退回「全部启用」并把范围置空
      this.scope.update('');
      for (const source of this.allEnabled) {
        list.push(source);
      }
    }
    list.sort((left: BookSource, right: BookSource) => left.customOrder - right.customOrder);
    return list;
  }

  private async findSource(url: string): Promise<BookSource | null> {
    for (const source of this.allEnabled) {
      if (source.bookSourceUrl === url) {
        return source;
      }
    }
    try {
      return await AppModule.searchRepository.getBookSource(url);
    } catch (err) {
      return null;
    }
  }

  /** 把 scope 串与解析结果同步到 state（上游 syncScopeState） */
  private syncScopeState(): void {
    const raw: string = this.scope.raw();
    const parsed: BookSearchScope = new BookSearchScope(raw);
    this.state.scopeRaw = raw;
    this.state.scopeDisplay = this.scope.display(ALL_SOURCE_LABEL);
    this.state.scopeDisplayNames = this.scope.displayNames();
    this.state.isAllScope = parsed.isAll();
    this.state.isSourceScope = parsed.isSource();
    this.state.selectedScopeSourceUrls = parsed.sourceUrls();
  }

  /** 上游 toggleScopeGroup：分组在 -> 移除，不在 -> 加入；按源范围切到按分组时清空源 */
  private toggleScopeGroup(groupName: string): void {
    const parsed: BookSearchScope = new BookSearchScope(this.scope.raw());
    const groups: string[] = [];
    let existed: boolean = false;
    for (const name of parsed.groupNames()) {
      if (name === groupName) {
        existed = true;
        continue;
      }
      groups.push(name);
    }
    if (!existed) {
      groups.push(groupName);
    }
    this.scope.updateGroups(groups);
    this.syncScopeState();
    this.publish();
  }

  /** 上游 toggleScopeSource：按源多选（与分组范围互斥，上游切源时清空分组） */
  private toggleScopeSource(source: BookSource): void {
    const parsed: BookSearchScope = new BookSearchScope(this.scope.raw());
    const items: ScopeSourceItem[] = [];
    let existed: boolean = false;
    for (const item of parsed.sourceItems()) {
      if (item.url === source.bookSourceUrl) {
        existed = true;
        continue;
      }
      items.push(item);
    }
    if (!existed) {
      items.push(new ScopeSourceItem(source.bookSourceName.replace(/:/g, '').replace(/,/g, ''),
        source.bookSourceUrl));
    }
    this.scope.update(BookSearchScope.encodeSources(items));
    this.syncScopeState();
    this.publish();
  }

  private selectAllScope(): void {
    this.scope.update('');
    this.syncScopeState();
    this.publish();
  }

  private removeScopeItem(scopeName: string): void {
    this.scope.remove(scopeName);
    this.syncScopeState();
    this.publish();
  }

  // ------------------------------------------------------------ 查询

  /** 上游 updateQuery：搜索中改词会先停搜索（manualStop=false） */
  private updateQuery(query: string, showSuggestions: boolean): void {
    const sameQuery: boolean = this.state.query === query;
    const sameFlag: boolean = this.state.showSuggestions === showSuggestions;
    if (sameQuery && sameFlag) {
      return;
    }
    if (showSuggestions && this.state.isSearching && !sameQuery) {
      this.stopSearch(false);
    }
    this.state.query = query;
    this.state.showSuggestions = showSuggestions;
    this.state.emptyScopeAction = null;
    this.publish();
  }

  /** 上游 submitSearch(keyOverride) */
  private async submitSearch(keyOverride: string): Promise<void> {
    const keyword: string = keyOverride.trim();
    if (keyword.length === 0) {
      return;
    }
    this.updateQuery(keyword, false);
    // 先让旧搜索失效，再清结果（上游注释：否则旧 Progress 会把书塞回来）
    this.token = this.token + 1;
    this.currentPage = 1;
    this.resultMap.clear();
    this.bookUrlIndex.clear();
    this.state.committedQuery = keyword;
    this.state.results = [];
    this.state.sections = [];
    this.state.isManualStop = false;
    this.state.hasMore = true;
    this.state.processedSources = 0;
    this.state.totalSources = 0;
    this.state.succeededSources = 0;
    this.state.failures = [];
    this.state.emptyScopeAction = null;
    await this.saveHistory(keyword);
    await this.startSearch(keyword, 1);
  }

  /** 上游 loadMore */
  private async loadMore(): Promise<void> {
    if (this.state.isSearching) {
      return;
    }
    if (this.state.committedQuery.trim().length === 0) {
      return;
    }
    if (!this.state.hasMore) {
      return;
    }
    if (this.currentPage >= MAX_SEARCH_PAGE) {
      this.state.hasMore = false;
      this.publish();
      return;
    }
    this.currentPage = this.currentPage + 1;
    this.state.isManualStop = false;
    this.state.showSuggestions = false;
    await this.startSearch(this.state.committedQuery, this.currentPage);
  }

  /** 上游 startSearch：一次性把当前范围的源全部发出去，逐源 publish */
  private async startSearch(keyword: string, page: number): Promise<void> {
    const sources: BookSource[] = await this.scopeSources();
    this.token = this.token + 1;
    const token: number = this.token;
    this.syncScopeState();
    if (sources.length === 0) {
      this.state.isSearching = false;
      this.state.hasMore = false;
      this.publish();
      this.onEffect(new ShowMessageEffect('没有可用的书源，请先在「书源管理」启用至少一个书源'));
      return;
    }
    this.countBeforePage = this.resultMap.size;
    this.state.isSearching = true;
    this.state.processedSources = 0;
    this.state.totalSources = sources.length;
    this.state.succeededSources = 0;
    this.publish();

    const tasks: Promise<SourceOutcome>[] = [];
    for (const source of sources) {
      tasks.push(this.searchOne(source, keyword, page, token));
    }
    const settled: PromiseSettledResult<SourceOutcome>[] = await Promise.allSettled(tasks);
    if (token !== this.token) {
      return;
    }
    let fulfilled: number = 0;
    for (const result of settled) {
      if (result.status === 'fulfilled') {
        fulfilled = fulfilled + 1;
      }
    }
    this.finishSearch(token, fulfilled);
  }

  /** 单源搜索：异常折成 SourceOutcome.message，保证 allSettled 不会 reject */
  private async searchOne(source: BookSource, keyword: string, page: number,
    token: number): Promise<SourceOutcome> {
    const outcome = new SourceOutcome();
    outcome.sourceUrl = source.bookSourceUrl;
    outcome.sourceName = BookSearchModel.sourceLabel(source);
    try {
      outcome.books = await this.scheduler.search(source, keyword, page);
    } catch (err) {
      outcome.message = BookSearchModel.failureText(err);
      Logger.warn('source search failed [' + outcome.sourceName + ']: ' + outcome.message);
    }
    if (token !== this.token) {
      return outcome;
    }
    this.state.processedSources = this.state.processedSources + 1;
    if (outcome.success()) {
      this.state.succeededSources = this.state.succeededSources + 1;
      mergeSearchResults(this.resultMap, this.bookUrlIndex, outcome.books,
        (url: string) => BookSearchModel.sourceNameOf(url, this.allEnabled));
    } else {
      const failures: SourceFailure[] = this.state.failures.slice();
      failures.push(new SourceFailure(outcome.sourceUrl, outcome.sourceName, outcome.message));
      this.state.failures = failures;
    }
    this.publish();
    return outcome;
  }

  /** 上游 SearchRunEvent.Finished：算 hasMore / 空范围提示 */
  private finishSearch(token: number, fulfilled: number): void {
    if (token !== this.token) {
      return;
    }
    const hasNewPageResults: boolean = this.resultMap.size > this.countBeforePage;
    const emptyAction: SearchEmptyScopeAction | null =
      this.resultMap.size === 0 && fulfilled === 0 && !this.state.isAllScope
        ? new SearchEmptyScopeAction(this.state.scopeDisplay, this.state.matchMode)
        : null;
    this.state.isSearching = false;
    this.state.hasMore = hasNewPageResults;
    this.state.emptyScopeAction = emptyAction;
    this.publish();
  }

  /** 上游 stopSearch(manualStop) */
  private stopSearch(manualStop: boolean): void {
    this.token = this.token + 1;
    this.state.isSearching = false;
    this.state.isManualStop = manualStop || this.state.isManualStop;
    this.publish();
  }

  /** 上游 clearSearchResults */
  private clearSearchResults(): void {
    this.stopSearch(true);
    this.resultMap.clear();
    this.bookUrlIndex.clear();
    this.currentPage = 0;
    this.state.query = '';
    this.state.committedQuery = '';
    this.state.results = [];
    this.state.sections = [];
    this.state.processedSources = 0;
    this.state.totalSources = 0;
    this.state.succeededSources = 0;
    this.state.failures = [];
    this.state.isManualStop = false;
    this.state.hasMore = true;
    this.state.showSuggestions = true;
    this.state.emptyScopeAction = null;
    this.publish();
  }

  // ------------------------------------------------------------ 历史 / 书架

  private async reloadHistory(): Promise<void> {
    this.state.history = await this.history.all();
  }

  private async saveHistory(keyword: string): Promise<void> {
    this.state.history = await this.history.save(keyword);
  }

  private deleteHistory(item: SearchKeyword): void {
    this.history.remove(item).then((list: SearchKeyword[]) => {
      this.state.history = list;
      this.publish();
    }).catch((err: Error) => {
      Logger.warn('删除搜索历史失败：' + err.message);
    });
  }

  private confirmClearHistory(): void {
    this.history.clear().then(() => {
      this.state.history = [];
      this.state.showClearHistoryDialog = false;
      this.publish();
    }).catch((err: Error) => {
      Logger.warn('清空搜索历史失败：' + err.message);
    });
  }

  /** 书架快照：bookUrl 集合 + 书名作者集合（上游 observeBookshelf + resolveBookShelfState） */
  private async reloadBookshelf(): Promise<void> {
    try {
      // 上游 observeBookshelf：repository.bookshelfKeys（flowBookShelf 过滤 notShelf → BookShelfKey(name, author, url)）
      const keys: Set<BookShelfKey> = await AppModule.searchRepository.bookshelfKeys();
      const urls: Map<string, boolean> = new Map<string, boolean>();
      const nameAuthors: Map<string, boolean> = new Map<string, boolean>();
      keys.forEach((key: BookShelfKey) => {
        if (key.url !== null) {
          urls.set(key.url, true);
        }
        nameAuthors.set(key.name.trim().toLowerCase() + '\u0000'
          + key.author.trim().toLowerCase(), true);
      });
      this.state.shelfUrls = urls;
      this.state.shelfNameAuthors = nameAuthors;
    } catch (err) {
      Logger.warn('读取书架失败（书架态按未加入处理）：' + (err as Error).message);
    }
  }

  /**
   * 加书架：上游 onAddToShelf -> BookshelfConflictController（含共存/迁移），本批只做「查重 + 插入」。
   * 字段口径与 1.0 时代 SourceSearchView.addToShelf 一致（已真机验证过）。
   */
  private async addToShelf(book: SearchBook): Promise<void> {
    const bookUrl: string = book.bookUrl.trim();
    if (bookUrl.length === 0) {
      this.onEffect(new ShowMessageEffect('书籍地址为空，无法加入书架'));
      return;
    }
    const existing: Book | null = await AppModule.books.getBook(bookUrl);
    if (existing !== null) {
      this.onEffect(new ShowMessageEffect('《' + existing.name + '》已在书架'));
      return;
    }
    const source: BookSource | null = await this.findSource(book.origin);
    const entity = new Book();
    entity.bookUrl = bookUrl;
    entity.tocUrl = bookUrl;
    entity.origin = book.origin;
    entity.originName = book.originName.length > 0
      ? book.originName : BookSearchModel.sourceNameOf(book.origin, this.allEnabled);
    entity.name = book.name.trim().length > 0 ? book.name.trim() : '未命名书籍';
    entity.author = book.author.trim();
    entity.kind = BookSearchModel.emptyToNull(book.kind);
    entity.intro = BookSearchModel.emptyToNull(book.intro);
    entity.listIntro = entity.intro;
    entity.coverUrl = BookSearchModel.emptyToNull(book.coverUrl);
    entity.wordCount = BookSearchModel.emptyToNull(book.wordCount);
    entity.latestChapterTitle = BookSearchModel.emptyToNull(book.lastChapter);
    entity.originOrder = source === null ? 0 : source.customOrder;
    entity.type = BookSearchModel.bookTypeOf(source === null ? 0 : source.bookSourceType);
    entity.canUpdate = true;
    entity.addTime = Date.now();
    entity.lastCheckTime = Date.now();
    entity.group = 0;
    await AppModule.books.insert(entity);
    Logger.info('add online book to shelf: ' + entity.bookUrl + ' <- ' + entity.origin);
    await this.reloadBookshelf();
    this.publish();
    this.onBookAdded(entity.name);
    this.onEffect(new ShowMessageEffect('《' + entity.name + '》已加入书架'));
  }

  // ------------------------------------------------------------ 输出

  /** 结果 -> 排序 -> 书架态 -> 按源分组，并通知 UI */
  private publish(): void {
    const items: SearchResultItemUi[] = [];
    for (const item of this.resultMap.values()) {
      items.push(item);
    }
    const sorted: SearchResultItemUi[] = sortedWithSearchPriority(items,
      this.state.committedQuery, this.state.matchMode);
    withShelfState(sorted, this.state.shelfUrls, this.state.shelfNameAuthors);
    this.state.results = sorted;
    this.state.sections = groupBySource(sorted, UNKNOWN_SOURCE_LABEL);
    this.onStateChanged();
  }

  /** 上游 SearchBook 的 kind/intro 上限（SearchBook.init 截断） */
  static sourceLabel(source: BookSource): string {
    const name: string = source.bookSourceName.trim();
    if (name.length > 0) {
      return name;
    }
    const url: string = source.bookSourceUrl.trim();
    return url.length > 0 ? url : '未命名书源';
  }

  static sourceNameOf(origin: string, sources: BookSource[]): string {
    for (const source of sources) {
      if (source.bookSourceUrl === origin) {
        return BookSearchModel.sourceLabel(source);
      }
    }
    return origin.length > 0 ? origin : UNKNOWN_SOURCE_LABEL;
  }

  /** 上游 failureText：规则不支持的源给可读原因，其余截断展示 */
  static failureText(thrown: Object): string {
    if (thrown instanceof UnsupportedRuleModeException) {
      const error: UnsupportedRuleModeException = thrown as UnsupportedRuleModeException;
      return error.mode === 'XPath' ? '该源使用 XPath 规则，当前版本不支持'
        : '该源使用 JS 规则，当前版本不支持';
    }
    if (thrown instanceof Error) {
      const error: Error = thrown as Error;
      const message: string = error.message.length > 0 ? error.message : error.name;
      return message.length > MAX_ERROR_TEXT
        ? message.substring(0, MAX_ERROR_TEXT) + '…' : message;
    }
    return '未知错误';
  }

  /** 上游 SourceBookType -> BookType 映射（与 1.0 时代 SourceSearchView.bookTypeOf 一致） */
  static bookTypeOf(sourceType: number): number {
    if (sourceType === 1) {
      return BookType.audio;
    }
    if (sourceType === 2) {
      return BookType.image;
    }
    if (sourceType === 3) {
      return BookType.text | BookType.webFile;
    }
    if (sourceType === 4) {
      return BookType.video;
    }
    return BookType.text;
  }

  static emptyToNull(text: string): string | null {
    const trimmed: string = text.trim();
    return trimmed.length > 0 ? trimmed : null;
  }
}
