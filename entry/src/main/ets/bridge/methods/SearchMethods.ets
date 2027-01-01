/*
 * methods/SearchMethods.ets —— 搜索 4 点（issue #571 批 1a，a 类纯投影）+ 批 4a 2 点（search.book.run / searchContent.run）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md`）：
 * | 方法 | 入参 | 出参 | canonical | 依据 |
 * |---|---|---|---|---|
 * | `search.history.list` | `limit?,cursor?` | `{items:[{word,usage,lastUseTime}],total,nextCursor}` | `AppModule.searchRepository.searchHistory('')`（同 SearchHistoryStore.all；flowByTime，按 lastUseTime 倒序） | doc §搜索 + GlobalSearchScreen.ets:137/:204 |
 * | `search.scope.groups` | `limit?,cursor?` | `{items:[{name}],total,nextCursor}` | `AppModule.searchRepository.enabledGroups()` | doc §搜索 + BookSearchModel.ets:217（勾选态=已启用分组） |
 * | `search.scope.sources` | `limit?,cursor?` | `{items:[{sourceUrl,name,group,enabled,customOrder,hasLoginUrl}],total,nextCursor}` | `AppModule.searchRepository.enabledSources()` | doc §搜索 + BookSearchModel.ets:221-224 |
 * | `searchContent.history.list` | `bookUrl?:string, limit?,cursor?` | `{items:[{id,bookName,bookAuthor,query,time}],total,nextCursor}` | `AppModule.searchContentHistory`（getAll / getByBook） | doc §搜索 + SearchContentScreen.ets:104-105/:150 |
 *
 * 纯投影：只读既有 DAO/仓储，不写任何数据；列表类一律 `{items,total,nextCursor}`（见 ../BusPage.ets）。
 * `searchContent.history.list` 带 bookUrl 时查 `AppModule.book.getBook` 再走 `searchContentHistory.getByBook(name,author)`，书不存在给空表（同 SearchContentScreen reloadHistory）。
 *
 * ===== 批 3c 写路径 4 点（issue #571 c 类；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | 上游依据（文件:行） | canonical |
 * |---|---|---|---|---|
 * | `search.history.save` | `word:string` | `{items:[SearchKeyword],total,nextCursor}` | `data/repository/SearchRepository.kt:76-85`（saveSearchKeyword：trim，命中则 usage+1 且 lastUseTime=now，否则 insert usage=1）+ `data/dao/SearchKeywordDao.kt:23-30` + `ui/book/search/SearchViewModel.kt:615-617`（SubmitSearch → saveSearchKeyword）；doc 依据 `GlobalSearchScreen.ets:204`（historyStore.save） | `AppModule.searchRepository.saveSearchKeyword(word)` + `searchHistory('')`（`data/repository/SearchRepository.ets:115-131` / `:106-112`；同 SearchHistoryStore.save 的落库面，不复制 UI 的 30 条截断/内存回退） |
 * | `search.history.delete` | `word:string` | `{items:[SearchKeyword],total,nextCursor}` | `data/repository/SearchRepository.kt:87-90`（deleteSearchKeyword(item) → dao.delete）+ `data/dao/SearchKeywordDao.kt:32-33`（@Delete 按主键 word）+ `ui/book/search/SearchViewModel.kt:246-248`（DeleteHistory）；doc 依据 `GlobalSearchScreen.ets:295`（deleteHistory） | `AppModule.searchRepository.deleteSearchKeyword(item)`（`SearchKeyword{word}`）+ `searchHistory('')`（`data/repository/SearchRepository.ets:134-136` / `:106-112`） |
 * | `searchContent.history.save` | `bookUrl:string, keyword:string` | `SearchContentHistory` | `data/repository/SearchContentRepository.kt:47-52`（saveHistory：同（书,作者,查询）取旧行覆盖 time，否则新建；insert）+ `data/dao/SearchContentHistoryDao.kt:19-20` + `ui/book/searchContent/SearchContentViewModel.kt:227-229`（recordHistory → saveHistory）；doc 依据 `SearchContentScreen.ets:150-154`（get→insert） | `AppModule.book.getBook(bookUrl)` → `AppModule.searchContentHistory.get(name,author,keyword)` → `insert`（`data/SearchContentHistoryDaoImpl.ets:61-70` / `:45-47`；同 `SearchContentScreen.ets:147-155`） |
 * | `searchContent.history.delete` | `id?:int, bookUrl?:string, all?:bool` | `{removed}` | `data/repository/SearchContentRepository.kt:54`（deleteHistory(id)）+ `:56-62`（clearHistory：仅本书→deleteByBook，否则 deleteAll）+ `data/dao/SearchContentHistoryDao.kt:22-29` + `ui/book/searchContent/SearchContentViewModel.kt:141-147`；doc 依据 `SearchContentScreen.ets:185-205` | `AppModule.searchContentHistory.delete(id)` / `deleteByBook(name,author)` / `deleteAll()`（`data/SearchContentHistoryDaoImpl.ets:49-59`）；`removed` 为删除前行数（id 0/1，bookUrl/全部为匹配行数） |
 *
 * 批 3c 口径：`search.history.save/delete` 按 `search.history.list` 同一分页信封返回写入/删除后的历史列表（`limit?/cursor?` 为同一 BusPage 分页）；
 * `word`/`keyword` 去空白后必须非空（同上游 trim 后空串不落库）；`searchContent.history.save` 按上游 saveHistory 以（book.name, book.author）定位并覆盖 time，
 * 书不存在 fail-closed 抛错；`searchContent.history.delete` 选择器优先级 `all:true` > `id` > `bookUrl`（至少给一项），`bookUrl` 找不到书 fail-closed 抛错不删任何行。
 * 缺口：`SearchContentHistoryDaoImpl.insert` 把新建行 id=0 原样写入自增主键列（上游 Room autoGenerate 会发号），返回行 id 同本地屏幕；见 PR 缺口。
 *
 * ===== 批 4a 2 点（issue #571 流式 run；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `search.book.run` | `keyword:string, page?:int, scope?:string[]`（scope = 源 URL 或分组名数组；省略/空 = 全部启用源） | RPC 快返 `{runId}`；事件 `search.progress` 逐源一条 + 整 run 终帧 | `SourceScheduler.search(source, keyword, page)` 逐源（同 `ui/book/search/BookSearchModel.ets:432-488` 的 startSearch/searchOne 每源完成即发布）+ `BookSearchScope`（`domain/model/BookSearchScope.ets` encode/parse）+ `AppModule.searchRepository.enabledSources/enabledGroups/getBookSource` 解析范围 | `ui/book/search/SearchViewModel.kt` submitSearch/loadMore → `domain/usecase/SearchBooksUseCase.kt:1-398`（逐源 emit Progress）+ `service/source/schedule/SourceScheduler.ets:144`（`SourceScheduler.search`）；doc 依据 `BookSearchModel.ets:15/:475` |
 * | `searchContent.run` | `bookUrl:string, keyword:string` | 单次 RPC 返回最终数组 `[{chapterIndex,chapterTitle,resultText,queryIndexInChapter}]`（非流式） | `AppModule.book.getBook(bookUrl)` → `AppModule.chapters.getChapterList(bookUrl)` → `BookSearchService.search(book, chapters, keyword)`（同 `ui/book/searchContent/SearchContentScreen.ets:116-135` 的 submit 主路径） | `ui/book/searchContent/SearchContentViewModel.kt` SubmitSearch → `data/repository/SearchContentRepository.kt` search；doc 依据 `SearchContentScreen.ets:44`（`service/BookSearchService`） |
 *
 * 批 4a 口径：
 *   - `search.book.run` 是真正的异步 run：RPC 先回 `{runId}`，随后按源并发（同 `BookSearchModel.startSearch` 的 `Promise.allSettled`）逐源 `SourceScheduler.search`；
 *     每源完成即推一帧 `search.progress`（frame.done=false、frame.error=null；payload `{runId, keyword, page, sourceUrl, sourceName, processedSources, totalSources, done:true, error, books}`，
 *     payload.done 恒 true 表示「单源完成」，payload.error 为该源失败原因或 null，books 为 `SourceScheduler.SearchBook` 全字段投影）。
 *     全部源结束发终帧（frame.done=true；payload `{runId, keyword, page, totalSources, processedSources, succeededSources, failedSources, error}`）；
 *     全部源失败 / 没有可用书源 / run 内部抛错时 frame.error 填可读串，其余为 null。多 run 并发以 payload.runId 区分；本批不提供取消（登记缺口，另卡）。
 *   - `scope` 映射到内部 `BookSearchScope`：省略或空数组 → 空 raw（全部启用源）；每个元素去空白后：
 *     命中已启用书源 URL → 按源；形如 URL（含 `://`）→ 按源（未知 URL 解析为空后回落全部启用，同 `SearchRepositoryImpl.getBookSourceParts`）；否则按分组名（`BookSource.hasGroup`）。
 *     源与分组不能混用（BookSearchScope 只能表达其一，混用抛错走 err 信封）；解析不出任何源时回落全部启用源（同 `BookSearchModel.scopeSources` / `getBookSourceParts` 既有语义）。
 *   - `keyword` 去空白非空；`page` 缺省 1、必须为正整数；本方法不写搜索历史（历史由 `search.history.save` 管，同 Batch 3c 已有入口）。
 *   - `searchContent.run` 不做流式：现有 `BookSearchService.search` 管线静态单飞（逐章 await、上限 80 条），一次 RPC 返回最终数组，字段沿用 `SearchHit`；
 *     `keyword` 去空白非空、书不存在 fail-closed；不写搜索历史（同屏幕由 UI 调 saveHistory，Flutter 侧可走 `searchContent.history.save`）。
 *
 * ===== 批 4b 写路径 1 点（issue #571）=====
 * | 方法 | 入参 | 出参 | canonical / 上游依据 |
 * |---|---|---|---|
 * | `search.book.addShelf` | `book:object`（SearchBook 投影：10 字段同 `search.progress.books`；`lastChapter` 缺失时回落 `latestChapterTitle` 兼容 `explore.books` 20 字段实体投影） | `object(bookUrl,added,status)`（status=added/exists） | `BookShelfAdd.add(book)`（`service/BookShelfAdd.ets`，与 `ui/book/search/BookSearchModel.ets#addToShelf` 共用同一 canonical：查重 `books.getBook` → 整实体构造 → `books.insert`）；上游 `ui/book/search/SearchViewModel.kt` onAddToShelf（本端只做查重+插入，同原注释）；doc 依据 `BookSearchModel.ets:602/:628` |
 *
 * 批 4b 口径：`book` 非 Map → `BUS_BAD_REQUEST`；`book.bookUrl` 缺失/非字符串/去空白为空、其它字段类型不符 → err 信封（fail-closed，不补脏数据）。
 * 已在书架不报错：返回 `added:false, status:'exists'`（不新增行）；新增成功返回 `added:true, status:'added'` + 落库行 bookUrl。
 */
import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookSource } from '../../data/entities/BookSource';
import { BookSourcePart } from '../../data/entities/BookSourcePart';
import { SearchKeyword } from '../../data/entities/SearchKeyword';
import { SearchContentHistory } from '../../data/entities/SearchContentHistory';
import { BookSearchScope, ScopeSourceItem } from '../../domain/model/BookSearchScope';
import { SearchBook, SourceScheduler } from '../../service/source/schedule/SourceScheduler';
import { BookSearchService, SearchHit } from '../../service/BookSearchService';
import { BookShelfAdd, BookShelfAddResult } from '../../service/BookShelfAdd';
import { asBusMap, BusMap, BusHandler, BusMethodSpec, BusOkFn, BusErrorFn, arktsCodeOf, errorMessageOf, paramBool, paramInt, paramString, paramStringArray } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';
import { BusSubscriptions, SEARCH_PROGRESS_TOPIC } from '../BusSubscriptions';

function keywordRow(item: SearchKeyword): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('word', item.word);
  row.set('usage', item.usage);
  row.set('lastUseTime', item.lastUseTime);
  return row;
}

function scopeSourceRow(part: BookSourcePart): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('sourceUrl', part.bookSourceUrl);
  row.set('name', part.bookSourceName);
  row.set('group', part.bookSourceGroup);
  row.set('enabled', part.enabled);
  row.set('customOrder', part.customOrder);
  row.set('hasLoginUrl', part.hasLoginUrl);
  return row;
}

function contentHistoryRow(item: SearchContentHistory): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', item.id);
  row.set('bookName', item.bookName);
  row.set('bookAuthor', item.bookAuthor);
  row.set('query', item.query);
  row.set('time', item.time);
  return row;
}

async function searchHistoryPage(params: BusMap): Promise<BusMap> {
  const words: SearchKeyword[] = await AppModule.searchRepository.searchHistory('');
  const rows: Array<Object> = [];
  for (let i = 0; i < words.length; i++) {
    rows.push(keywordRow(words[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runSearchHistoryList(params: BusMap): Promise<BusMap> {
  return searchHistoryPage(params);
}

/** search.history.save（上游 SearchRepository.kt:76-85 + SearchHistoryStore.save 落库面；返回写入后的历史列表） */
async function runSearchHistorySave(params: BusMap): Promise<BusMap> {
  const word: string = (paramString(params, 'word') ?? '').trim();
  if (word.length === 0) {
    throw new Error('search.history.save 需要 word');
  }
  await AppModule.searchRepository.saveSearchKeyword(word);
  return searchHistoryPage(params);
}

/** search.history.delete（上游 SearchRepository.kt:87-90；@Delete 按主键 word；返回删除后的历史列表） */
async function runSearchHistoryDelete(params: BusMap): Promise<BusMap> {
  const word: string = (paramString(params, 'word') ?? '').trim();
  if (word.length === 0) {
    throw new Error('search.history.delete 需要 word');
  }
  const item: SearchKeyword = new SearchKeyword();
  item.word = word;
  await AppModule.searchRepository.deleteSearchKeyword(item);
  return searchHistoryPage(params);
}

/** 可选数字字段：缺省/null → null；present 非 number → 抛错 */
function optionalIntFieldOf(entry: BusMap, key: string): number | null {
  if (!entry.has(key)) {
    return null;
  }
  const raw: Object | null | undefined = entry.get(key);
  if (raw === undefined || raw === null) {
    return null;
  }
  if (typeof raw !== 'number') {
    throw new Error('字段 ' + key + ' 需要数字');
  }
  const value: number = raw as number;
  if (!Number.isFinite(value)) {
    throw new Error('字段 ' + key + ' 需要数字');
  }
  return Math.trunc(value);
}

/** 可选布尔字段：缺省/null → false；present 非布尔（且非 'true'/'false' 串）→ 抛错 */
function boolFieldOrFalse(entry: BusMap, key: string): boolean {
  const raw: Object | null | undefined = entry.get(key);
  if (raw === undefined || raw === null) {
    return false;
  }
  const value: boolean | null = paramBool(entry, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要布尔值');
  }
  return value;
}

/**
 * searchContent.history.save（上游 SearchContentRepository.kt:47-52 saveHistory）：
 * 以（book.name, book.author, keyword）取旧行覆盖 time，否则新建；书不存在 fail-closed。
 */
async function runContentHistorySave(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('searchContent.history.save 需要 bookUrl');
  }
  const keyword: string = (paramString(params, 'keyword') ?? '').trim();
  if (keyword.length === 0) {
    throw new Error('searchContent.history.save 需要 keyword');
  }
  const book: Book | null = await AppModule.book.getBook(bookUrl);
  if (book === null) {
    throw new Error('searchContent.history.save 书籍不存在：' + bookUrl);
  }
  const existing: SearchContentHistory | null =
    await AppModule.searchContentHistory.get(book.name, book.author, keyword);
  const row: SearchContentHistory = existing !== null
    ? existing : new SearchContentHistory(0, book.name, book.author, keyword, Date.now());
  row.time = Date.now();
  await AppModule.searchContentHistory.insert(row);
  return contentHistoryRow(row);
}

/**
 * searchContent.history.delete（上游 SearchContentRepository.kt:54-62 + SearchContentHistoryDao.kt:22-29）：
 * 选择器优先级 all:true > id > bookUrl；removed = 删除前行数（id 0/1，bookUrl/全部为匹配行数）。
 */
async function runContentHistoryDelete(params: BusMap): Promise<BusMap> {
  const dao = AppModule.searchContentHistory;
  const payload: BusMap = new Map<string, Object | null>();
  if (boolFieldOrFalse(params, 'all')) {
    const existing: SearchContentHistory[] = await dao.getAll();
    await dao.deleteAll();
    payload.set('removed', existing.length);
    return payload;
  }
  const id: number | null = optionalIntFieldOf(params, 'id');
  if (id !== null) {
    const existing: SearchContentHistory[] = await dao.getAll();
    let hit: boolean = false;
    for (let i = 0; i < existing.length; i++) {
      if (existing[i].id === id) {
        hit = true;
        break;
      }
    }
    if (!hit) {
      payload.set('removed', 0);
      return payload;
    }
    await dao.delete(id);
    payload.set('removed', 1);
    return payload;
  }
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('searchContent.history.delete 需要 id / bookUrl / all 之一');
  }
  const book: Book | null = await AppModule.book.getBook(bookUrl);
  if (book === null) {
    throw new Error('searchContent.history.delete 书籍不存在：' + bookUrl);
  }
  const rows: SearchContentHistory[] = await dao.getByBook(book.name, book.author);
  await dao.deleteByBook(book.name, book.author);
  payload.set('removed', rows.length);
  return payload;
}

async function runScopeGroups(params: BusMap): Promise<BusMap> {
  const names: string[] = await AppModule.searchRepository.enabledGroups();
  const rows: Array<Object> = [];
  for (let i = 0; i < names.length; i++) {
    const row: BusMap = new Map<string, Object | null>();
    row.set('name', names[i]);
    rows.push(row);
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runScopeSources(params: BusMap): Promise<BusMap> {
  const parts: BookSourcePart[] = await AppModule.searchRepository.enabledSources();
  const rows: Array<Object> = [];
  for (let i = 0; i < parts.length; i++) {
    rows.push(scopeSourceRow(parts[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runContentHistoryList(params: BusMap): Promise<BusMap> {
  const bookUrl: string | null = paramString(params, 'bookUrl');
  let history: SearchContentHistory[] = [];
  if (bookUrl !== null && bookUrl !== '') {
    const book: Book | null = await AppModule.book.getBook(bookUrl);
    if (book !== null) {
      history = await AppModule.searchContentHistory.getByBook(book.name, book.author);
    }
  } else {
    history = await AppModule.searchContentHistory.getAll();
  }
  const rows: Array<Object> = [];
  for (let i = 0; i < history.length; i++) {
    rows.push(contentHistoryRow(history[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

// ===== 批 4a：search.book.run（逐源事件 search.progress）与 searchContent.run（单次 RPC 最终数组）=====

let searchRunSeq: number = 0;

class SearchRunState {
  readonly runId: string;
  readonly keyword: string;
  readonly page: number;
  totalSources: number = 0;
  processedSources: number = 0;
  succeededSources: number = 0;
  failedSources: number = 0;
  firstError: string | null = null;
  terminalPublished: boolean = false;

  constructor(runId: string, keyword: string, page: number) {
    this.runId = runId;
    this.keyword = keyword;
    this.page = page;
  }
}

class SearchSourceOutcome {
  books: SearchBook[] = [];
  error: string | null = null;
}

/** 进程内唯一 runId（RPC 快返；并发多 run 靠 payload.runId 区分） */
function nextSearchRunId(): string {
  searchRunSeq = searchRunSeq + 1;
  return 'search-' + Date.now().toString() + '-' + searchRunSeq.toString();
}

/** 源搜索命中行（SourceScheduler.SearchBook 全字段；与 data/entities/SearchBook 不同类，键名照实体） */
function schedulerSearchBookRow(book: SearchBook): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('name', book.name);
  row.set('author', book.author);
  row.set('kind', book.kind);
  row.set('intro', book.intro);
  row.set('coverUrl', book.coverUrl);
  row.set('lastChapter', book.lastChapter);
  row.set('wordCount', book.wordCount);
  row.set('bookUrl', book.bookUrl);
  row.set('origin', book.origin);
  row.set('originName', book.originName);
  return row;
}

function looksLikeSourceUrl(text: string): boolean {
  return text.indexOf('://') > 0;
}

/**
 * scope:string[] → 内部 BookSearchScope.raw（空 = 全部启用源）。
 * 元素分类：命中已启用书源 URL → 源；形如 URL（含 ://）→ 源；否则分组名。
 * 源与分组不能混用（BookSearchScope 只能表达其一）。
 */
async function searchScopeRawOf(scopeValues: string[]): Promise<string> {
  if (scopeValues.length === 0) {
    return '';
  }
  const parts: BookSourcePart[] = await AppModule.searchRepository.enabledSources();
  const nameByUrl: Map<string, string> = new Map<string, string>();
  for (let i = 0; i < parts.length; i++) {
    nameByUrl.set(parts[i].bookSourceUrl, parts[i].bookSourceName);
  }
  const groups: string[] = await AppModule.searchRepository.enabledGroups();
  const groupSet: Set<string> = new Set<string>(groups);
  const sources: ScopeSourceItem[] = [];
  const groupNames: string[] = [];
  for (let i = 0; i < scopeValues.length; i++) {
    const item: string = scopeValues[i].trim();
    if (item.length === 0) {
      continue;
    }
    const knownName: string | undefined = nameByUrl.get(item);
    if (knownName !== undefined) {
      sources.push(new ScopeSourceItem(knownName, item));
    } else if (groupSet.has(item) && !looksLikeSourceUrl(item)) {
      groupNames.push(item);
    } else if (looksLikeSourceUrl(item)) {
      sources.push(new ScopeSourceItem('', item));
    } else {
      groupNames.push(item);
    }
  }
  if (sources.length > 0 && groupNames.length > 0) {
    throw new Error('search.book.run scope 不能同时混用源 URL 与分组名');
  }
  if (sources.length > 0) {
    return BookSearchScope.encodeSources(sources);
  }
  if (groupNames.length > 0) {
    return BookSearchScope.encodeGroups(groupNames);
  }
  return '';
}

/** 把 BookSearchScope 解析成带规则的整源列表（同 BookSearchModel.scopeSources；空结果回落全部启用源） */
async function resolveSearchSources(scopeRaw: string): Promise<BookSource[]> {
  const parsed: BookSearchScope = new BookSearchScope(scopeRaw);
  const parts: BookSourcePart[] = await AppModule.searchRepository.enabledSources();
  const enabled: BookSource[] = [];
  for (let i = 0; i < parts.length; i++) {
    const source: BookSource | null = await AppModule.searchRepository.getBookSource(parts[i].bookSourceUrl);
    if (source !== null) {
      enabled.push(source);
    }
  }
  let selected: BookSource[] = [];
  if (parsed.isAll()) {
    selected = enabled.slice();
  } else if (parsed.isSource()) {
    const urls: string[] = parsed.sourceUrls();
    const seen: Set<string> = new Set<string>();
    for (let i = 0; i < urls.length; i++) {
      const url: string = urls[i];
      if (seen.has(url)) {
        continue;
      }
      seen.add(url);
      let hit: BookSource | null = null;
      for (let j = 0; j < enabled.length; j++) {
        if (enabled[j].bookSourceUrl === url) {
          hit = enabled[j];
          break;
        }
      }
      if (hit === null) {
        hit = await AppModule.searchRepository.getBookSource(url);
      }
      if (hit !== null) {
        selected.push(hit);
      }
    }
  } else {
    const groupNames: string[] = parsed.groupNames();
    const seen: Set<string> = new Set<string>();
    for (let g = 0; g < groupNames.length; g++) {
      for (let j = 0; j < enabled.length; j++) {
        if (enabled[j].hasGroup(groupNames[g]) && !seen.has(enabled[j].bookSourceUrl)) {
          seen.add(enabled[j].bookSourceUrl);
          selected.push(enabled[j]);
        }
      }
    }
  }
  if (selected.length === 0) {
    selected = enabled.slice();
  }
  selected.sort((left: BookSource, right: BookSource): number => left.customOrder - right.customOrder);
  return selected;
}

/** 整 run 终帧（frame.done=true；失败时 frame.error=overallError；同一 run 只发一次） */
function publishSearchTerminal(state: SearchRunState, error: string | null): void {
  if (state.terminalPublished) {
    return;
  }
  state.terminalPublished = true;
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('runId', state.runId);
  payload.set('keyword', state.keyword);
  payload.set('page', state.page);
  payload.set('totalSources', state.totalSources);
  payload.set('processedSources', state.processedSources);
  payload.set('succeededSources', state.succeededSources);
  payload.set('failedSources', state.failedSources);
  payload.set('error', error);
  BusSubscriptions.publishTopic(SEARCH_PROGRESS_TOPIC, payload, true, error);
}

/** 单源搜索 + 完成即推一条 search.progress（payload.done 表示单源完成，帧级 done 仍为 false） */
async function searchOneSource(state: SearchRunState, scheduler: SourceScheduler,
  source: BookSource): Promise<void> {
  const outcome: SearchSourceOutcome = new SearchSourceOutcome();
  try {
    outcome.books = await scheduler.search(source, state.keyword, state.page);
  } catch (error) {
    outcome.error = (error as Error).message;
  }
  state.processedSources = state.processedSources + 1;
  if (outcome.error === null) {
    state.succeededSources = state.succeededSources + 1;
  } else {
    state.failedSources = state.failedSources + 1;
    if (state.firstError === null) {
      state.firstError = outcome.error;
    }
  }
  const sourceName: string = source.bookSourceName.length > 0 ? source.bookSourceName : source.bookSourceUrl;
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('runId', state.runId);
  payload.set('keyword', state.keyword);
  payload.set('page', state.page);
  payload.set('sourceUrl', source.bookSourceUrl);
  payload.set('sourceName', sourceName);
  payload.set('processedSources', state.processedSources);
  payload.set('totalSources', state.totalSources);
  payload.set('done', true);
  payload.set('error', outcome.error);
  const rows: Array<Object> = [];
  for (let i = 0; i < outcome.books.length; i++) {
    rows.push(schedulerSearchBookRow(outcome.books[i]));
  }
  payload.set('books', rows);
  BusSubscriptions.publishTopic(SEARCH_PROGRESS_TOPIC, payload, false, null);
}

async function executeSearchRun(state: SearchRunState, scopeValues: string[]): Promise<void> {
  try {
    const scopeRaw: string = await searchScopeRawOf(scopeValues);
    const sources: BookSource[] = await resolveSearchSources(scopeRaw);
    state.totalSources = sources.length;
    if (sources.length === 0) {
      publishSearchTerminal(state, '没有可用的书源，请先在「书源管理」启用至少一个书源');
      return;
    }
    const scheduler: SourceScheduler = new SourceScheduler();
    const tasks: Promise<void>[] = [];
    for (let i = 0; i < sources.length; i++) {
      tasks.push(searchOneSource(state, scheduler, sources[i]));
    }
    await Promise.allSettled(tasks);
    let overallError: string | null = null;
    if (state.succeededSources === 0 && state.failedSources > 0) {
      const first: string = state.firstError === null ? '' : state.firstError;
      overallError = '全部 ' + state.failedSources.toString() + ' 个书源搜索失败：' + first;
    }
    publishSearchTerminal(state, overallError);
  } catch (error) {
    publishSearchTerminal(state, (error as Error).message);
  }
}

async function runSearchContentRun(params: BusMap): Promise<Array<BusMap>> {
  const bookUrl: string = (paramString(params, 'bookUrl') ?? '').trim();
  if (bookUrl === '') {
    throw new Error('searchContent.run 需要 bookUrl');
  }
  const keyword: string = (paramString(params, 'keyword') ?? '').trim();
  if (keyword === '') {
    throw new Error('searchContent.run 需要 keyword');
  }
  const book: Book | null = await AppModule.book.getBook(bookUrl);
  if (book === null) {
    throw new Error('searchContent.run 书籍不存在：' + bookUrl);
  }
  const chapters: BookChapter[] = await AppModule.chapters.getChapterList(bookUrl);
  const hits: SearchHit[] = await BookSearchService.search(book, chapters, keyword);
  const rows: Array<BusMap> = [];
  for (let i = 0; i < hits.length; i++) {
    const hit: SearchHit = hits[i];
    const row: BusMap = new Map<string, Object | null>();
    row.set('chapterIndex', hit.chapterIndex);
    row.set('chapterTitle', hit.chapterTitle);
    row.set('resultText', hit.resultText);
    row.set('queryIndexInChapter', hit.queryIndexInChapter);
    rows.push(row);
  }
  return rows;
}

class SearchBookRunHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    try {
      const keyword: string = (paramString(params, 'keyword') ?? '').trim();
      if (keyword.length === 0) {
        throw new Error('search.book.run 需要 keyword');
      }
      const page: number = paramInt(params, 'page') ?? 1;
      if (page < 1 || Math.floor(page) !== page) {
        throw new Error('search.book.run page 非法（需正整数）：' + String(page));
      }
      const scopeValues: string[] = paramStringArray(params, 'scope');
      const runId: string = nextSearchRunId();
      const state: SearchRunState = new SearchRunState(runId, keyword, page);
      const payload: BusMap = new Map<string, Object | null>();
      payload.set('runId', runId);
      // RPC 先回 {runId}，再异步逐源搜索并推 search.progress
      ok(payload);
      executeSearchRun(state, scopeValues).catch((error: Object): void => {
        publishSearchTerminal(state, errorMessageOf(error));
      });
    } catch (error) {
      const caught: Object = error as Object;
      err(arktsCodeOf(caught), errorMessageOf(caught), null);
    }
  }
}

class SearchContentRunHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runSearchContentRun(params).then((rows: Array<BusMap>): void => { ok(rows); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class SearchHistoryListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runSearchHistoryList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ScopeGroupsHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runScopeGroups(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ScopeSourcesHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runScopeSources(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ContentHistoryListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runContentHistoryList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class SearchHistorySaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runSearchHistorySave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class SearchHistoryDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runSearchHistoryDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ContentHistorySaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runContentHistorySave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ContentHistoryDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runContentHistoryDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

// ===== 批 4b：search.book.addShelf（整实体入库；canonical service/BookShelfAdd.ets）=====

/** book 字段取字符串：缺省/null 取 ''；present 但非字符串 fail-closed */
function shelfBookTextOf(entry: BusMap, key: string): string {
  const raw: Object | null | undefined = entry.get(key);
  if (raw === undefined || raw === null) {
    return '';
  }
  if (typeof raw !== 'string') {
    throw new Error('search.book.addShelf 字段 book.' + key + ' 需要字符串');
  }
  return raw as string;
}

/** book:object → SourceScheduler.SearchBook（lastChapter 缺失回落 latestChapterTitle，兼容两种 SearchBook 投影） */
function searchBookFromParam(entry: BusMap): SearchBook {
  const book: SearchBook = new SearchBook();
  book.bookUrl = shelfBookTextOf(entry, 'bookUrl');
  if (book.bookUrl.trim().length === 0) {
    throw new Error('search.book.addShelf 需要非空 book.bookUrl');
  }
  book.origin = shelfBookTextOf(entry, 'origin');
  book.originName = shelfBookTextOf(entry, 'originName');
  book.name = shelfBookTextOf(entry, 'name');
  book.author = shelfBookTextOf(entry, 'author');
  book.kind = shelfBookTextOf(entry, 'kind');
  book.intro = shelfBookTextOf(entry, 'intro');
  book.coverUrl = shelfBookTextOf(entry, 'coverUrl');
  book.wordCount = shelfBookTextOf(entry, 'wordCount');
  const lastChapter: string = shelfBookTextOf(entry, 'lastChapter');
  book.lastChapter = lastChapter.length > 0 ? lastChapter : shelfBookTextOf(entry, 'latestChapterTitle');
  return book;
}

async function runSearchBookAddShelf(params: BusMap): Promise<BusMap> {
  const entry: BusMap | null = asBusMap(params.get('book'));
  if (entry === null) {
    throw new Error('search.book.addShelf 需要 book 为 Map');
  }
  const book: SearchBook = searchBookFromParam(entry);
  const result: BookShelfAddResult = await BookShelfAdd.add(book);
  if (result.status === BookShelfAdd.STATUS_EMPTY_URL) {
    throw new Error('search.book.addShelf 需要非空 book.bookUrl');
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('bookUrl', result.bookUrl);
  payload.set('added', result.status === BookShelfAdd.STATUS_ADDED);
  payload.set('status', result.status);
  return payload;
}

class SearchBookAddShelfHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('book')) === null) {
      err('BUS_BAD_REQUEST', 'search.book.addShelf 需要 book 为 Map', null);
      return;
    }
    runSearchBookAddShelf(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

export function searchMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'search.history.list', params: 'limit:int?, cursor:string?', returns: 'object(items:SearchKeyword[],total,nextCursor)', handler: new SearchHistoryListHandler() },
    { name: 'search.scope.groups', params: 'limit:int?, cursor:string?', returns: 'object(items:object(name)[],total,nextCursor)', handler: new ScopeGroupsHandler() },
    { name: 'search.scope.sources', params: 'limit:int?, cursor:string?', returns: 'object(items:BookSourcePart[],total,nextCursor)', handler: new ScopeSourcesHandler() },
    { name: 'searchContent.history.list', params: 'bookUrl:string?, limit:int?, cursor:string?', returns: 'object(items:SearchContentHistory[],total,nextCursor)', handler: new ContentHistoryListHandler() },
    { name: 'search.history.save', params: 'word:string, limit:int?, cursor:string?', returns: 'object(items:SearchKeyword[],total,nextCursor)', handler: new SearchHistorySaveHandler() },
    { name: 'search.history.delete', params: 'word:string, limit:int?, cursor:string?', returns: 'object(items:SearchKeyword[],total,nextCursor)', handler: new SearchHistoryDeleteHandler() },
    { name: 'searchContent.history.save', params: 'bookUrl:string, keyword:string', returns: 'SearchContentHistory', handler: new ContentHistorySaveHandler() },
    { name: 'searchContent.history.delete', params: 'id:int?, bookUrl:string?, all:bool?', returns: 'object(removed)', handler: new ContentHistoryDeleteHandler() },
    { name: 'search.book.run', params: 'keyword:string, page:int?, scope:string[]?', returns: 'object(runId)', handler: new SearchBookRunHandler() },
    { name: 'search.book.addShelf', params: 'book:object', returns: 'object(bookUrl,added,status)', handler: new SearchBookAddShelfHandler() },
    { name: 'searchContent.run', params: 'bookUrl:string, keyword:string', returns: 'SearchHit[]', handler: new SearchContentRunHandler() }
  ];
}
