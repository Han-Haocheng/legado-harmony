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
 * ===== 批 3a 写路径 14 点（issue #571 c 类；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | 上游依据（文件:行） | canonical |
 * |---|---|---|---|---|
 * | `replaceRule.save` | `rule:object` | `ReplaceRule` | `ui/replace/edit/ReplaceEditViewModel.kt:206-233`（findById 定新旧 :210 → 字段 :213-222 → 新规则 getNextOrder :225-227 → insert :229）+ `data/repository/ReplaceRuleRepository.kt:40-48/:56-60` | `AppModule.replaceRuleRepository`（`data/repository/ReplaceRuleRepositoryImpl.ets:57 findById` / `:62 getNextOrder` / `:67 update`）；新规则 rowid 取 `AppModule.replaceRules.insert`（`data/ReplaceRuleDaoImpl.ets:39`）；doc 依据 `ReplaceEditScreen.ets:103/:117/:119` |
 * | `replaceRule.delete` | `ruleId:int` | `{removed}` | `ui/replace/ReplaceRuleViewModel.kt:376`（delete → repository.delete）+ `data/repository/ReplaceRuleRepository.kt:62-66` | `AppModule.replaceRuleRepository`（`findById` + `:87 delete`） |
 * | `replaceRule.setEnabled` | `id:int, enabled:bool` | `ReplaceRule` | `ui/replace/ReplaceRuleViewModel.kt:373-374`（setEnabled → repository.setEnabled）+ `data/repository/ReplaceRuleRepository.kt:50-54` → `ReplaceRuleDao.kt:124-125`（updateEnabled） | `AppModule.replaceRuleRepository.setEnabled`（`:74`） |
 * | `txtTocRule.save` | `rule:object` | `TxtTocRule` | `ui/book/toc/rule/TxtTocRuleViewModel.kt:122-130`（isNew → insert/update）+ `ui/book/toc/rule/preview/TxtTocRulePreviewViewModel.kt:165-184`（名称/章节规则非空 + 正则可编译校验 :167-176 → findById → update/insert :179-184）+ `data/repository/TxtTocRuleRepository.kt:17-31` | `AppModule.txtTocRuleRepository`（`data/repository/TxtTocRuleRepositoryImpl.ets:31 insert` / `:38 update` / `:52 findById`） |
 * | `txtTocRule.delete` | `ids:number[]` | `{removed}` | `ui/book/toc/rule/TxtTocRuleViewModel.kt:142`（delSelectionByIds → deleteByIds）+ `data/repository/TxtTocRuleRepository.kt:33-36` | `AppModule.txtTocRuleRepository`（`:57 deleteByIds`） |
 * | `txtTocRule.enable` | `ids:number[], enable:bool` | `{updated}` | `ui/book/toc/rule/TxtTocRuleViewModel.kt:136-140`（enable/disableSelectionByIds → enableByIds）+ `data/repository/TxtTocRuleRepository.kt:38-42` | `AppModule.txtTocRuleRepository`（`:64 enableByIds`） |
 * | `dictRule.save` | `rule:object, originalName:string?` | `DictRule` | `ui/dict/rule/DictRuleViewModel.kt:196-200`（update/insert/replacePrimaryKey）+ `data/repository/DictRuleRepository.kt:29-51` + `data/dao/DictRuleDao.kt:52-56`（replacePrimaryKey = deleteByName + insert）；主键为 `name`（`data/entities/DictRule.kt:15-17`） | `AppModule.dictRuleRepository`（`data/repository/DictRuleRepositoryImpl.ets:42 insert` / `:52 update` / `:57 replacePrimaryKey` / `:62 findById`）；doc 依据 `DictRuleScreen.ets:71/:127/:131/:143-145` |
 * | `dictRule.delete` | `name:string` | `{removed}` | `ui/dict/rule/DictRuleViewModel.kt:200`（delete）+ `data/repository/DictRuleRepository.kt:35-39` | `AppModule.dictRuleRepository`（`:47 delete` + `:62 findById`）；doc 行写 `id:number` 与上游主键 `name:string` 冲突（`DictRule.kt:15-17`），按上游/实体主键落地见 PR |
 * | `highlightRule.save` | `rule:object` | `HighlightTagRule` | `ui/highlightTagRule/HighlightTagRuleViewModel.kt:73-79`（SaveRule isNew → insert/update）+ `:201-203` + `ui/highlightTagRule/HighlightTagRuleEditSheet.kt:56-60`（新规则 = `HighlightTagRule()`，`id` 默认 now、`order` 默认 0）+ `data/repository/HighlightTagRuleRepository.kt:21-37` | `AppModule.highlightTagRuleRepository`（`data/repository/HighlightTagRuleRepositoryImpl.ets:30 insert` / `:40 update` / `:45 findById`）；doc 依据 `HighlightTagRuleScreen.ets:264/:331-345` |
 * | `highlightRule.delete` | `id:int` | `{removed}` | `ui/highlightTagRule/HighlightTagRuleViewModel.kt:203`（delete）+ `data/repository/HighlightTagRuleRepository.kt:27-31` | `AppModule.highlightTagRuleRepository`（`findById` + `:35 delete`）；doc 依据 `HighlightTagRuleScreen.ets:378` |
 * | `highlightRule.enable` | `ids:number[], enable:bool` | `{updated}` | `ui/highlightTagRule/HighlightTagRuleViewModel.kt:177-183`（enable/disableSelectionByIds）+ `data/repository/HighlightTagRuleRepository.kt:48-60` | `AppModule.highlightTagRuleRepository`（`:56 enableByIds` / `:69 disableByIds`） |
 * | `highlightRule.moveOrder` | `ids:number[]`（新顺序） | `{moved}` | `ui/highlightTagRule/HighlightTagRuleViewModel.kt:169-175`（saveSortOrder → moveOrder）+ `data/repository/HighlightTagRuleRepository.kt:68-73`（按列表下标重写 order） | `AppModule.highlightTagRuleRepository.moveOrder`（`:89`）；doc 依据 `HighlightTagRuleScreen.ets:403` |
 * | `bookGroup.save` | `group:object` | `BookGroup` | `data/repository/BookGroupRepository.kt:21-27/:41-43` + `data/dao/BookGroupDao.kt:49/:63`（insert/update/getByID）+ `data/repository/BookGroupMutationRepository.kt:17-36`（新组 `getUnusedId` + `order = maxOrder+1`）；doc 依据 `HighlightTagRuleScreen.ets:181-210`（新建 insert 自动分配位号 / 重命名 getByID+update） | `AppModule.bookGroups`（`data/BookGroupDaoImpl.ets:49 insert` 返回分配 id / `:62 update` / `:104 getByID` / `:146 maxOrder`） |
 * | `bookGroup.delete` | `groupId:int` | `{removed}` | `data/repository/BookGroupRepository.kt:29-31`（delete）+ `data/dao/BookGroupDao.kt:66` | `AppModule.bookGroups.delete`（`data/BookGroupDaoImpl.ets:70`）；doc 依据 `HighlightTagRuleScreen.ets:245` |
 *
 * 写结果口径：`removed` = 实际删除行数；`updated`/`moved` = 命中/重排的既有行数；save 返回写入后实体全字段投影；
 * 校验失败/正则不可编译/不存在的 id（编辑路径）一律抛错走 err 信封（arktsCode 原样带 / 回退 `ARKTS_ERROR`）。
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
import { BookGroup } from '../../data/entities/BookGroup';
import { DefaultData } from '../../help/DefaultData';
import { compileRuleRegex } from '../../utils/JavaRegexCompat';
import { md5Encode16 } from '../../utils/MD5Utils';
import { Logger } from '../../utils/AppLog';
import { asBusMap, BusMap, BusHandler, BusMethodSpec, BusOkFn, BusErrorFn, arktsCodeOf, errorMessageOf,
  paramBool, paramInt, paramString } from '../BusSpec';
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

/** patch 字段读取（present 但类型不对 -> 抛错 fail-closed，不静默忽略） */
function boolField(patch: BusMap, key: string, fallback: boolean): boolean {
  if (!patch.has(key)) {
    return fallback;
  }
  const value: boolean | null = paramBool(patch, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要布尔值');
  }
  return value;
}

function intField(patch: BusMap, key: string, fallback: number): number {
  if (!patch.has(key)) {
    return fallback;
  }
  const value: number | null = paramInt(patch, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要数字');
  }
  return value;
}

function stringField(patch: BusMap, key: string, fallback: string): string {
  if (!patch.has(key)) {
    return fallback;
  }
  const value: string | null = paramString(patch, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要字符串');
  }
  return value;
}

function nullableStringField(patch: BusMap, key: string, fallback: string | null): string | null {
  if (!patch.has(key)) {
    return fallback;
  }
  const value: Object | null | undefined = patch.get(key);
  if (value === undefined) {
    return fallback;
  }
  if (value === null) {
    return null;
  }
  return String(value);
}

/** ids:number[]（缺省/非数组 -> null，由 handler 走 BUS_BAD_REQUEST；元素非数字 -> 抛错） */
function paramIntArray(params: BusMap, key: string): number[] | null {
  const value: Object | null | undefined = params.get(key);
  if (value === undefined || value === null || !(value instanceof Array)) {
    return null;
  }
  const arr: Object[] = value as Object[];
  const out: number[] = [];
  for (let i = 0; i < arr.length; i++) {
    const item: Object = arr[i];
    let parsed: number;
    if (typeof item === 'number') {
      parsed = item as number;
    } else {
      parsed = Number(item);
    }
    if (!Number.isFinite(parsed)) {
      throw new Error(key + ' 只接受数字数组');
    }
    out.push(parsed);
  }
  return out;
}

/** 去重（上游 Set<Long>/Set<String> 语义） */
function uniqueIds(ids: number[]): number[] {
  const seen: Set<number> = new Set<number>();
  const out: number[] = [];
  for (let i = 0; i < ids.length; i++) {
    if (!seen.has(ids[i])) {
      seen.add(ids[i]);
      out.push(ids[i]);
    }
  }
  return out;
}

function requirePatch(params: BusMap, key: string, method: string): BusMap {
  const map: BusMap | null = asBusMap(params.get(key));
  if (map === null) {
    throw new Error(method + ' 需要 ' + key + ' 为 Map');
  }
  return map;
}

function applyReplaceRulePatch(rule: ReplaceRule, patch: BusMap): void {
  rule.name = stringField(patch, 'name', rule.name);
  rule.group = nullableStringField(patch, 'group', rule.group);
  rule.pattern = stringField(patch, 'pattern', rule.pattern);
  rule.replacement = stringField(patch, 'replacement', rule.replacement);
  rule.scope = nullableStringField(patch, 'scope', rule.scope);
  if (patch.has('scopeTitle')) {
    rule.scopeTitle = boolField(patch, 'scopeTitle', rule.scopeTitle);
  }
  if (patch.has('scopeContent')) {
    rule.scopeContent = boolField(patch, 'scopeContent', rule.scopeContent);
  }
  rule.excludeScope = nullableStringField(patch, 'excludeScope', rule.excludeScope);
  if (patch.has('isEnabled')) {
    rule.isEnabled = boolField(patch, 'isEnabled', rule.isEnabled);
  }
  if (patch.has('isRegex')) {
    rule.isRegex = boolField(patch, 'isRegex', rule.isRegex);
  }
  if (patch.has('timeoutMillisecond')) {
    rule.timeoutMillisecond = intField(patch, 'timeoutMillisecond', rule.timeoutMillisecond);
  }
  if (patch.has('order')) {
    rule.order = intField(patch, 'order', rule.order);
  }
}

/** replaceRule.save（上游 ReplaceEditViewModel.kt:206-233；新规则 order 缺省走 getNextOrder，id 取 DAO rowid） */
async function runReplaceRuleSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap = requirePatch(params, 'rule', 'replaceRule.save');
  const repo = AppModule.replaceRuleRepository;
  const id: number = intField(patch, 'id', 0);
  let existing: ReplaceRule | null = null;
  if (id > 0) {
    existing = await repo.findById(id);
    if (existing === null) {
      throw new Error('替换规则不存在：' + id);
    }
  }
  const rule: ReplaceRule = existing === null ? new ReplaceRule({}) : existing;
  applyReplaceRulePatch(rule, patch);
  if (rule.name.trim().length === 0) {
    throw new Error('替换规则名称不能为空');
  }
  if (rule.pattern.length === 0) {
    throw new Error('替换规则匹配内容不能为空');
  }
  if (existing === null) {
    if (rule.order === -2147483648) {
      rule.order = await repo.getNextOrder();
    }
    rule.id = await AppModule.replaceRules.insert(rule);
  } else {
    await repo.update([rule]);
  }
  return replaceRuleRow(rule);
}

async function runReplaceRuleDelete(params: BusMap): Promise<BusMap> {
  const ruleId: number | null = paramInt(params, 'ruleId');
  if (ruleId === null) {
    throw new Error('replaceRule.delete 需要 ruleId');
  }
  const repo = AppModule.replaceRuleRepository;
  const rule: ReplaceRule | null = await repo.findById(ruleId);
  const payload: BusMap = new Map<string, Object | null>();
  if (rule === null) {
    payload.set('removed', 0);
    return payload;
  }
  await repo.delete(rule);
  payload.set('removed', 1);
  return payload;
}

async function runReplaceRuleSetEnabled(params: BusMap): Promise<BusMap> {
  const id: number | null = paramInt(params, 'id');
  if (id === null) {
    throw new Error('replaceRule.setEnabled 需要 id');
  }
  const enabled: boolean | null = paramBool(params, 'enabled');
  if (enabled === null) {
    throw new Error('replaceRule.setEnabled 需要 enabled 布尔值');
  }
  const repo = AppModule.replaceRuleRepository;
  const rule: ReplaceRule | null = await repo.findById(id);
  if (rule === null) {
    throw new Error('替换规则不存在：' + id);
  }
  await repo.setEnabled(id, enabled);
  rule.isEnabled = enabled;
  return replaceRuleRow(rule);
}

function txtTocRuleOf(patch: BusMap, base: TxtTocRule | null): TxtTocRule {
  const rule: TxtTocRule = base === null ? new TxtTocRule() : TxtTocRule.copyOf(base);
  if (patch.has('id')) {
    rule.id = intField(patch, 'id', rule.id);
  }
  if (patch.has('name')) {
    rule.name = stringField(patch, 'name', rule.name);
  }
  if (patch.has('chapterRule')) {
    rule.chapterRule = stringField(patch, 'chapterRule', rule.chapterRule);
  }
  if (patch.has('volumeRule')) {
    rule.volumeRule = stringField(patch, 'volumeRule', rule.volumeRule);
  }
  if (patch.has('example')) {
    rule.example = nullableStringField(patch, 'example', rule.example);
  }
  if (patch.has('serialNumber')) {
    rule.serialNumber = intField(patch, 'serialNumber', rule.serialNumber);
  }
  if (patch.has('enable')) {
    rule.enable = boolField(patch, 'enable', rule.enable);
  }
  return rule;
}

/** txtTocRule.save（上游 TxtTocRulePreviewViewModel.kt:165-184：校验非空 + 正则可编译 → findById → update/insert） */
async function runTxtTocRuleSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap = requirePatch(params, 'rule', 'txtTocRule.save');
  const repo = AppModule.txtTocRuleRepository;
  const id: number = intField(patch, 'id', 0);
  const existing: TxtTocRule | null = id !== 0 ? await repo.findById(id) : null;
  const rule: TxtTocRule = txtTocRuleOf(patch, existing);
  if (rule.id === 0) {
    rule.id = Date.now();
  }
  if (rule.name.trim().length === 0) {
    throw new Error('目录规则名称不能为空');
  }
  if (rule.chapterRule.trim().length === 0) {
    throw new Error('章节规则不能为空');
  }
  if (compileRuleRegex(rule.chapterRule) === null) {
    throw new Error('规则正则无法编译');
  }
  if (existing !== null) {
    await repo.update([rule]);
  } else {
    await repo.insert([rule]);
  }
  return txtTocRuleRow(rule);
}

async function runTxtTocRuleDelete(params: BusMap): Promise<BusMap> {
  const ids: number[] | null = paramIntArray(params, 'ids');
  if (ids === null) {
    throw new Error('txtTocRule.delete 需要 ids 为数字数组');
  }
  const repo = AppModule.txtTocRuleRepository;
  const unique: number[] = uniqueIds(ids);
  let removed: number = 0;
  for (let i = 0; i < unique.length; i++) {
    if (await repo.findById(unique[i]) !== null) {
      removed++;
    }
  }
  await repo.deleteByIds(unique);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('removed', removed);
  return payload;
}

async function runTxtTocRuleEnable(params: BusMap): Promise<BusMap> {
  const ids: number[] | null = paramIntArray(params, 'ids');
  if (ids === null) {
    throw new Error('txtTocRule.enable 需要 ids 为数字数组');
  }
  const enabled: boolean | null = paramBool(params, 'enable');
  if (enabled === null) {
    throw new Error('txtTocRule.enable 需要 enable 布尔值');
  }
  const repo = AppModule.txtTocRuleRepository;
  const unique: number[] = uniqueIds(ids);
  let updated: number = 0;
  for (let i = 0; i < unique.length; i++) {
    if (await repo.findById(unique[i]) !== null) {
      updated++;
    }
  }
  if (unique.length > 0) {
    await repo.enableByIds(unique, enabled);
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('updated', updated);
  return payload;
}

function dictRuleOf(patch: BusMap, base: DictRule | null): DictRule {
  const rule: DictRule = new DictRule();
  if (base !== null) {
    rule.name = base.name;
    rule.urlRule = base.urlRule;
    rule.showRule = base.showRule;
    rule.enabled = base.enabled;
    rule.sortNumber = base.sortNumber;
  }
  if (patch.has('name')) {
    rule.name = stringField(patch, 'name', rule.name);
  }
  if (patch.has('urlRule')) {
    rule.urlRule = stringField(patch, 'urlRule', rule.urlRule);
  }
  if (patch.has('showRule')) {
    rule.showRule = stringField(patch, 'showRule', rule.showRule);
  }
  if (patch.has('enabled')) {
    rule.enabled = boolField(patch, 'enabled', rule.enabled);
  }
  if (patch.has('sortNumber')) {
    rule.sortNumber = intField(patch, 'sortNumber', rule.sortNumber);
  }
  return rule;
}

/** dictRule.save（上游 DictRuleViewModel.kt:196-200 + DictRuleDao.kt:52-56；主键 name，改名走 replacePrimaryKey） */
async function runDictRuleSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap = requirePatch(params, 'rule', 'dictRule.save');
  const originalName: string = paramString(params, 'originalName') ?? '';
  const repo = AppModule.dictRuleRepository;
  const patchName: string = stringField(patch, 'name', '');
  const lookupName: string = originalName.length > 0 ? originalName : patchName;
  const base: DictRule | null = lookupName.length > 0 ? await repo.findById(lookupName) : null;
  const rule: DictRule = dictRuleOf(patch, base);
  if (rule.name.trim().length === 0) {
    throw new Error('词典规则名称不能为空');
  }
  if (originalName.length > 0 && originalName !== rule.name) {
    await repo.replacePrimaryKey(originalName, rule);
  } else if (base !== null) {
    await repo.update([rule]);
  } else {
    await repo.insert([rule]);
  }
  return dictRuleRow(rule);
}

async function runDictRuleDelete(params: BusMap): Promise<BusMap> {
  const name: string = paramString(params, 'name') ?? '';
  if (name.trim().length === 0) {
    throw new Error('dictRule.delete 需要 name（上游主键为 name:string）');
  }
  const repo = AppModule.dictRuleRepository;
  const rule: DictRule | null = await repo.findById(name);
  const payload: BusMap = new Map<string, Object | null>();
  if (rule === null) {
    payload.set('removed', 0);
    return payload;
  }
  await repo.delete([rule]);
  payload.set('removed', 1);
  return payload;
}

function highlightRuleOf(patch: BusMap, base: HighlightTagRule | null): HighlightTagRule {
  const rule: HighlightTagRule = new HighlightTagRule();
  if (base !== null) {
    rule.id = base.id;
    rule.title = base.title;
    rule.pattern = base.pattern;
    rule.enabled = base.enabled;
    rule.order = base.order;
  }
  if (patch.has('id')) {
    rule.id = intField(patch, 'id', rule.id);
  }
  if (patch.has('title')) {
    rule.title = stringField(patch, 'title', rule.title);
  }
  if (patch.has('pattern')) {
    rule.pattern = stringField(patch, 'pattern', rule.pattern);
  }
  if (patch.has('enabled')) {
    rule.enabled = boolField(patch, 'enabled', rule.enabled);
  }
  if (patch.has('order')) {
    rule.order = intField(patch, 'order', rule.order);
  }
  return rule;
}

/** highlightRule.save（上游 HighlightTagRuleViewModel.kt:73-79/:201-203；新规则 id=now、order 追加末尾） */
async function runHighlightRuleSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap = requirePatch(params, 'rule', 'highlightRule.save');
  const repo = AppModule.highlightTagRuleRepository;
  const id: number = intField(patch, 'id', 0);
  let existing: HighlightTagRule | null = null;
  if (id > 0) {
    existing = await repo.findById(id);
    if (existing === null) {
      throw new Error('高亮规则不存在：' + id);
    }
  }
  const rule: HighlightTagRule = highlightRuleOf(patch, existing);
  if (rule.id <= 0) {
    rule.id = Date.now();
  }
  if (rule.title.trim().length === 0 || rule.pattern.trim().length === 0) {
    throw new Error('标题与正则都不能为空');
  }
  if (existing === null) {
    if (!patch.has('order')) {
      const all: HighlightTagRule[] = await repo.flowAll();
      rule.order = all.length;
    }
    await repo.insert([rule]);
  } else {
    await repo.update([rule]);
  }
  return highlightTagRuleRow(rule);
}

async function runHighlightRuleDelete(params: BusMap): Promise<BusMap> {
  const id: number | null = paramInt(params, 'id');
  if (id === null) {
    throw new Error('highlightRule.delete 需要 id');
  }
  const repo = AppModule.highlightTagRuleRepository;
  const rule: HighlightTagRule | null = await repo.findById(id);
  const payload: BusMap = new Map<string, Object | null>();
  if (rule === null) {
    payload.set('removed', 0);
    return payload;
  }
  await repo.delete([rule]);
  payload.set('removed', 1);
  return payload;
}

async function runHighlightRuleEnable(params: BusMap): Promise<BusMap> {
  const ids: number[] | null = paramIntArray(params, 'ids');
  if (ids === null) {
    throw new Error('highlightRule.enable 需要 ids 为数字数组');
  }
  const enabled: boolean | null = paramBool(params, 'enable');
  if (enabled === null) {
    throw new Error('highlightRule.enable 需要 enable 布尔值');
  }
  const repo = AppModule.highlightTagRuleRepository;
  const unique: number[] = uniqueIds(ids);
  let updated: number = 0;
  for (let i = 0; i < unique.length; i++) {
    if (await repo.findById(unique[i]) !== null) {
      updated++;
    }
  }
  if (unique.length > 0) {
    const set: Set<number> = new Set<number>(unique);
    if (enabled) {
      await repo.enableByIds(set);
    } else {
      await repo.disableByIds(set);
    }
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('updated', updated);
  return payload;
}

async function runHighlightRuleMoveOrder(params: BusMap): Promise<BusMap> {
  const ids: number[] | null = paramIntArray(params, 'ids');
  if (ids === null) {
    throw new Error('highlightRule.moveOrder 需要 ids 为数字数组');
  }
  const repo = AppModule.highlightTagRuleRepository;
  const rules: HighlightTagRule[] = [];
  for (let i = 0; i < ids.length; i++) {
    const rule: HighlightTagRule | null = await repo.findById(ids[i]);
    if (rule === null) {
      throw new Error('高亮规则不存在：' + ids[i]);
    }
    rules.push(rule);
  }
  if (rules.length > 0) {
    await repo.moveOrder(rules);
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('moved', rules.length);
  return payload;
}

function bookGroupRow(group: BookGroup): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('groupId', group.groupId);
  row.set('groupName', group.groupName);
  row.set('cover', group.cover);
  row.set('order', group.order);
  row.set('enableRefresh', group.enableRefresh);
  row.set('show', group.show);
  row.set('bookSort', group.bookSort);
  row.set('isPrivate', group.isPrivate);
  return row;
}

/** bookGroup.save（上游 BookGroupDao insert/update/getByID + BookGroupMutationRepository.kt:17-36 新组 order=maxOrder+1） */
async function runBookGroupSave(params: BusMap): Promise<BusMap> {
  const patch: BusMap = requirePatch(params, 'group', 'bookGroup.save');
  const dao = AppModule.bookGroups;
  const groupId: number = intField(patch, 'groupId', 0);
  if (groupId > 0) {
    const existing: BookGroup | null = await dao.getByID(groupId);
    if (existing === null) {
      throw new Error('标签分组不存在：' + groupId);
    }
    if (patch.has('groupName')) {
      existing.groupName = stringField(patch, 'groupName', existing.groupName);
    }
    if (patch.has('cover')) {
      existing.cover = nullableStringField(patch, 'cover', existing.cover);
    }
    if (patch.has('order')) {
      existing.order = intField(patch, 'order', existing.order);
    }
    if (patch.has('enableRefresh')) {
      existing.enableRefresh = boolField(patch, 'enableRefresh', existing.enableRefresh);
    }
    if (patch.has('show')) {
      existing.show = boolField(patch, 'show', existing.show);
    }
    if (patch.has('bookSort')) {
      existing.bookSort = intField(patch, 'bookSort', existing.bookSort);
    }
    if (patch.has('isPrivate')) {
      existing.isPrivate = boolField(patch, 'isPrivate', existing.isPrivate);
    }
    if (existing.groupName.trim().length === 0) {
      throw new Error('标签名不能为空');
    }
    await dao.update(existing);
    return bookGroupRow(existing);
  }
  const group: BookGroup = new BookGroup();
  group.groupName = patch.has('groupName') ? stringField(patch, 'groupName', '') : '';
  if (group.groupName.trim().length === 0) {
    throw new Error('标签名不能为空');
  }
  if (patch.has('cover')) {
    group.cover = nullableStringField(patch, 'cover', null);
  }
  group.order = patch.has('order') ? intField(patch, 'order', 0) : (await dao.maxOrder()) + 1;
  group.enableRefresh = boolField(patch, 'enableRefresh', true);
  group.show = boolField(patch, 'show', true);
  group.bookSort = patch.has('bookSort') ? intField(patch, 'bookSort', -1) : -1;
  group.isPrivate = boolField(patch, 'isPrivate', false);
  group.groupId = await dao.insert(group);
  return bookGroupRow(group);
}

async function runBookGroupDelete(params: BusMap): Promise<BusMap> {
  const groupId: number | null = paramInt(params, 'groupId');
  if (groupId === null) {
    throw new Error('bookGroup.delete 需要 groupId');
  }
  const dao = AppModule.bookGroups;
  const existing: BookGroup | null = await dao.getByID(groupId);
  const payload: BusMap = new Map<string, Object | null>();
  if (existing === null) {
    payload.set('removed', 0);
    return payload;
  }
  await dao.delete(groupId);
  payload.set('removed', 1);
  return payload;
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

class ReplaceRuleSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('rule')) === null) {
      err('BUS_BAD_REQUEST', 'replaceRule.save 需要 rule 为 Map', null);
      return;
    }
    runReplaceRuleSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ReplaceRuleDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runReplaceRuleDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class ReplaceRuleSetEnabledHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runReplaceRuleSetEnabled(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class TxtTocRuleSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('rule')) === null) {
      err('BUS_BAD_REQUEST', 'txtTocRule.save 需要 rule 为 Map', null);
      return;
    }
    runTxtTocRuleSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class TxtTocRuleDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (paramIntArray(params, 'ids') === null) {
      err('BUS_BAD_REQUEST', 'txtTocRule.delete 需要 ids 为数字数组', null);
      return;
    }
    runTxtTocRuleDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class TxtTocRuleEnableHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (paramIntArray(params, 'ids') === null) {
      err('BUS_BAD_REQUEST', 'txtTocRule.enable 需要 ids 为数字数组', null);
      return;
    }
    runTxtTocRuleEnable(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class DictRuleSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('rule')) === null) {
      err('BUS_BAD_REQUEST', 'dictRule.save 需要 rule 为 Map', null);
      return;
    }
    runDictRuleSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class DictRuleDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runDictRuleDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class HighlightRuleSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('rule')) === null) {
      err('BUS_BAD_REQUEST', 'highlightRule.save 需要 rule 为 Map', null);
      return;
    }
    runHighlightRuleSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class HighlightRuleDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runHighlightRuleDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class HighlightRuleEnableHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (paramIntArray(params, 'ids') === null) {
      err('BUS_BAD_REQUEST', 'highlightRule.enable 需要 ids 为数字数组', null);
      return;
    }
    runHighlightRuleEnable(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class HighlightRuleMoveOrderHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (paramIntArray(params, 'ids') === null) {
      err('BUS_BAD_REQUEST', 'highlightRule.moveOrder 需要 ids 为数字数组', null);
      return;
    }
    runHighlightRuleMoveOrder(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class BookGroupSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('group')) === null) {
      err('BUS_BAD_REQUEST', 'bookGroup.save 需要 group 为 Map', null);
      return;
    }
    runBookGroupSave(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class BookGroupDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runBookGroupDelete(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

export function ruleMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'replaceRule.list', params: 'limit:int?, cursor:string?', returns: 'object(items:ReplaceRule[],total,nextCursor)', handler: new ReplaceRuleListHandler() },
    { name: 'replaceRule.get', params: 'ruleId:int', returns: 'ReplaceRule|null', handler: new ReplaceRuleGetHandler() },
    { name: 'replaceRule.save', params: 'rule:object', returns: 'ReplaceRule', handler: new ReplaceRuleSaveHandler() },
    { name: 'replaceRule.delete', params: 'ruleId:int', returns: 'object(removed)', handler: new ReplaceRuleDeleteHandler() },
    { name: 'replaceRule.setEnabled', params: 'id:int, enabled:bool', returns: 'ReplaceRule', handler: new ReplaceRuleSetEnabledHandler() },
    { name: 'txtTocRule.list', params: 'limit:int?, cursor:string?', returns: 'object(items:TxtTocRule[],total,nextCursor)', handler: new TxtTocRuleListHandler() },
    { name: 'txtTocRule.save', params: 'rule:object', returns: 'TxtTocRule', handler: new TxtTocRuleSaveHandler() },
    { name: 'txtTocRule.delete', params: 'ids:number[]', returns: 'object(removed)', handler: new TxtTocRuleDeleteHandler() },
    { name: 'txtTocRule.enable', params: 'ids:number[], enable:bool', returns: 'object(updated)', handler: new TxtTocRuleEnableHandler() },
    { name: 'dictRule.list', params: 'keyword:string?, limit:int?, cursor:string?', returns: 'object(items:DictRule[],total,nextCursor)', handler: new DictRuleListHandler() },
    { name: 'dictRule.save', params: 'rule:object, originalName:string?', returns: 'DictRule', handler: new DictRuleSaveHandler() },
    { name: 'dictRule.delete', params: 'name:string', returns: 'object(removed)', handler: new DictRuleDeleteHandler() },
    { name: 'highlightRule.list', params: 'limit:int?, cursor:string?', returns: 'object(items:HighlightTagRule[],total,nextCursor)', handler: new HighlightRuleListHandler() },
    { name: 'highlightRule.save', params: 'rule:object', returns: 'HighlightTagRule', handler: new HighlightRuleSaveHandler() },
    { name: 'highlightRule.delete', params: 'id:int', returns: 'object(removed)', handler: new HighlightRuleDeleteHandler() },
    { name: 'highlightRule.enable', params: 'ids:number[], enable:bool', returns: 'object(updated)', handler: new HighlightRuleEnableHandler() },
    { name: 'highlightRule.moveOrder', params: 'ids:number[]', returns: 'object(moved)', handler: new HighlightRuleMoveOrderHandler() },
    { name: 'bookGroup.countByGroup', params: '', returns: 'object(items:object(groupId,count)[],total,nextCursor)', handler: new BookGroupCountHandler() },
    { name: 'bookGroup.save', params: 'group:object', returns: 'BookGroup', handler: new BookGroupSaveHandler() },
    { name: 'bookGroup.delete', params: 'groupId:int', returns: 'object(removed)', handler: new BookGroupDeleteHandler() },
    { name: 'toc.preview', params: 'bookUrl:string, ruleId:int?', returns: 'object(chapters:object(title,url)[])', handler: new TocPreviewHandler() }
  ];
}
