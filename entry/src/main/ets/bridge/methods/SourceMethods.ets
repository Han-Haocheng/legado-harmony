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
 *
 * ===== 批 3a 写路径 3 点（issue #571 c 类；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | 上游依据（文件:行） | canonical |
 * |---|---|---|---|---|
 * | `source.save` | `patch:object（含 sourceUrl）, originalUrl:string?` | `{sourceUrl,saved,inserted}` | `ui/book/source/edit/BookSourceEditViewModel.kt:209-233`（校验 :214-216 → 变更补 lastUpdateTime :218-219 → 改名删旧行/同名删旧行 :223-228 → insert :229）+ `data/repository/BookSourceRepository.kt:209-215`（delete/insert） | `AppModule.bookSources`（`data/BookSourceRepositoryImpl.ets:165 upsert` / `:177 delete` / `:148 getBookSource`）；doc 依据 `BookSourceEditModel.ets:143-160` |
 * | `source.delete` | `sourceUrl:string` | `{removed}` | `data/repository/BookSourceRepository.kt:120-122`（deleteSource → SourceHelp.deleteBookSource）+ `help/source/SourceHelp.kt:78-87`（delete key + 变量缓存 + SourceConfig） | `AppModule.bookSources.delete`（`data/BookSourceRepositoryImpl.ets:177`；doc 依据 `BookSourceEditModel.ets:160`） |
 * | `source.import` | `text:string`（书源 JSON：数组或单对象） | `{added,updated,skipped,failed,errors}` | `ui/book/source/manage/BookSourceViewModel.kt:459-476`（importSources）+ `:509-537`（parseImportSources）+ `:570-604`（saveImportedSources） | `service/BookSourceImport.ets:101 importText`（reuse-index 族 `bookSourceImport` 唯一出口；doc 依据 `DebugInterfaceScreen.ets:23`） |
 *
 * 写结果口径：`saved` 恒为 true（失败走 err 信封）；`inserted` = 本次是否新增行；`removed` = 实际删除行数（0/1）；
 * `text` 为非数组单对象时按 DebugInterfaceScreen:446-449 同款包装成数组再交 canonical 解析；结构性错误/坏 JSON 走 err 信封（`ARKTS_ERROR`）。
 */

import { AppModule } from '../../di/AppModule';
import { BookSource } from '../../data/entities/BookSource';
import type { BookSourceJson } from '../../data/entities/BookSource';
import { BookSourceImport, BookSourceImportResult } from '../../service/BookSourceImport';
import { arktsCodeOf, asBusMap, asPlainValue, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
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

/**
 * source.save（上游 BookSourceEditViewModel.kt:209-233）：
 * patch 为部分字段（含 sourceUrl）；旧行按 originalUrl（缺省 = patch.sourceUrl）取，patch 覆盖后校验
 * URL/名称非空 → 与旧行不同则补 lastUpdateTime → upsert → 改了 URL 再删旧行（同 BookSourceEditModel.ets:146-171）。
 * 嵌套规则对象传了就整块替换（与 Gson 同语义，不做子字段深合并）。
 */
async function runSourceSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap | null = asBusMap(params.get('patch'));
  if (patch === null) {
    throw new Error('source.save 需要 patch 为 Map');
  }
  const originalUrl: string = paramString(params, 'originalUrl') ?? '';
  const patchUrl: string = paramString(patch, 'sourceUrl') ?? '';
  const lookupUrl: string = originalUrl.length > 0 ? originalUrl : patchUrl;
  const repo = AppModule.bookSources;
  const old: BookSource | null = lookupUrl.length > 0 ? await repo.getBookSource(lookupUrl) : null;
  const merged: Record<string, Object | null> =
    old === null ? {} : JSON.parse(BookSource.toJson(old)) as Record<string, Object | null>;
  patch.forEach((value: Object | null, key: string): void => {
    merged[key] = asPlainValue(value);
  });
  const source: BookSource = BookSource.fromJson(JSON.parse(JSON.stringify(merged)) as BookSourceJson);
  if (source.bookSourceUrl.trim().length === 0 || source.bookSourceName.trim().length === 0) {
    throw new Error('书源 URL 和名称不能为空');
  }
  if (old === null || BookSource.toJson(old) !== BookSource.toJson(source)) {
    source.lastUpdateTime = Date.now();
  }
  const inserted: boolean = await repo.upsert(source);
  if (old !== null && old.bookSourceUrl !== source.bookSourceUrl) {
    await repo.delete(old.bookSourceUrl);
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('sourceUrl', source.bookSourceUrl);
  payload.set('saved', true);
  payload.set('inserted', inserted);
  return payload;
}

/** source.delete（上游 BookSourceRepository.kt:120-122；本端走可得的 repo.delete，SourceHelp 清缓存缺口见 PR） */
async function runSourceDelete(params: BusMap): Promise<BusMap> {
  const sourceUrl: string = paramString(params, 'sourceUrl') ?? '';
  if (sourceUrl.trim().length === 0) {
    throw new Error('source.delete 需要 sourceUrl');
  }
  const repo = AppModule.bookSources;
  const existing: BookSource | null = await repo.getBookSource(sourceUrl);
  const payload: BusMap = new Map<string, Object | null>();
  if (existing === null) {
    payload.set('removed', 0);
    return payload;
  }
  await repo.delete(sourceUrl);
  payload.set('removed', 1);
  return payload;
}

/** source.import（上游 BookSourceViewModel.kt:459-476/:509-537/:570-604；本端 canonical = BookSourceImport 唯一链） */
async function runSourceImport(params: BusMap): Promise<BusMap> {
  const text: string = paramString(params, 'text') ?? '';
  let input: string = text.trim();
  if (input.length === 0) {
    throw new Error('source.import 需要 text');
  }
  if (input.startsWith('{') && input.endsWith('}')) {
    input = '[' + input + ']';
  }
  const result: BookSourceImportResult = await BookSourceImport.importText(input, AppModule.bookSources);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('added', result.inserted);
  payload.set('updated', result.updated);
  payload.set('skipped', result.skipped);
  payload.set('failed', result.failed);
  payload.set('errors', result.errors);
  return payload;
}

class SourceSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('patch')) === null) {
      err('BUS_BAD_REQUEST', 'source.save 需要 patch 为 Map', null);
      return;
    }
    runSourceSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class SourceDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runSourceDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class SourceImportHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runSourceImport(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function sourceMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'source.list', params: 'filter:object?, limit:int?, cursor:string?', returns: 'object(items:BookSource[],total,nextCursor)', handler: new SourceListHandler() },
    { name: 'source.get', params: 'sourceUrl:string', returns: 'BookSource|null', handler: new SourceGetHandler() },
    { name: 'source.save', params: 'patch:object, originalUrl:string?', returns: 'object(sourceUrl,saved,inserted)', handler: new SourceSaveHandler() },
    { name: 'source.delete', params: 'sourceUrl:string', returns: 'object(removed)', handler: new SourceDeleteHandler() },
    { name: 'source.import', params: 'text:string', returns: 'object(added,updated,skipped,failed,errors)', handler: new SourceImportHandler() }
  ];
}
