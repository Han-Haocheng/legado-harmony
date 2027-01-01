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
 */
import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookSourcePart } from '../../data/entities/BookSourcePart';
import { SearchKeyword } from '../../data/entities/SearchKeyword';
import { SearchContentHistory } from '../../data/entities/SearchContentHistory';
import { BusMap, BusHandler, BusMethodSpec, BusOkFn, BusErrorFn, arktsCodeOf, errorMessageOf, paramString } from '../BusSpec';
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

async function runSearchHistoryList(params: BusMap): Promise<BusMap> {
  const words: SearchKeyword[] = await AppModule.searchRepository.searchHistory('');
  const rows: Array<Object> = [];
  for (let i = 0; i < words.length; i++) {
    rows.push(keywordRow(words[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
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

export function searchMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'search.history.list', params: 'limit:int?, cursor:string?', returns: 'object(items:SearchKeyword[],total,nextCursor)', handler: new SearchHistoryListHandler() },
    { name: 'search.scope.groups', params: 'limit:int?, cursor:string?', returns: 'object(items:object(name)[],total,nextCursor)', handler: new ScopeGroupsHandler() },
    { name: 'search.scope.sources', params: 'limit:int?, cursor:string?', returns: 'object(items:BookSourcePart[],total,nextCursor)', handler: new ScopeSourcesHandler() },
    { name: 'searchContent.history.list', params: 'bookUrl:string?, limit:int?, cursor:string?', returns: 'object(items:SearchContentHistory[],total,nextCursor)', handler: new ContentHistoryListHandler() }
  ];
}
