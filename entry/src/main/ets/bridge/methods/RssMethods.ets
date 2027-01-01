/*
 * methods/RssMethods.ets —— RSS 4 点（issue #571 批 1a，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §RSS 源/订阅/发现文章）：
 * | 方法 | 入参 | 出参 | canonical | 依据 |
 * |---|---|---|---|---|
 * | `rssSource.list` | `filter:{enabled?,group?,searchKey?}, limit?,cursor?` | `{items:[{sourceUrl,name,group,enabled}],total,nextCursor}` | `RssModule.sources`（RssSourceDao：flowAll/flowDisabled/flowSearch/flowGroupSearch/flowEnabled/flowEnabledSearch/flowEnabledByGroup；同 `RssSourceModel.ets` 注入的 dao） | doc §RSS + RssSourceModel.ets（dao.flowAll / flowGroupsUnProcessed） |
 * | `rssSource.get` | `sourceUrl:string` | `{sourceUrl,name,group,enabled}|null` | `AppModule.rssSources.getByKey()`（同 RssSourceDebugScreen.ets:69/83） | doc §RSS + RssSourceDebugScreen.ets:69/:83、RssSourceEditView.ets:100 |
 * | `rssRuleSub.list` | `limit?,cursor?` | `{items:[{id,name,url,type,customOrder,autoUpdate,update}],total,nextCursor}` | `AppModule.ruleSubscriptionRepository.all()`（同 RuleSubScreen.ets:79） | doc §RSS + RuleSubScreen.ets:79 |
 * | `rss.article.listByOrigin` | `origin:string, sort?:string, limit?,cursor?` | `{items:[{origin,link,title,sort,order,pubDate,description,image,group,read}],total,nextCursor}` | `RssModule.articles.flowByOriginSort()`（`ui/rss/RssModule.ets:57`，与 GlobalSearchScreen.ets:265 同一入口） | doc §RSS + GlobalSearchScreen.ets:265 |
 *
 * 纯投影：只读既有 DAO/仓储，不写任何数据；`filter.enabled=false` 走 `flowDisabled`/`flowSearch`/`flowGroupSearch` 再筛 disabled，不静默空表。
 */

import { AppModule } from '../../di/AppModule';
import { RssSource } from '../../data/entities/RssSource';
import { RuleSub } from '../../data/entities/RuleSub';
import { RssArticle } from '../../data/entities/RssArticle';
import { RssModule } from '../../ui/rss/RssModule';
import { BusMap, BusHandler, BusMethodSpec, BusOkFn, BusErrorFn, arktsCodeOf, errorMessageOf, paramString } from '../BusSpec';
import { filterBool, filterString, pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

function rssSourceRow(source: RssSource): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('sourceUrl', source.sourceUrl);
  row.set('name', source.sourceName);
  row.set('group', source.sourceGroup);
  row.set('enabled', source.enabled);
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

export function rssMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'rssSource.list', params: 'filter:object?, limit:int?, cursor:string?', returns: 'object(items:RssSource[],total,nextCursor)', handler: new RssSourceListHandler() },
    { name: 'rssSource.get', params: 'sourceUrl:string', returns: 'RssSource|null', handler: new RssSourceGetHandler() },
    { name: 'rssRuleSub.list', params: 'limit:int?, cursor:string?', returns: 'object(items:RuleSub[],total,nextCursor)', handler: new RssRuleSubListHandler() },
    { name: 'rss.article.listByOrigin', params: 'origin:string, sort:string?, limit:int?, cursor:string?', returns: 'object(items:RssArticle[],total,nextCursor)', handler: new RssArticleListHandler() }
  ];
}
