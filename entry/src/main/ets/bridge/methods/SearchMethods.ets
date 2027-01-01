/*
 * methods/SearchMethods.ets —— 搜索 4 点（issue #571 批 1a，a 类纯投影）。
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
 */
import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookSourcePart } from '../../data/entities/BookSourcePart';
import { SearchKeyword } from '../../data/entities/SearchKeyword';
import { SearchContentHistory } from '../../data/entities/SearchContentHistory';
import { BusMap, BusHandler, BusMethodSpec, BusOkFn, BusErrorFn, arktsCodeOf, errorMessageOf, paramBool, paramString } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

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

export function searchMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'search.history.list', params: 'limit:int?, cursor:string?', returns: 'object(items:SearchKeyword[],total,nextCursor)', handler: new SearchHistoryListHandler() },
    { name: 'search.scope.groups', params: 'limit:int?, cursor:string?', returns: 'object(items:object(name)[],total,nextCursor)', handler: new ScopeGroupsHandler() },
    { name: 'search.scope.sources', params: 'limit:int?, cursor:string?', returns: 'object(items:BookSourcePart[],total,nextCursor)', handler: new ScopeSourcesHandler() },
    { name: 'searchContent.history.list', params: 'bookUrl:string?, limit:int?, cursor:string?', returns: 'object(items:SearchContentHistory[],total,nextCursor)', handler: new ContentHistoryListHandler() },
    { name: 'search.history.save', params: 'word:string, limit:int?, cursor:string?', returns: 'object(items:SearchKeyword[],total,nextCursor)', handler: new SearchHistorySaveHandler() },
    { name: 'search.history.delete', params: 'word:string, limit:int?, cursor:string?', returns: 'object(items:SearchKeyword[],total,nextCursor)', handler: new SearchHistoryDeleteHandler() },
    { name: 'searchContent.history.save', params: 'bookUrl:string, keyword:string', returns: 'SearchContentHistory', handler: new ContentHistorySaveHandler() },
    { name: 'searchContent.history.delete', params: 'id:int?, bookUrl:string?, all:bool?', returns: 'object(removed)', handler: new ContentHistoryDeleteHandler() }
  ];
}
