/*
 * methods/RuleMethods.ets —— 规则族 6 点（issue #571 批 1a，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §规则族）：
 * | 方法 | 入参 | 出参 | canonical | 依据 |
 * |---|---|---|---|---|
 * | `replaceRule.list` | `limit?,cursor?` | `{items:[ReplaceRule],total,nextCursor}` | `AppModule.replaceRuleRepository.flowAll()` | doc §规则族 + ReplaceRulesRouteScreen.ets:28 |
 * | `replaceRule.get` | `ruleId:int` | `ReplaceRule|null` | `AppModule.replaceRuleRepository.findById()` | ReplaceRuleDao.kt:findById |
 * | `txtTocRule.list` | `limit?,cursor?` | `{items:[TxtTocRule],total,nextCursor}` | `AppModule.txtTocRuleRepository.flowAll()`（同 TxtTocRuleRouteScreen.ets:46） | doc §规则族 + TxtTocRuleRouteScreen.ets:46 |
 * | `dictRule.list` | `keyword?:string, limit?,cursor?` | `{items:[DictRule],total,nextCursor}` | `AppModule.dictRuleRepository.getAll()` / `flowSearch(key)`（同 DictRuleScreen.ets:55-56） | doc §规则族 + DictRuleScreen.ets:55-56 |
 * | `highlightRule.list` | `limit?,cursor?` | `{items:[{id,title,pattern,enabled,order}],total,nextCursor}` | `AppModule.highlightTagRuleRepository.flowAll()`（同 HighlightTagRuleScreen.ets:132；实体=HighlightTagRule，方法名沿用契约名 `highlightRule.list`） | doc §规则族 + HighlightTagRuleScreen.ets:132 |
 * | `bookGroup.countByGroup` | 无 | `{items:[{groupId,count}],total,nextCursor}` | `AppModule.bookGroups.countByGroup()`（Map<number,number>） | doc §规则族 + HighlightTagRuleScreen.ets:119 |
 *
 * 纯投影：只读既有 DAO/仓储，不写任何数据。
 */

import { AppModule } from '../../di/AppModule';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { TxtTocRule } from '../../data/entities/TxtTocRule';
import { DictRule } from '../../data/entities/DictRule';
import { HighlightTagRule } from '../../data/entities/HighlightTagRule';
import { BusMap, BusHandler, BusMethodSpec, BusOkFn, BusErrorFn, arktsCodeOf, errorMessageOf, paramString, paramInt } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

function replaceRuleRow(rule: ReplaceRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', rule.id);
  row.set('name', rule.name);
  row.set('group', rule.group);
  row.set('pattern', rule.pattern);
  row.set('replacement', rule.replacement);
  row.set('scope', rule.scope);
  row.set('scopeTitle', rule.scopeTitle);
  row.set('scopeContent', rule.scopeContent);
  row.set('excludeScope', rule.excludeScope);
  row.set('isEnabled', rule.isEnabled);
  row.set('isRegex', rule.isRegex);
  row.set('timeoutMillisecond', rule.timeoutMillisecond);
  row.set('order', rule.order);
  return row;
}

function txtTocRuleRow(rule: TxtTocRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', rule.id);
  row.set('name', rule.name);
  row.set('chapterRule', rule.chapterRule);
  row.set('volumeRule', rule.volumeRule);
  row.set('example', rule.example);
  row.set('serialNumber', rule.serialNumber);
  row.set('enable', rule.enable);
  return row;
}

function dictRuleRow(rule: DictRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('name', rule.name);
  row.set('urlRule', rule.urlRule);
  row.set('showRule', rule.showRule);
  row.set('enabled', rule.enabled);
  row.set('sortNumber', rule.sortNumber);
  return row;
}

function highlightTagRuleRow(rule: HighlightTagRule): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', rule.id);
  row.set('title', rule.title);
  row.set('pattern', rule.pattern);
  row.set('enabled', rule.enabled);
  row.set('order', rule.order);
  return row;
}

async function runReplaceRuleList(params: BusMap): Promise<BusMap> {
  const rules: ReplaceRule[] = await AppModule.replaceRuleRepository.flowAll();
  const rows: Array<Object> = [];
  for (let i = 0; i < rules.length; i++) {
    rows.push(replaceRuleRow(rules[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runReplaceRuleGet(params: BusMap): Promise<BusMap | null> {
  const ruleId: number = paramInt(params, 'ruleId') ?? -1;
  if (ruleId < 0) {
    throw new Error('replaceRule.get 需要非负 ruleId');
  }
  const rule: ReplaceRule | null = await AppModule.replaceRuleRepository.findById(ruleId);
  return rule === null ? null : replaceRuleRow(rule);
}

async function runTxtTocRuleList(params: BusMap): Promise<BusMap> {
  const rules: TxtTocRule[] = await AppModule.txtTocRuleRepository.flowAll();
  const rows: Array<Object> = [];
  for (let i = 0; i < rules.length; i++) {
    rows.push(txtTocRuleRow(rules[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runDictRuleList(params: BusMap): Promise<BusMap> {
  const keyword: string | null = paramString(params, 'keyword');
  const rules: DictRule[] = keyword === null ? await AppModule.dictRuleRepository.getAll()
    : await AppModule.dictRuleRepository.flowSearch(keyword);
  const rows: Array<Object> = [];
  for (let i = 0; i < rules.length; i++) {
    rows.push(dictRuleRow(rules[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runHighlightRuleList(params: BusMap): Promise<BusMap> {
  const rules: HighlightTagRule[] = await AppModule.highlightTagRuleRepository.flowAll();
  const rows: Array<Object> = [];
  for (let i = 0; i < rules.length; i++) {
    rows.push(highlightTagRuleRow(rules[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

async function runBookGroupCountByGroup(params: BusMap): Promise<BusMap> {
  const counts: Map<number, number> = await AppModule.bookGroups.countByGroup();
  const rows: Array<Object> = [];
  counts.forEach((count: number, groupId: number): void => {
    const row: BusMap = new Map<string, Object | null>();
    row.set('groupId', groupId);
    row.set('count', count);
    rows.push(row);
  });
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

class ReplaceRuleListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runReplaceRuleList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ReplaceRuleGetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runReplaceRuleGet(params).then((payload: BusMap | null): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class TxtTocRuleListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runTxtTocRuleList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class DictRuleListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runDictRuleList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class HighlightRuleListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runHighlightRuleList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class BookGroupCountHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runBookGroupCountByGroup(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

export function ruleMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'replaceRule.list', params: 'limit:int?, cursor:string?', returns: 'object(items:ReplaceRule[],total,nextCursor)', handler: new ReplaceRuleListHandler() },
    { name: 'replaceRule.get', params: 'ruleId:int', returns: 'ReplaceRule|null', handler: new ReplaceRuleGetHandler() },
    { name: 'txtTocRule.list', params: 'limit:int?, cursor:string?', returns: 'object(items:TxtTocRule[],total,nextCursor)', handler: new TxtTocRuleListHandler() },
    { name: 'dictRule.list', params: 'keyword:string?, limit:int?, cursor:string?', returns: 'object(items:DictRule[],total,nextCursor)', handler: new DictRuleListHandler() },
    { name: 'highlightRule.list', params: 'limit:int?, cursor:string?', returns: 'object(items:HighlightTagRule[],total,nextCursor)', handler: new HighlightRuleListHandler() },
    { name: 'bookGroup.countByGroup', params: '', returns: 'object(items:object(groupId,count)[],total,nextCursor)', handler: new BookGroupCountHandler() }
  ];
}
