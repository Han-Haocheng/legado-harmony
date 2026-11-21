/**
 * 搜索页契约：上游 `ui/book/search/SearchContract.kt`（173 行）的本批子集。
 *
 * 保留（本批实现）：query/committedQuery/results/history/scope 状态、isSearching/进度、
 * hasMore/isManualStop、showScopeSheet/showClearHistoryDialog、失败源列表、加书架后的书架态。
 * 本批不实现（上游字段保留在注释里，避免后来者以为漏读）：
 *  - contentQuality（内容质量抽样检测，上游 ContentQualityUiState 一整套 sheet + 管线）；
 *  - bookshelfConflict（加书架冲突的「共存 / 迁移」两个 use case）；
 *  - expandedSource*（按源「查看全部」的第二分页弹层，需要 ExploreUseCase，本端调度器暂无对应）；
 *  - showSuggestions / bookshelfHints（搜索建议来自书架书名，属于书架域）。
 *
 * ArkTS 没有 sealed interface / data class：意图与副作用都用「基类 + kind + 子类」表达，
 * 分发用 instanceof（项目里的既有写法，见 ui/main/MainDestination.ets）。
 */
import { BookSource } from '../../../data/entities/BookSource';
import { SearchKeyword } from '../../../data/entities/SearchKeyword';
import { SearchBook } from '../../../service/source/schedule/SourceScheduler';

/** 上游 MatchMode（DEFAULT 全量 / EXACT 精确）：本批只实现 DEFAULT 的排序与停止语义 */
export class MatchMode {
  static readonly DEFAULT: number = 0;
  static readonly EXACT: number = 1;

  static of(value: number): number {
    return value === MatchMode.EXACT ? MatchMode.EXACT : MatchMode.DEFAULT;
  }
}

/** 上游 BookShelfState 的本批子集：不在书架 / 已在书架（按 bookUrl）/ 书架有同名同作者 */
export class ShelfState {
  static readonly NOT_IN_SHELF: number = 0;
  static readonly IN_SHELF: number = 1;
  static readonly SAME_NAME_AUTHOR: number = 2;
}

/** 上游 SearchResultItemUi */
export class SearchResultItemUi {
  book: SearchBook;
  /** 命中该书的书源主键（上游 SearchBook.origins）；同书多源合并后长度 > 1 */
  origins: string[];
  /** 与 origins 对齐的书源名，用于「3 个源」这类展示 */
  originNames: string[];
  shelfState: number;

  constructor(book: SearchBook, origins: string[], originNames: string[],
    shelfState: number = ShelfState.NOT_IN_SHELF) {
    this.book = book;
    this.origins = origins;
    this.originNames = originNames;
    this.shelfState = shelfState;
  }
}

/** 结果分组：上游 SearchScreen 按 book.origin 分组渲染 SearchSourceSection */
export class SourceSectionUi {
  readonly origin: string;
  readonly sourceName: string;
  items: SearchResultItemUi[];

  constructor(origin: string, sourceName: string, items: SearchResultItemUi[]) {
    this.origin = origin;
    this.sourceName = sourceName;
    this.items = items;
  }
}

/** 失败源（上游把失败折成 event/日志，没有状态字段；这里显式列出来，供「N 个源失败」折叠面板） */
export class SourceFailure {
  readonly sourceUrl: string;
  readonly sourceName: string;
  readonly message: string;

  constructor(sourceUrl: string, sourceName: string, message: string) {
    this.sourceUrl = sourceUrl;
    this.sourceName = sourceName;
    this.message = message;
  }
}

/** 上游 SearchEmptyScopeAction：命中的源为空且不是「全部范围」时，提示切回全部 */
export class SearchEmptyScopeAction {
  readonly scopeDisplay: string;
  readonly wasMatchMode: number;

  constructor(scopeDisplay: string, wasMatchMode: number) {
    this.scopeDisplay = scopeDisplay;
    this.wasMatchMode = wasMatchMode;
  }
}

/** 上游 SearchUiState 的本批子集 */
export class SearchUiState {
  query: string = '';
  committedQuery: string = '';
  results: SearchResultItemUi[] = [];
  /** 结果按源分组后的视图（由 results 派生，UI 直接渲染） */
  sections: SourceSectionUi[] = [];
  history: SearchKeyword[] = [];
  enabledGroups: string[] = [];
  enabledSources: BookSource[] = [];
  scopeRaw: string = '';
  scopeDisplay: string = '';
  scopeDisplayNames: string[] = [];
  selectedScopeSourceUrls: string[] = [];
  isAllScope: boolean = true;
  isSourceScope: boolean = false;
  matchMode: number = MatchMode.DEFAULT;
  isSearching: boolean = false;
  isManualStop: boolean = false;
  hasMore: boolean = true;
  processedSources: number = 0;
  totalSources: number = 0;
  succeededSources: number = 0;
  failures: SourceFailure[] = [];
  showScopeSheet: boolean = false;
  showClearHistoryDialog: boolean = false;
  showSuggestions: boolean = true;
  emptyScopeAction: SearchEmptyScopeAction | null = null;
  /** 搜索发起前已覆盖的书架集合（bookUrl -> true），用于算 shelfState */
  shelfUrls: Map<string, boolean> = new Map<string, boolean>();
  /** 书架里已有的「书名+作者」集合（小写拼装），用于 SAME_NAME_AUTHOR 判定 */
  shelfNameAuthors: Map<string, boolean> = new Map<string, boolean>();

  /** 结果总条数（上游没有该字段，UI 要显示「N 本」，从 results 派生） */
  resultCount(): number {
    return this.results.length;
  }

  /** 一次搜索是否有任何结果（上游 searchResultBooks.isEmpty()） */
  isEmpty(): boolean {
    return this.results.length === 0;
  }
}

/** 上游 SearchIntent：只保留本批实现的意图 */
export abstract class SearchIntent {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

/** 上游 Initialize(key, scopeRaw)：进页面时恢复关键字与范围 */
export class InitializeIntent extends SearchIntent {
  readonly key: string;
  readonly scopeRaw: string;

  constructor(key: string, scopeRaw: string) {
    super('initialize');
    this.key = key;
    this.scopeRaw = scopeRaw;
  }
}

/** 上游 UpdateQuery(query, showSuggestions) */
export class UpdateQueryIntent extends SearchIntent {
  readonly query: string;
  readonly showSuggestions: boolean;

  constructor(query: string, showSuggestions: boolean = true) {
    super('updateQuery');
    this.query = query;
    this.showSuggestions = showSuggestions;
  }
}

/** 上游 SubmitSearch */
export class SubmitSearchIntent extends SearchIntent {
  constructor() {
    super('submitSearch');
  }
}

/** 上游 LoadMore */
export class LoadMoreIntent extends SearchIntent {
  constructor() {
    super('loadMore');
  }
}

/** 上游 StopSearch */
export class StopSearchIntent extends SearchIntent {
  constructor() {
    super('stopSearch');
  }
}

/** 上游 ClearSearchResults */
export class ClearSearchResultsIntent extends SearchIntent {
  constructor() {
    super('clearSearchResults');
  }
}

/** 上游 UseHistoryKeyword(keyword) */
export class UseHistoryKeywordIntent extends SearchIntent {
  readonly keyword: string;

  constructor(keyword: string) {
    super('useHistoryKeyword');
    this.keyword = keyword;
  }
}

/** 上游 DeleteHistory(item) */
export class DeleteHistoryIntent extends SearchIntent {
  readonly item: SearchKeyword;

  constructor(item: SearchKeyword) {
    super('deleteHistory');
    this.item = item;
  }
}

/** 上游 SetClearHistoryDialogVisible(visible) */
export class SetClearHistoryDialogVisibleIntent extends SearchIntent {
  readonly visible: boolean;

  constructor(visible: boolean) {
    super('setClearHistoryDialogVisible');
    this.visible = visible;
  }
}

/** 上游 ConfirmClearHistory */
export class ConfirmClearHistoryIntent extends SearchIntent {
  constructor() {
    super('confirmClearHistory');
  }
}

/** 上游 SetScopeSheetVisible(visible) */
export class SetScopeSheetVisibleIntent extends SearchIntent {
  readonly visible: boolean;

  constructor(visible: boolean) {
    super('setScopeSheetVisible');
    this.visible = visible;
  }
}

/** 上游 ToggleScopeGroup(groupName) */
export class ToggleScopeGroupIntent extends SearchIntent {
  readonly groupName: string;

  constructor(groupName: string) {
    super('toggleScopeGroup');
    this.groupName = groupName;
  }
}

/** 上游 ToggleScopeSource(source) */
export class ToggleScopeSourceIntent extends SearchIntent {
  readonly source: BookSource;

  constructor(source: BookSource) {
    super('toggleScopeSource');
    this.source = source;
  }
}

/** 上游 SelectAllScope */
export class SelectAllScopeIntent extends SearchIntent {
  constructor() {
    super('selectAllScope');
  }
}

/** 上游 RemoveScopeItem(scopeName) */
export class RemoveScopeItemIntent extends SearchIntent {
  readonly scopeName: string;

  constructor(scopeName: string) {
    super('removeScopeItem');
    this.scopeName = scopeName;
  }
}

/** 上游 AddToShelf(book) */
export class AddToShelfIntent extends SearchIntent {
  readonly book: SearchBook;
  readonly origins: string[];
  readonly originNames: string[];

  constructor(book: SearchBook, origins: string[], originNames: string[]) {
    super('addToShelf');
    this.book = book;
    this.origins = origins;
    this.originNames = originNames;
  }
}

/** 上游 OpenSearchBook(book, sharedCoverKey)：交给宿主打开详情 */
export class OpenSearchBookIntent extends SearchIntent {
  readonly book: SearchBook;

  constructor(book: SearchBook) {
    super('openSearchBook');
    this.book = book;
  }
}

/** 上游 OpenSourceManage */
export class OpenSourceManageIntent extends SearchIntent {
  constructor() {
    super('openSourceManage');
  }
}

/** 上游 SearchEffect */
export abstract class SearchEffect {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

/** 上游 SearchEffect.ShowMessage */
export class ShowMessageEffect extends SearchEffect {
  readonly message: string;

  constructor(message: string) {
    super('showMessage');
    this.message = message;
  }
}

/** 上游 SearchEffect.OpenBookInfo */
export class OpenBookInfoEffect extends SearchEffect {
  readonly book: SearchBook;

  constructor(book: SearchBook) {
    super('openBookInfo');
    this.book = book;
  }
}

/** 上游 SearchEffect.OpenSourceManage */
export class OpenSourceManageEffect extends SearchEffect {
  constructor() {
    super('openSourceManage');
  }
}
/**
 * 状态快照：ArkUI 的 @Prop/@State 只有换对象引用才刷新，且 @Prop 深拷贝会丢类原型，
 * 所以宿主每次拿到模型改动后用它生成一份「纯数据副本」（数组全部新建，Map 共享只读）。
 */
export function snapshotState(source: SearchUiState): SearchUiState {
  const copy = new SearchUiState();
  copy.query = source.query;
  copy.committedQuery = source.committedQuery;
  copy.results = source.results.slice();
  copy.sections = source.sections.slice();
  copy.history = source.history.slice();
  copy.enabledGroups = source.enabledGroups.slice();
  copy.enabledSources = source.enabledSources.slice();
  copy.scopeRaw = source.scopeRaw;
  copy.scopeDisplay = source.scopeDisplay;
  copy.scopeDisplayNames = source.scopeDisplayNames.slice();
  copy.selectedScopeSourceUrls = source.selectedScopeSourceUrls.slice();
  copy.isAllScope = source.isAllScope;
  copy.isSourceScope = source.isSourceScope;
  copy.matchMode = source.matchMode;
  copy.isSearching = source.isSearching;
  copy.isManualStop = source.isManualStop;
  copy.hasMore = source.hasMore;
  copy.processedSources = source.processedSources;
  copy.totalSources = source.totalSources;
  copy.succeededSources = source.succeededSources;
  copy.failures = source.failures.slice();
  copy.showScopeSheet = source.showScopeSheet;
  copy.showClearHistoryDialog = source.showClearHistoryDialog;
  copy.showSuggestions = source.showSuggestions;
  copy.emptyScopeAction = source.emptyScopeAction;
  copy.shelfUrls = source.shelfUrls;
  copy.shelfNameAuthors = source.shelfNameAuthors;
  return copy;
}
