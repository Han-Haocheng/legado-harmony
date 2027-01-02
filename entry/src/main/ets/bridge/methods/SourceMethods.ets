/*
 * methods/SourceMethods.ets —— 书源 2 点（issue #571 批 1a，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；依据列取自 `docs/flutter-contract-requirements.md` §书源管理/编辑/调试）：
 * | 方法 | 入参 | 出参 | 本仓 canonical |
 * |---|---|---|---|
 * | `source.list` | `filter:object?{enabled?,group?}, limit?, cursor?` | `{items:[BookSource row],total,nextCursor}`；行 = 实体 33 字段 + 契约文档兼容别名（37 键，规则子对象全字段，见下） | `AppModule.bookSourceDao`（`groupSearch:31`/`all:141`/`allEnabled:147`/`allDisabled:153`，`data/dao/BookSourceDao.ets`；getter `di/AppModule.ets:1891`） |
 * | `source.get` | `sourceUrl:string` | BookSource row（同上）或 `null` | `AppModule.bookSourceDao.getBookSource`（`data/dao/BookSourceDao.ets:98`） |
 *
 * 行投影口径（issue #788 / #785-a；契约主源 `docs/flutter-contract-requirements.md` §书源管理/编辑/调试）：
 *  - `BookSource` 实体 33 个顶层字段全覆盖（键名照 `data/entities/BookSource.ets` / 上游 `BookSource.kt`）；
 *  - 契约文档既有别名保留：`sourceUrl`/`name`/`group`/`type`（与实体键 `bookSourceUrl`/`bookSourceName`/`bookSourceGroup`/`bookSourceType`
 *    同值；旧 Flutter 消费方 `explore_page.dart` / `book_source_edit_page.dart` / `book_source_debug_page.dart` 继续可用）；
 *  - 规则子对象 `ruleExplore`/`ruleSearch`/`ruleBookInfo`/`ruleToc`/`ruleContent`/`ruleReview` 缺失时为 `null`，
 *    存在时键名照各自实体全字段（11 / 11 / 13 / 10 / 11 / 10 字段）。纯投影：不写任何数据。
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
import type { ExploreRule } from '../../data/entities/rule/ExploreRule';
import type { SearchRule } from '../../data/entities/rule/SearchRule';
import type { BookInfoRule } from '../../data/entities/rule/BookInfoRule';
import type { TocRule } from '../../data/entities/rule/TocRule';
import type { ContentRule } from '../../data/entities/rule/ContentRule';
import type { ReviewRule } from '../../data/entities/rule/ReviewRule';
import { BookSourceImport, BookSourceImportResult } from '../../service/BookSourceImport';
import { arktsCodeOf, asBusMap, asPlainValue, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramString } from '../BusSpec';
import { filterBool, filterString, pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

/** ExploreRule 全字段投影（11 字段，键名照实体） */
function exploreRuleRow(rule: ExploreRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('bookList', rule.bookList);
  row.set('name', rule.name);
  row.set('author', rule.author);
  row.set('intro', rule.intro);
  row.set('kind', rule.kind);
  row.set('lastChapter', rule.lastChapter);
  row.set('updateTime', rule.updateTime);
  row.set('bookUrl', rule.bookUrl);
  row.set('coverUrl', rule.coverUrl);
  row.set('wordCount', rule.wordCount);
  row.set('pageParam', rule.pageParam);
  return row;
}

/** SearchRule 全字段投影（11 字段，键名照实体） */
function searchRuleRow(rule: SearchRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('checkKeyWord', rule.checkKeyWord);
  row.set('bookList', rule.bookList);
  row.set('name', rule.name);
  row.set('author', rule.author);
  row.set('intro', rule.intro);
  row.set('kind', rule.kind);
  row.set('lastChapter', rule.lastChapter);
  row.set('updateTime', rule.updateTime);
  row.set('bookUrl', rule.bookUrl);
  row.set('coverUrl', rule.coverUrl);
  row.set('wordCount', rule.wordCount);
  return row;
}

/** BookInfoRule 全字段投影（13 字段，键名照实体） */
function bookInfoRuleRow(rule: BookInfoRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('init', rule.init);
  row.set('name', rule.name);
  row.set('author', rule.author);
  row.set('intro', rule.intro);
  row.set('kind', rule.kind);
  row.set('lastChapter', rule.lastChapter);
  row.set('updateTime', rule.updateTime);
  row.set('coverUrl', rule.coverUrl);
  row.set('tocUrl', rule.tocUrl);
  row.set('wordCount', rule.wordCount);
  row.set('canReName', rule.canReName);
  row.set('downloadUrls', rule.downloadUrls);
  row.set('relatedBooks', rule.relatedBooks);
  return row;
}

/** TocRule 全字段投影（10 字段，键名照实体） */
function tocRuleRow(rule: TocRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('preUpdateJs', rule.preUpdateJs);
  row.set('chapterList', rule.chapterList);
  row.set('chapterName', rule.chapterName);
  row.set('chapterUrl', rule.chapterUrl);
  row.set('formatJs', rule.formatJs);
  row.set('isVolume', rule.isVolume);
  row.set('isVip', rule.isVip);
  row.set('isPay', rule.isPay);
  row.set('updateTime', rule.updateTime);
  row.set('nextTocUrl', rule.nextTocUrl);
  return row;
}

/** ContentRule 全字段投影（11 字段，键名照实体） */
function contentRuleRow(rule: ContentRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('content', rule.content);
  row.set('subContent', rule.subContent);
  row.set('title', rule.title);
  row.set('nextContentUrl', rule.nextContentUrl);
  row.set('webJs', rule.webJs);
  row.set('sourceRegex', rule.sourceRegex);
  row.set('replaceRegex', rule.replaceRegex);
  row.set('imageStyle', rule.imageStyle);
  row.set('imageDecode', rule.imageDecode);
  row.set('payAction', rule.payAction);
  row.set('callBackJs', rule.callBackJs);
  return row;
}

/** ReviewRule 全字段投影（10 字段，键名照实体） */
function reviewRuleRow(rule: ReviewRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('reviewUrl', rule.reviewUrl);
  row.set('avatarRule', rule.avatarRule);
  row.set('contentRule', rule.contentRule);
  row.set('postTimeRule', rule.postTimeRule);
  row.set('reviewQuoteUrl', rule.reviewQuoteUrl);
  row.set('voteUpUrl', rule.voteUpUrl);
  row.set('voteDownUrl', rule.voteDownUrl);
  row.set('postReviewUrl', rule.postReviewUrl);
  row.set('postQuoteUrl', rule.postQuoteUrl);
  row.set('deleteUrl', rule.deleteUrl);
  return row;
}

/** 书源行投影（issue #788：实体 33 顶层字段 + 兼容别名 4 键 = 37 键；规则子对象全字段，缺失为 null） */
function sourceRow(source: BookSource): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  // 契约文档既有 7 键（兼容旧消费方；enabled/customOrder/enabledExplore 与实体同名）
  row.set('sourceUrl', source.bookSourceUrl);
  row.set('name', source.bookSourceName);
  row.set('group', source.bookSourceGroup);
  row.set('type', source.bookSourceType);
  row.set('enabled', source.enabled);
  row.set('customOrder', source.customOrder);
  row.set('enabledExplore', source.enabledExplore);
  // 实体顶层字段（键名照 BookSource.ets；bookSourceUrl/Name/Group/Type 为上述别名的实体键副本）
  row.set('bookSourceUrl', source.bookSourceUrl);
  row.set('bookSourceName', source.bookSourceName);
  row.set('bookSourceGroup', source.bookSourceGroup);
  row.set('bookSourceType', source.bookSourceType);
  row.set('bookUrlPattern', source.bookUrlPattern);
  row.set('jsLib', source.jsLib);
  row.set('enabledCookieJar', source.enabledCookieJar);
  row.set('concurrentRate', source.concurrentRate);
  row.set('header', source.header);
  row.set('loginUrl', source.loginUrl);
  row.set('loginUi', source.loginUi);
  row.set('loginCheckJs', source.loginCheckJs);
  row.set('coverDecodeJs', source.coverDecodeJs);
  row.set('bookSourceComment', source.bookSourceComment);
  row.set('variableComment', source.variableComment);
  row.set('lastUpdateTime', source.lastUpdateTime);
  row.set('respondTime', source.respondTime);
  row.set('weight', source.weight);
  row.set('exploreUrl', source.exploreUrl);
  row.set('exploreScreen', source.exploreScreen);
  row.set('ruleExplore', source.ruleExplore === null ? null : exploreRuleRow(source.ruleExplore));
  row.set('searchUrl', source.searchUrl);
  row.set('ruleSearch', source.ruleSearch === null ? null : searchRuleRow(source.ruleSearch));
  row.set('ruleBookInfo', source.ruleBookInfo === null ? null : bookInfoRuleRow(source.ruleBookInfo));
  row.set('ruleToc', source.ruleToc === null ? null : tocRuleRow(source.ruleToc));
  row.set('ruleContent', source.ruleContent === null ? null : contentRuleRow(source.ruleContent));
  row.set('ruleReview', source.ruleReview === null ? null : reviewRuleRow(source.ruleReview));
  row.set('eventListener', source.eventListener);
  row.set('customButton', source.customButton);
  row.set('homepageModules', source.homepageModules);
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
