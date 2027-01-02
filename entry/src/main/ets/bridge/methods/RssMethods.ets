/*
 * methods/RssMethods.ets —— RSS 4 点（issue #571 批 1a，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §RSS 源/订阅/发现文章）：
 * | 方法 | 入参 | 出参 | canonical | 依据 |
 * |---|---|---|---|---|
 * | `rssSource.list` | `filter:{enabled?,group?,searchKey?}, limit?,cursor?` | `{items:[RssSource row],total,nextCursor}`；行 = 实体 45 字段 + 兼容别名（47 键，见下） | `RssModule.sources`（RssSourceDao：flowAll/flowDisabled/flowSearch/flowGroupSearch/flowEnabled/flowEnabledSearch/flowEnabledByGroup；同 `RssSourceModel.ets` 注入的 dao） | doc §RSS + RssSourceModel.ets（dao.flowAll / flowGroupsUnProcessed） |
 * | `rssSource.get` | `sourceUrl:string` | RssSource row（同上）或 `null` | `AppModule.rssSources.getByKey()`（同 RssSourceDebugScreen.ets:69/83） | doc §RSS + RssSourceDebugScreen.ets:69/:83、RssSourceEditView.ets:100 |
 * | `rssRuleSub.list` | `limit?,cursor?` | `{items:[{id,name,url,type,customOrder,autoUpdate,update}],total,nextCursor}` | `AppModule.ruleSubscriptionRepository.all()`（同 RuleSubScreen.ets:79） | doc §RSS + RuleSubScreen.ets:79 |
 * | `rss.article.listByOrigin` | `origin:string, sort?:string, limit?,cursor?` | `{items:[RssArticle row],total,nextCursor}`；行 = 实体 14 字段全投影（含 content/type/variable/durPos，键名照实体，见下） | `RssModule.articles.flowByOriginSort()`（`ui/rss/RssModule.ets:57`，与 GlobalSearchScreen.ets:265 同一入口） | doc §RSS + GlobalSearchScreen.ets:265 |
 *
 * 行投影口径（issue #788 / #785-a；契约主源 `docs/flutter-contract-requirements.md` §RSS 源/订阅/发现文章）：
 *  - `rssSource` 行 = `RssSource` 实体 45 个顶层字段全覆盖（键名照 `data/entities/RssSource.ets` / 上游 `RssSource.kt`），
 *    并保留契约文档既有别名 `name`/`group`（与实体键 `sourceName`/`sourceGroup` 同值；`sourceUrl`/`enabled` 与实体同名）；
 *  - `rssArticle` 行 = `RssArticle` + `BaseRssArticle` 的 14 个实体字段（新增 `content`/`type`/`variable`/`durPos`，键名照实体）。
 *
 * 纯投影：只读既有 DAO/仓储，不写任何数据；`filter.enabled=false` 走 `flowDisabled`/`flowSearch`/`flowGroupSearch` 再筛 disabled，不静默空表。
 *
 * ===== 批 3a 写路径 5 点（issue #571 c 类；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | 上游依据（文件:行） | canonical |
 * |---|---|---|---|---|
 * | `rssSource.save` | `patch:object（含 sourceUrl）, originalUrl:string?` | `{sourceUrl,saved,originChanged}` | `ui/rss/source/edit/RssSourceEditViewModel.kt:85-98`（校验 :89-90 → 变更补 lastUpdateTime :92-96 → repository.save :97）+ `data/repository/RssSourceEditRepository.kt:22-33`（删旧源 → 改 URL 迁移星标/文章/清变量缓存 → insert） | `data/repository/RssSourceEditRepository.ets:35 save`（既有 1:1 实现；依赖 `RssModule.sources` + `AppModule.rssStar/rssArticle/cache`，未入 AppModule getter 属组合根缺口，见 PR） |
 * | `rssSource.delete` | `sourceUrl:string` | `{removed}` | `ui/rss/source/manage/RssSourceViewModel.kt:325-329`（del → repository.deleteSources）+ `data/repository/RssRepository.kt` 的 deleteSources（`data/RssRepositoryImpl.ets:134-136` 委托 `help/source/SourceHelp.ets:159-166` deleteRssSources 逐源事务删源） | `AppModule.rssSources.deleteSources`（`help/source/SourceHelp.ets:168-174` deleteRssSourceInternal：`:171` `AppModule.rssSources.deleteSourceRow`（`data/RssRepositoryImpl.ets:147-150`）删源行 + `:172` rssArticle.delete + `:173` cache.deleteSourceVariables）；doc 依据 `RssSourceEditView.ets:249` |
 * | `rssSource.import` | `text:string`（订阅源 JSON） | `{count,inserted,updated,failed}` | `data/repository/RssSourceImporter.kt`（read/save）+ 本端 `ui/rss/source/RssSourceModel.ets:175-206`（parseImportSources → 逐条 getByKey/insert/update） | `parseImportSources`（`data/repository/RssSourceJson.ets:106`，reuse-index 族 `rssSourceJson` 唯一出口）+ `AppModule.rssSources`（`getByKey` / `insertSources` / `updateSources`）；doc 依据 `RssSourceImport.ets:6` |
 * | `rssRuleSub.save` | `rule:object` | `RuleSub` | `ui/rss/subscription/RuleSubViewModel.kt:101-114`（findByUrl 判重 :103-111 → insert :112）+ `data/repository/RuleSubscriptionRepository.kt:10-13`（insert/update/delete） | `AppModule.ruleSubscriptionRepository`（`data/repository/RuleSubscriptionRepositoryImpl.ets:26 findByUrl` / `:31 insert`） |
 * | `rssRuleSub.delete` | `id:int` | `{removed}` | `ui/rss/subscription/RuleSubViewModel.kt:87`（Delete → repository.delete）+ `data/repository/RuleSubscriptionRepository.kt:11` | `AppModule.ruleSubscriptionRepository.all()` 定位 + `:36 delete` |
 *
 * 写结果口径：`saved` 恒 true；`originChanged` = 上游 RssSourceEditRepository.save 的 Boolean 返回（源地址变过为 true）；
 * `removed` = 实际删除行数（0/1）；`count` = 本次落库条数（inserted+updated），空 sourceUrl 行记 failed 与 `RssSourceModel.importFromText` 同口径。
 */

import { AppModule } from '../../di/AppModule';
import { RssSource } from '../../data/entities/RssSource';
import { RuleSub } from '../../data/entities/RuleSub';
import { RssArticle } from '../../data/entities/RssArticle';
import { RssModule } from '../../ui/rss/RssModule';
import { RssSourceEditRepository } from '../../data/repository/RssSourceEditRepository';
import { parseImportSources, rssSourceFromJson, rssSourcesToJson } from '../../data/repository/RssSourceJson';
import { asBusMap, asPlainValue, BusMap, BusHandler, BusMethodSpec, BusOkFn, BusErrorFn, arktsCodeOf,
  errorMessageOf, paramBool, paramInt, paramString } from '../BusSpec';
import { filterBool, filterString, pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

function rssSourceRow(source: RssSource): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  // 契约文档既有 4 键（兼容旧消费方；sourceUrl/enabled 与实体同名）
  row.set('sourceUrl', source.sourceUrl);
  row.set('name', source.sourceName);
  row.set('group', source.sourceGroup);
  row.set('enabled', source.enabled);
  // 实体顶层字段（键名照 RssSource.ets；name/group 为 sourceName/sourceGroup 的兼容别名）
  row.set('sourceName', source.sourceName);
  row.set('sourceIcon', source.sourceIcon);
  row.set('sourceGroup', source.sourceGroup);
  row.set('sourceComment', source.sourceComment);
  row.set('variableComment', source.variableComment);
  row.set('jsLib', source.jsLib);
  row.set('enabledCookieJar', source.enabledCookieJar);
  row.set('concurrentRate', source.concurrentRate);
  row.set('header', source.header);
  row.set('loginUrl', source.loginUrl);
  row.set('loginUi', source.loginUi);
  row.set('loginCheckJs', source.loginCheckJs);
  row.set('coverDecodeJs', source.coverDecodeJs);
  row.set('sortUrl', source.sortUrl);
  row.set('singleUrl', source.singleUrl);
  row.set('articleStyle', source.articleStyle);
  row.set('ruleArticles', source.ruleArticles);
  row.set('ruleNextPage', source.ruleNextPage);
  row.set('ruleTitle', source.ruleTitle);
  row.set('rulePubDate', source.rulePubDate);
  row.set('ruleDescription', source.ruleDescription);
  row.set('ruleImage', source.ruleImage);
  row.set('ruleLink', source.ruleLink);
  row.set('ruleContent', source.ruleContent);
  row.set('contentWhitelist', source.contentWhitelist);
  row.set('contentBlacklist', source.contentBlacklist);
  row.set('shouldOverrideUrlLoading', source.shouldOverrideUrlLoading);
  row.set('style', source.style);
  row.set('enableJs', source.enableJs);
  row.set('loadWithBaseUrl', source.loadWithBaseUrl);
  row.set('injectJs', source.injectJs);
  row.set('preloadJs', source.preloadJs);
  row.set('startHtml', source.startHtml);
  row.set('startStyle', source.startStyle);
  row.set('startJs', source.startJs);
  row.set('showWebLog', source.showWebLog);
  row.set('lastUpdateTime', source.lastUpdateTime);
  row.set('customOrder', source.customOrder);
  row.set('type', source.type);
  row.set('preload', source.preload);
  row.set('cacheFirst', source.cacheFirst);
  row.set('searchUrl', source.searchUrl);
  row.set('redirectPolicy', source.redirectPolicy);
  return row;
}

function ruleSubRow(sub: RuleSub): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', sub.id);
  row.set('name', sub.name);
  row.set('url', sub.url);
  row.set('type', sub.type);
  row.set('customOrder', sub.customOrder);
  row.set('autoUpdate', sub.autoUpdate);
  row.set('update', sub.update);
  return row;
}

function rssArticleRow(article: RssArticle): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('origin', article.origin);
  row.set('link', article.link);
  row.set('title', article.title);
  row.set('sort', article.sort);
  row.set('order', article.order);
  row.set('pubDate', article.pubDate);
  row.set('description', article.description);
  row.set('image', article.image);
  row.set('group', article.group);
  row.set('read', article.read);
  // issue #788 补齐的 4 个实体字段（键名照 RssArticle.ets / BaseRssArticle.ets）
  row.set('content', article.content);
  row.set('type', article.type);
  row.set('variable', article.variable);
  row.set('durPos', article.durPos);
  return row;
}

async function runRssSourceList(params: BusMap): Promise<BusMap> {
  const wantEnabled: boolean | null = filterBool(params, 'enabled');
  const group: string | null = filterString(params, 'group');
  const searchKey: string | null = filterString(params, 'searchKey');
  let sources: RssSource[] = [];
  if (wantEnabled === false) {
    if (searchKey !== null) {
      sources = await RssModule.sources.flowSearch(searchKey);
    } else if (group !== null) {
      sources = await RssModule.sources.flowGroupSearch(group);
    } else {
      sources = await RssModule.sources.flowDisabled();
    }
    const kept: RssSource[] = [];
    for (let i = 0; i < sources.length; i++) {
      if (!sources[i].enabled) {
        kept.push(sources[i]);
      }
    }
    sources = kept;
  } else if (wantEnabled === true) {
    if (searchKey !== null) {
      sources = await RssModule.sources.flowEnabledSearch(searchKey);
    } else if (group !== null) {
      sources = await RssModule.sources.flowEnabledByGroup(group);
    } else {
      sources = await RssModule.sources.flowEnabled();
    }
  } else if (searchKey !== null) {
    sources = await RssModule.sources.flowSearch(searchKey);
  } else if (group !== null) {
    sources = await RssModule.sources.flowGroupSearch(group);
  } else {
    sources = await RssModule.sources.flowAll();
  }
  const rows: Array<Object> = [];
  for (let i = 0; i < sources.length; i++) {
    rows.push(rssSourceRow(sources[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runRssSourceGet(params: BusMap): Promise<BusMap | null> {
  const sourceUrl: string = paramString(params, 'sourceUrl') ?? '';
  if (sourceUrl === '') {
    throw new Error('rssSource.get 需要 sourceUrl');
  }
  const source: RssSource | null = await AppModule.rssSources.getByKey(sourceUrl);
  return source === null ? null : rssSourceRow(source);
}

async function runRssRuleSubList(params: BusMap): Promise<BusMap> {
  const subs: RuleSub[] = await AppModule.ruleSubscriptionRepository.all();
  const rows: Array<Object> = [];
  for (let i = 0; i < subs.length; i++) {
    rows.push(ruleSubRow(subs[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runRssArticleListByOrigin(params: BusMap): Promise<BusMap> {
  const origin: string = paramString(params, 'origin') ?? '';
  if (origin === '') {
    throw new Error('rss.article.listByOrigin 需要 origin');
  }
  const sort: string = paramString(params, 'sort') ?? '';
  const articles: RssArticle[] = await RssModule.articles.flowByOriginSort(origin, sort);
  const rows: Array<Object> = [];
  for (let i = 0; i < articles.length; i++) {
    rows.push(rssArticleRow(articles[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

/** RssSource 实体 → 普通 JSON 记录（走唯一序列化面 rssSourcesToJson，不手写第二份字段表） */
function rssSourceRecord(source: RssSource): Record<string, Object | null> {
  const rows: Object[] = JSON.parse(rssSourcesToJson([source])) as Object[];
  if (rows.length === 0) {
    return {};
  }
  return rows[0] as Record<string, Object | null>;
}

/**
 * rssSource.save（上游 RssSourceEditViewModel.kt:85-98 + RssSourceEditRepository.kt:22-33）：
 * patch 部分字段（含 sourceUrl）合并到旧行（按 originalUrl，缺省 = patch.sourceUrl）→ 校验 URL/名称非空 →
 * 与旧行不同补 lastUpdateTime → 交既有 1:1 实现 RssSourceEditRepository.save（删旧行、换 URL 迁移星标/文章/变量缓存、插新行）。
 */
async function runRssSourceSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap | null = asBusMap(params.get('patch'));
  if (patch === null) {
    throw new Error('rssSource.save 需要 patch 为 Map');
  }
  const originalUrl: string = paramString(params, 'originalUrl') ?? '';
  const patchUrl: string = paramString(patch, 'sourceUrl') ?? '';
  const lookupUrl: string = originalUrl.length > 0 ? originalUrl : patchUrl;
  const repo = new RssSourceEditRepository(RssModule.sources, AppModule.rssStar, AppModule.rssArticle,
    AppModule.cache);
  const old: RssSource | null = lookupUrl.length > 0 ? await repo.findByUrl(lookupUrl) : null;
  const merged: Record<string, Object | null> = old === null ? {} : rssSourceRecord(old);
  patch.forEach((value: Object | null, key: string): void => {
    merged[key] = asPlainValue(value);
  });
  const source: RssSource = rssSourceFromJson(JSON.parse(JSON.stringify(merged)) as Record<string, Object>);
  if (source.sourceUrl.trim().length === 0 || source.sourceName.trim().length === 0) {
    throw new Error('订阅源 URL 和名称不能为空');
  }
  const baseline: RssSource = old === null ? new RssSource() : old;
  if (!source.equal(baseline)) {
    source.lastUpdateTime = Date.now();
  }
  const originChanged: boolean = await repo.save(old, source);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('sourceUrl', source.sourceUrl);
  payload.set('saved', true);
  payload.set('originChanged', originChanged);
  return payload;
}

/** rssSource.delete（上游 RssSourceViewModel.kt:325-329：deleteSources 删源+文章+变量缓存） */
async function runRssSourceDelete(params: BusMap): Promise<BusMap> {
  const sourceUrl: string = paramString(params, 'sourceUrl') ?? '';
  if (sourceUrl.trim().length === 0) {
    throw new Error('rssSource.delete 需要 sourceUrl');
  }
  const repo = AppModule.rssSources;
  const existing: RssSource | null = await repo.getByKey(sourceUrl);
  const payload: BusMap = new Map<string, Object | null>();
  if (existing === null) {
    payload.set('removed', 0);
    return payload;
  }
  await repo.deleteSources([existing]);
  payload.set('removed', 1);
  return payload;
}

/** rssSource.import（doc 依据 RssSourceImport.ets:6；parseImportSources 唯一解析面 + 逐条 getByKey/insert/update） */
async function runRssSourceImport(params: BusMap): Promise<BusMap> {
  const text: string = paramString(params, 'text') ?? '';
  if (text.trim().length === 0) {
    throw new Error('rssSource.import 需要 text');
  }
  const parsed: RssSource[] = parseImportSources(text);
  const repo = AppModule.rssSources;
  let inserted: number = 0;
  let updated: number = 0;
  let failed: number = 0;
  for (let i = 0; i < parsed.length; i++) {
    const source: RssSource = parsed[i];
    if (source.sourceUrl.trim().length === 0) {
      failed++;
      continue;
    }
    try {
      const old: RssSource | null = await repo.getByKey(source.sourceUrl);
      if (old === null) {
        await repo.insertSources([source]);
        inserted++;
      } else {
        await repo.updateSources([source]);
        updated++;
      }
    } catch (err) {
      failed++;
    }
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('count', inserted + updated);
  payload.set('inserted', inserted);
  payload.set('updated', updated);
  payload.set('failed', failed);
  return payload;
}

/** rssRuleSub.save（上游 RuleSubViewModel.kt:101-114：URL 判重 → insert/REPLACE；空 URL 拒绝） */
async function runRssRuleSubSave(params: BusMap): Promise<BusMap> {
  const raw: BusMap | null = asBusMap(params.get('rule'));
  if (raw === null) {
    throw new Error('rssRuleSub.save 需要 rule 为 Map');
  }
  const rule: RuleSub = new RuleSub();
  if (raw.has('id')) {
    const id: number | null = paramInt(raw, 'id');
    if (id !== null) {
      rule.id = id;
    }
  }
  if (raw.has('name')) {
    rule.name = paramString(raw, 'name') ?? '';
  }
  if (raw.has('url')) {
    rule.url = paramString(raw, 'url') ?? '';
  }
  if (raw.has('type')) {
    rule.type = paramInt(raw, 'type') ?? rule.type;
  }
  if (raw.has('customOrder')) {
    rule.customOrder = paramInt(raw, 'customOrder') ?? rule.customOrder;
  }
  if (raw.has('autoUpdate')) {
    rule.autoUpdate = paramBool(raw, 'autoUpdate') ?? rule.autoUpdate;
  }
  if (raw.has('update')) {
    rule.update = paramInt(raw, 'update') ?? rule.update;
  }
  if (rule.url.trim().length === 0) {
    throw new Error('订阅 URL 不能为空');
  }
  if (rule.id <= 0) {
    rule.id = Date.now();
  }
  const repo = AppModule.ruleSubscriptionRepository;
  const existing: RuleSub | null = await repo.findByUrl(rule.url);
  if (existing !== null && existing.id !== rule.id) {
    throw new Error('该订阅 URL 已存在：' + existing.name);
  }
  await repo.insert(rule);
  return ruleSubRow(rule);
}

/** rssRuleSub.delete（按 id 定行 → repository.delete；不存在的 id 返回 removed=0） */
async function runRssRuleSubDelete(params: BusMap): Promise<BusMap> {
  const id: number | null = paramInt(params, 'id');
  if (id === null) {
    throw new Error('rssRuleSub.delete 需要 id');
  }
  const repo = AppModule.ruleSubscriptionRepository;
  const rules: RuleSub[] = await repo.all();
  let target: RuleSub | null = null;
  for (let i = 0; i < rules.length; i++) {
    if (rules[i].id === id) {
      target = rules[i];
      break;
    }
  }
  const payload: BusMap = new Map<string, Object | null>();
  if (target === null) {
    payload.set('removed', 0);
    return payload;
  }
  await repo.delete(target);
  payload.set('removed', 1);
  return payload;
}

class RssSourceListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRssSourceList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RssSourceGetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRssSourceGet(params).then((payload: BusMap | null): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RssRuleSubListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRssRuleSubList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RssArticleListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRssArticleListByOrigin(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RssSourceSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('patch')) === null) {
      err('BUS_BAD_REQUEST', 'rssSource.save 需要 patch 为 Map', null);
      return;
    }
    runRssSourceSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RssSourceDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRssSourceDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RssSourceImportHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRssSourceImport(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RssRuleSubSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('rule')) === null) {
      err('BUS_BAD_REQUEST', 'rssRuleSub.save 需要 rule 为 Map', null);
      return;
    }
    runRssRuleSubSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RssRuleSubDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRssRuleSubDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

export function rssMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'rssSource.list', params: 'filter:object?, limit:int?, cursor:string?', returns: 'object(items:RssSource[],total,nextCursor)', handler: new RssSourceListHandler() },
    { name: 'rssSource.get', params: 'sourceUrl:string', returns: 'RssSource|null', handler: new RssSourceGetHandler() },
    { name: 'rssSource.save', params: 'patch:object, originalUrl:string?', returns: 'object(sourceUrl,saved,originChanged)', handler: new RssSourceSaveHandler() },
    { name: 'rssSource.delete', params: 'sourceUrl:string', returns: 'object(removed)', handler: new RssSourceDeleteHandler() },
    { name: 'rssSource.import', params: 'text:string', returns: 'object(count,inserted,updated,failed)', handler: new RssSourceImportHandler() },
    { name: 'rssRuleSub.list', params: 'limit:int?, cursor:string?', returns: 'object(items:RuleSub[],total,nextCursor)', handler: new RssRuleSubListHandler() },
    { name: 'rssRuleSub.save', params: 'rule:object', returns: 'RuleSub', handler: new RssRuleSubSaveHandler() },
    { name: 'rssRuleSub.delete', params: 'id:int', returns: 'object(removed)', handler: new RssRuleSubDeleteHandler() },
    { name: 'rss.article.listByOrigin', params: 'origin:string, sort:string?, limit:int?, cursor:string?', returns: 'object(items:RssArticle[],total,nextCursor)', handler: new RssArticleListHandler() }
  ];
}
