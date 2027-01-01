/*
 * methods/SourceMethods.ets —— 书源 2 点（issue #571 批 1a，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；依据列取自 `docs/flutter-contract-requirements.md` §书源管理/编辑/调试）：
 * | 方法 | 入参 | 出参 | 本仓 canonical |
 * |---|---|---|---|
 * | `source.list` | `filter:object?{enabled?,group?}, limit?, cursor?` | `{items:[{sourceUrl,name,group,type,enabled,customOrder,enabledExplore}],total,nextCursor}` | `AppModule.bookSourceDao`（`groupSearch:31`/`all:141`/`allEnabled:147`/`allDisabled:153`，`data/dao/BookSourceDao.ets`；getter `di/AppModule.ets:1891`） |
 * | `source.get` | `sourceUrl:string` | `{sourceUrl,name,group,type,enabled,customOrder,enabledExplore}` 或 `null` | `AppModule.bookSourceDao.getBookSource`（`data/dao/BookSourceDao.ets:98`） |
 *
 * 依据（上游）：`app/src/main/java/io/legado/app/data/dao/BookSourceDao.kt`（all/allEnabled/allDisabled/groupSearch/getBookSource）+ 本仓
 * `ui/debug/DebugInterfaceScreen.ets:236`（`AppModule.bookSourceDao.allCount`）、`ui/book/source/debug/BookSourceDebugScreen.ets:77`
 * （`AppModule.bookSourceDao.getBookSource`，doc 原引）。纯投影：不写任何数据。
 */

import { AppModule } from '../../di/AppModule';
import { BookSource } from '../../data/entities/BookSource';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramString } from '../BusSpec';
import { filterBool, filterString, pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

/** 书源行投影（doc 口径的 name/sourceUrl/enabled + 同实体常用字段） */
function sourceRow(source: BookSource): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('sourceUrl', source.bookSourceUrl);
  row.set('name', source.bookSourceName);
  row.set('group', source.bookSourceGroup);
  row.set('type', source.bookSourceType);
  row.set('enabled', source.enabled);
  row.set('customOrder', source.customOrder);
  row.set('enabledExplore', source.enabledExplore);
  return row;
}

async function runSourceList(params: BusMap): Promise<BusMap> {
  const wantEnabled: boolean | null = filterBool(params, 'enabled');
  const group: string | null = filterString(params, 'group');
  let sources: BookSource[] = [];
  if (group !== null) {
    sources = await AppModule.bookSourceDao.groupSearch(group);
    if (wantEnabled !== null) {
      const kept: BookSource[] = [];
      for (let i = 0; i < sources.length; i++) {
        if (sources[i].enabled === wantEnabled) {
          kept.push(sources[i]);
        }
      }
      sources = kept;
    }
  } else if (wantEnabled === true) {
    sources = await AppModule.bookSourceDao.allEnabled();
  } else if (wantEnabled === false) {
    sources = await AppModule.bookSourceDao.allDisabled();
  } else {
    sources = await AppModule.bookSourceDao.all();
  }
  const rows: Array<Object> = [];
  for (let i = 0; i < sources.length; i++) {
    rows.push(sourceRow(sources[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runSourceGet(params: BusMap): Promise<BusMap | null> {
  const sourceUrl: string = paramString(params, 'sourceUrl') ?? '';
  if (sourceUrl === '') {
    throw new Error('source.get 需要 sourceUrl');
  }
  const source: BookSource | null = await AppModule.bookSourceDao.getBookSource(sourceUrl);
  return source === null ? null : sourceRow(source);
}

class SourceListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runSourceList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class SourceGetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runSourceGet(params).then((payload: BusMap | null): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function sourceMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'source.list', params: 'filter:object?, limit:int?, cursor:string?', returns: 'object(items:BookSource[],total,nextCursor)', handler: new SourceListHandler() },
    { name: 'source.get', params: 'sourceUrl:string', returns: 'BookSource|null', handler: new SourceGetHandler() }
  ];
}
