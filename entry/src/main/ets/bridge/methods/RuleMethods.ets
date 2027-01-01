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
 * | `toc.preview` | `bookUrl:string, ruleId?:number` | `{chapters:[{title,url}]}`（规则现算，不落库） | `AppModule.book.getBook(bookUrl)` + `AppModule.txtTocRuleRepository.all()`（空表先 `insert(DefaultData.txtTocRules())`）+ 本地正文按 `compileRuleRegex(chapterRule)` 试算（同 `TxtTocRulePreviewScreen.ets:111/122-126/175-206` 的 load + previewOf） | `ui/book/toc/rule/preview/TxtTocRulePreviewViewModel.kt:98-124`（loadRules：getBook + getAllRules）、`:221-229`（getAllRules：空表插 DefaultData.txtTocRules，过滤空规则并按 serialNumber 排序）、`:145-160`（computePreview：非法正则 0 章、chapters 取前 500）、`:231-272`（analyzeWithPattern：逐 match 收标题，总数不封顶、标题最多 500）+ `help/DefaultData.kt:79`（txtTocRules）+ `model/localBook/TextFile.kt:104-108`（章节 url = `md5Encode16(originName + index + title)`） |
 *
 * 纯投影：a 类 6 点只读既有 DAO/仓储；b 类 `toc.preview` 规则现算不落库（`txtTocRuleRepository.insert` 仅沿用上游
 * 空表落内置默认规则的既有兜底，同 `TxtTocRulePreviewScreen.ets:122-128`）。
 *
 * `toc.preview` 口径：
 *   - `ruleId` 给了：按 id 在规则表里找（找不到 fail-closed 抛错），用该规则的 `chapterRule` 试算；
 *   - `ruleId` 缺省：用 `book.tocUrl`（当前生效规则，同屏幕 `currentTocRegex || book.tocUrl`）；`book.tocUrl` 为空时
 *     取规则表第一条非空 `chapterRule`（表已按 serialNumber 升序，同上游 `sortedBy { serialNumber }`）。
 *   - 正文读取：一次读入上限 32MB（同屏幕 `MAX_READ_BYTES`；超限只预览前 32MB，规则命中可能少于真实值），
 *     charset 取 `book.charset`，解码失败回落 utf-8（同屏幕 `readText`）。
 *   - 章名 = 正则 match[0].trim()（空命中丢弃，最多 500 条，与上游 `chapters.take(500)` 同顶）；
 *     `url` = `md5Encode16(book.originName + index + title)`（同上游 TextFile.kt:107；`index` 为命中序号，
 *     与落库章节 `chapter.index` 同口径）。正则编译失败返回空 chapters（同上游 `PatternSyntaxException` → 0 章）。
 */

import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { TxtTocRule } from '../../data/entities/TxtTocRule';
import { DictRule } from '../../data/entities/DictRule';
import { HighlightTagRule } from '../../data/entities/HighlightTagRule';
import { DefaultData } from '../../help/DefaultData';
import { compileRuleRegex } from '../../utils/JavaRegexCompat';
import { md5Encode16 } from '../../utils/MD5Utils';
import { Logger } from '../../utils/AppLog';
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

const TOC_PREVIEW_MAX_READ_BYTES: number = 32 * 1024 * 1024;
const TOC_PREVIEW_MAX_TITLES: number = 500;
const TOC_PREVIEW_MAX_MATCHES: number = 100000;

/** 正文一次读入（同 TxtTocRulePreviewScreen.readText：上限 32MB、book.charset、解码失败回落 utf-8） */
async function readTocPreviewText(book: Book): Promise<string> {
  const file = await fileIo.open(book.bookUrl, fileIo.OpenMode.READ_ONLY);
  try {
    const stat = await fileIo.stat(file.fd);
    const size: number = Math.min(stat.size, TOC_PREVIEW_MAX_READ_BYTES);
    if (size <= 0) {
      return '';
    }
    const buffer: ArrayBuffer = new ArrayBuffer(size);
    const read: number = await fileIo.read(file.fd, buffer, { offset: 0, length: size });
    const bytes: Uint8Array = new Uint8Array(buffer.slice(0, read));
    const charset: string = book.charset === null || book.charset.length === 0 ? 'utf-8' : book.charset;
    try {
      return util.TextDecoder.create(charset).decodeToString(bytes);
    } catch (decodeError) {
      Logger.warn('toc.preview charset ' + charset + ' failed, fallback utf-8');
      return util.TextDecoder.create('utf-8').decodeToString(bytes);
    }
  } finally {
    await fileIo.close(file);
  }
}

function tocPreviewChapters(book: Book, chapterRule: string, text: string): Array<Object> {
  const pattern: RegExp | null = compileRuleRegex(chapterRule);
  if (pattern === null) {
    return [];
  }
  const rows: Array<Object> = [];
  let count: number = 0;
  try {
    pattern.lastIndex = 0;
    let match = pattern.exec(text);
    while (match !== null) {
      const title: string = match[0].trim();
      if (title.length > 0) {
        if (rows.length < TOC_PREVIEW_MAX_TITLES) {
          const row: BusMap = new Map<string, Object | null>();
          row.set('title', title);
          row.set('url', md5Encode16(book.originName + count.toString() + title));
          rows.push(row);
        }
        count++;
      }
      if (match.index === pattern.lastIndex) {
        pattern.lastIndex = pattern.lastIndex + 1;
      }
      if (count > TOC_PREVIEW_MAX_MATCHES) {
        break;
      }
      match = pattern.exec(text);
    }
  } catch (error) {
    Logger.warn('toc.preview scan failed: ' + (error as Error).message);
    return [];
  }
  return rows;
}

async function runTocPreview(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('toc.preview 需要 bookUrl');
  }
  const book: Book | null = await AppModule.book.getBook(bookUrl);
  if (book === null) {
    throw new Error('toc.preview 找不到书：' + bookUrl);
  }
  let rules: TxtTocRule[] = await AppModule.txtTocRuleRepository.all();
  if (rules.length === 0) {
    await AppModule.txtTocRuleRepository.insert(DefaultData.txtTocRules());
    rules = await AppModule.txtTocRuleRepository.all();
  }
  let chapterRule: string = '';
  const rawRuleId: Object | null | undefined = params.get('ruleId');
  if (rawRuleId !== undefined && rawRuleId !== null) {
    const ruleId: number | null = paramInt(params, 'ruleId');
    if (ruleId === null) {
      throw new Error('toc.preview ruleId 非法');
    }
    let found: TxtTocRule | null = null;
    for (let i = 0; i < rules.length; i++) {
      if (rules[i].id === ruleId) {
        found = rules[i];
        break;
      }
    }
    if (found === null) {
      throw new Error('toc.preview 找不到规则：' + ruleId.toString());
    }
    chapterRule = found.chapterRule;
  } else if (book.tocUrl.trim().length > 0) {
    chapterRule = book.tocUrl;
  } else {
    for (let i = 0; i < rules.length; i++) {
      if (rules[i].chapterRule.trim().length > 0) {
        chapterRule = rules[i].chapterRule;
        break;
      }
    }
  }
  if (chapterRule.trim().length === 0) {
    throw new Error('toc.preview 没有可用目录规则');
  }
  const text: string = await readTocPreviewText(book);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('chapters', tocPreviewChapters(book, chapterRule, text));
  return payload;
}

class TocPreviewHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runTocPreview(params).then((payload: BusMap): void => { ok(payload); })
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
    { name: 'bookGroup.countByGroup', params: '', returns: 'object(items:object(groupId,count)[],total,nextCursor)', handler: new BookGroupCountHandler() },
    { name: 'toc.preview', params: 'bookUrl:string, ruleId:int?', returns: 'object(chapters:object(title,url)[])', handler: new TocPreviewHandler() }
  ];
}
