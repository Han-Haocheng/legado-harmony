// cases/data-d1-api/src/scenarios.ts —— data 层批 D1（#682，A 档 5 件）重放：
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品 .ets 真身（转 .ts）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');

async function load(rel) {
  return await import(pathToFileURL(join(TREE, rel)).href);
}
const { ReturnData } = await load('entry/src/main/ets/api/ReturnData.ts');
const { ReaderWebChapter } = await load('entry/src/main/ets/api/ReaderWebChapter.ts');
const { ReplaceRuleController } = await load('entry/src/main/ets/api/controller/ReplaceRuleController.ts');
const { BookSourceController } = await load('entry/src/main/ets/api/controller/BookSourceController.ts');
const { RssSourceController } = await load('entry/src/main/ets/api/controller/RssSourceController.ts');
const { ReplaceRule } = await load('entry/src/main/ets/data/entities/ReplaceRule.ts');
const { BookSource } = await load('entry/src/main/ets/data/entities/BookSource.ts');
const { RssSource } = await load('entry/src/main/ets/data/entities/RssSource.ts');
const { state, resetAll } = await load('entry/src/main/ets/__replay__/state.ts');

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) {
    if (item.scenario === name) box = item;
  }
  if (box === undefined) {
    box = { scenario: name, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: text });
}

function nv(v: any): string {
  return v === null || v === undefined ? 'null' : String(v);
}

function base(rd: any): string {
  return 'success=' + rd.isSuccess + '|error=' + rd.errorMsg;
}

function dataStr(rd: any): string {
  return rd.data === null || rd.data === undefined ? 'null' : String(rd.data);
}

function ruleBrief(r: any): string {
  return 'id=' + r.id + '|name=' + nv(r.name) + '|group=' + nv(r.group) + '|pattern=' + nv(r.pattern) +
    '|replacement=' + nv(r.replacement) + '|scope=' + nv(r.scope) + '|scopeTitle=' + r.scopeTitle +
    '|scopeContent=' + r.scopeContent + '|excludeScope=' + nv(r.excludeScope) +
    '|isEnabled=' + r.isEnabled + '|isRegex=' + r.isRegex +
    '|timeout=' + r.timeoutMillisecond + '|order=' + r.order;
}

function bookSourceBrief(s: any): string {
  return 'url=' + s.bookSourceUrl + '|name=' + s.bookSourceName + '|order=' + s.customOrder;
}

function rssSourceBrief(s: any): string {
  return 'url=' + s.sourceUrl + '|name=' + s.sourceName + '|order=' + s.customOrder;
}

function rowsBrief(): string {
  return state.replaceRules.slice().sort((a: any, b: any) => a.order - b.order).map(ruleBrief).join(';');
}

function bookSourceRowsBrief(): string {
  return state.bookSources.slice().sort((a: any, b: any) => a.customOrder - b.customOrder).map(bookSourceBrief).join(';');
}

function rssSourceRowsBrief(): string {
  return state.rssSources.slice().sort((a: any, b: any) => a.customOrder - b.customOrder).map(rssSourceBrief).join(';');
}

// s01 ReturnData 默认值与链式 setter
{
  const d0 = new ReturnData();
  rec('s01_return_data', 'default|' + base(d0) + '|dataIsNull=' + (d0.data === null));
  const d1 = new ReturnData();
  const d1Ret = d1.setErrorMsg('boom');
  rec('s01_return_data', 'error|same=' + (d1Ret === d1) + '|' + base(d1) + '|dataIsNull=' + (d1.data === null));
  const d2 = new ReturnData();
  const d2Ret = d2.setData('hello');
  rec('s01_return_data', 'data|same=' + (d2Ret === d2) + '|' + base(d2) + '|data=' + dataStr(d2));
  const d3 = new ReturnData();
  d3.setErrorMsg('bad');
  d3.setData(7);
  rec('s01_return_data', 'clearError|' + base(d3) + '|data=' + dataStr(d3));
}

// s02 ReaderWebChapter.fromSource
{
  const blocks = [
    { kind: 'Text', value: '书名', chapterPosition: 0, isTitle: true },
    { kind: 'Paragraph', chapterPosition: 0, items: [
      { kind: 'Text', value: '你好 & <世界>' },
      { kind: 'Image', source: 'https://x/a.png?a=1&b=2' },
    ] },
    { kind: 'Html', value: '<b>粗</b>', chapterPosition: 10 },
    { kind: 'Text', value: '普通', chapterPosition: 20, isTitle: false },
    { kind: 'Paragraph', chapterPosition: 30, items: [{ kind: 'Text', value: '第二段  空格' }] },
    { kind: 'Html', value: '<i>x</i>', chapterPosition: 36 },
    { kind: 'Paragraph', chapterPosition: 40, items: [
      { kind: 'Text', value: '  multiple   spaces & <tag>\nline' },
      { kind: 'Image', source: 'q\"uote&<x>' },
    ] },
  ];
  const paragraphs = [
    { ordinal: 0, start: 0, endExclusive: 10 },
    { ordinal: 1, start: 10, endExclusive: 20 },
    { ordinal: 2, start: 30, endExclusive: 35 },
    { ordinal: 3, start: 40, endExclusive: 40 },
    { ordinal: 4, start: 45, endExclusive: 50 },
  ];
  const source = { chapterIndex: 3, title: '章节标题', blocks, characterCount: 123, semanticContent: '', paragraphs, anchorPositions: new Map() };
  const web = ReaderWebChapter.fromSource(source);
  rec('s02_reader_web_chapter', 'meta|title=' + web.title + '|count=' + web.characterCount + '|n=' + web.paragraphs.length);
  web.paragraphs.forEach((p: any, i: number) => {
    rec('s02_reader_web_chapter', 'p' + i + '|start=' + p.start + '|end=' + p.endExclusive + '|html=' + p.html);
  });
}

// s03 ReplaceRuleController
{
  resetAll();
  state.replaceRules.push(new ReplaceRule({ id: 1, name: 'r1', pattern: 'a', replacement: 'b', order: 5 }));
  state.replaceRules.push(new ReplaceRule({ id: 2, name: 'r2', pattern: 'c', replacement: 'd', order: 7 }));
  const all = await ReplaceRuleController.allRules();
  const parsedRules = JSON.parse(all.data);
  rec('s03_replace_rule', 'allRules|' + base(all) + '|rules=' + parsedRules.map(ruleBrief).join(';'));
  const saveNull = await ReplaceRuleController.saveRule(null);
  rec('s03_replace_rule', 'saveNull|' + base(saveNull) + '|dataIsNull=' + (saveNull.data === null));
  const saveBad = await ReplaceRuleController.saveRule('not-json');
  rec('s03_replace_rule', 'saveBadJson|' + base(saveBad));
  const saveArray = await ReplaceRuleController.saveRule('[]');
  rec('s03_replace_rule', 'saveArray|' + base(saveArray));
  const saveAuto = await ReplaceRuleController.saveRule('{\"id\":10,\"name\":\"auto\",\"pattern\":\"p\",\"replacement\":\"r\",\"isRegex\":false}');
  rec('s03_replace_rule', 'saveAutoOrder|' + base(saveAuto) + '|rule=' + ruleBrief(saveAuto.data) + '|rows=' + rowsBrief());
  const saveExplicit = await ReplaceRuleController.saveRule('{\"id\":11,\"name\":\"explicit\",\"pattern\":\"p2\",\"replacement\":\"r2\",\"order\":3}');
  rec('s03_replace_rule', 'saveExplicitOrder|' + base(saveExplicit) + '|rule=' + ruleBrief(saveExplicit.data) + '|rows=' + rowsBrief());
  const delNull = await ReplaceRuleController.delete(null);
  rec('s03_replace_rule', 'deleteNull|' + base(delNull));
  const delOne = await ReplaceRuleController.delete('{\"id\":1}');
  rec('s03_replace_rule', 'deleteOne|' + base(delOne) + '|rule=' + ruleBrief(delOne.data) + '|rows=' + rowsBrief());
  const testNull = await ReplaceRuleController.testRule(null);
  rec('s03_replace_rule', 'testNull|' + base(testNull));
  const testBad = await ReplaceRuleController.testRule('oops');
  rec('s03_replace_rule', 'testBadJson|' + base(testBad));
  const testNoRule = await ReplaceRuleController.testRule('{\"text\":\"abc\"}');
  rec('s03_replace_rule', 'testNoRule|' + base(testNoRule));
  const testLiteral = await ReplaceRuleController.testRule('{\"rule\":{\"pattern\":\"abc\",\"replacement\":\"X\",\"isRegex\":false},\"text\":\"abcabc-abc\"}');
  rec('s03_replace_rule', 'testLiteral|' + base(testLiteral) + '|data=' + dataStr(testLiteral));
  const testRegex = await ReplaceRuleController.testRule('{\"rule\":{\"pattern\":\"(a)(b)\",\"replacement\":\"$2$1\",\"isRegex\":true},\"text\":\"ab ab\"}');
  rec('s03_replace_rule', 'testRegex|' + base(testRegex) + '|data=' + dataStr(testRegex));
  const innerRule = JSON.stringify({ pattern: 'x', replacement: 'Y', isRegex: false });
  const testRuleBody = JSON.stringify({ rule: innerRule, text: 'xx' });
  const testRuleString = await ReplaceRuleController.testRule(testRuleBody);
  rec('s03_replace_rule', 'testRuleString|' + base(testRuleString) + '|data=' + dataStr(testRuleString));
  const testInvalid = await ReplaceRuleController.testRule('{\"rule\":{\"pattern\":\"(\",\"replacement\":\"R\",\"isRegex\":true},\"text\":\"abc\"}');
  rec('s03_replace_rule', 'testInvalidRegex|' + base(testInvalid) + '|dataIsString=' + (typeof testInvalid.data === 'string') + '|dataNonEmpty=' + (testInvalid.data.length > 0));
}

// s04 BookSourceController
{
  resetAll();
  const bsEmpty = await BookSourceController.sources();
  rec('s04_book_source', 'sourcesEmpty|' + base(bsEmpty) + '|dataIsNull=' + (bsEmpty.data === null));
  const bs1 = new BookSource(); bs1.bookSourceUrl = 'u1'; bs1.bookSourceName = '源一'; bs1.customOrder = 2; state.bookSources.push(bs1);
  const bs2 = new BookSource(); bs2.bookSourceUrl = 'u2'; bs2.bookSourceName = '源二'; bs2.customOrder = 1; state.bookSources.push(bs2);
  const bsList = await BookSourceController.sources();
  rec('s04_book_source', 'sources|' + base(bsList) + '|n=' + bsList.data.length + '|items=' + bsList.data.map(bookSourceBrief).join(';'));
  const bsSaveNull = await BookSourceController.saveSource(null);
  rec('s04_book_source', 'saveNull|' + base(bsSaveNull));
  const bsSaveBad = await BookSourceController.saveSource('{');
  rec('s04_book_source', 'saveBadJson|' + base(bsSaveBad));
  const bsSaveArray = await BookSourceController.saveSource('[]');
  rec('s04_book_source', 'saveArray|' + base(bsSaveArray));
  const bsSaveMissing = await BookSourceController.saveSource('{\"bookSourceUrl\":\"u3\"}');
  rec('s04_book_source', 'saveMissingName|' + base(bsSaveMissing));
  const bsSaveOk = await BookSourceController.saveSource('{\"bookSourceUrl\":\"u3\",\"bookSourceName\":\"源三\",\"customOrder\":3}');
  rec('s04_book_source', 'saveOk|' + base(bsSaveOk) + '|dataIsString=' + (typeof bsSaveOk.data === 'string') + '|data=' + dataStr(bsSaveOk) + '|rows=' + bookSourceRowsBrief());
  const bsSaveSourcesNull = await BookSourceController.saveSources(null);
  rec('s04_book_source', 'saveSourcesNull|' + base(bsSaveSourcesNull));
  const bsSaveSourcesBad = await BookSourceController.saveSources('nope');
  rec('s04_book_source', 'saveSourcesBadJson|' + base(bsSaveSourcesBad));
  const bsSaveSourcesEmpty = await BookSourceController.saveSources('[]');
  rec('s04_book_source', 'saveSourcesEmpty|' + base(bsSaveSourcesEmpty));
  const bsSaveSourcesMixed = await BookSourceController.saveSources('[{\"bookSourceUrl\":\"u4\",\"bookSourceName\":\"源四\",\"customOrder\":4},{\"bookSourceUrl\":\"u5\",\"bookSourceName\":\"  \",\"customOrder\":5},{\"bookSourceUrl\":\"\",\"bookSourceName\":\"源六\"},null]');
  rec('s04_book_source', 'saveSourcesMixed|' + base(bsSaveSourcesMixed) + '|ok=' + bsSaveSourcesMixed.data.map(bookSourceBrief).join(';') + '|rows=' + bookSourceRowsBrief());
  const bsGetEmpty = await BookSourceController.getSource(new Map());
  rec('s04_book_source', 'getSourceEmptyUrl|' + base(bsGetEmpty));
  const bsGetMissing = await BookSourceController.getSource(new Map([['url', ['missing']]]));
  rec('s04_book_source', 'getSourceMissing|' + base(bsGetMissing));
  const bsGetFound = await BookSourceController.getSource(new Map([['url', ['u1']]]));
  rec('s04_book_source', 'getSourceFound|' + base(bsGetFound) + '|data=' + bookSourceBrief(bsGetFound.data));
  const bsDeleteNull = await BookSourceController.deleteSources(null);
  rec('s04_book_source', 'deleteNull|' + base(bsDeleteNull) + '|dataIsNull=' + (bsDeleteNull.data === null));
  const bsDeleteBad = await BookSourceController.deleteSources('not-json');
  rec('s04_book_source', 'deleteBadJson|success=' + bsDeleteBad.isSuccess + '|hasError=' + (bsDeleteBad.errorMsg.length > 0));
  const bsDeleteOk = await BookSourceController.deleteSources('[{\"bookSourceUrl\":\"u1\"},{\"bookSourceUrl\":\"u2\"}]');
  rec('s04_book_source', 'deleteOk|' + base(bsDeleteOk) + '|data=' + dataStr(bsDeleteOk) + '|rows=' + bookSourceRowsBrief() + '|cacheDeleted=' + state.cacheDeletedKeys.join(',') + '|clearCount=' + state.cacheClearCount);
}

// s05 RssSourceController
{
  resetAll();
  const rssEmpty = await RssSourceController.sources();
  rec('s05_rss_source', 'sourcesEmpty|' + base(rssEmpty) + '|dataIsNull=' + (rssEmpty.data === null));
  const rs1 = new RssSource(); rs1.sourceUrl = 'r1'; rs1.sourceName = 'RSS一'; rs1.customOrder = 2; state.rssSources.push(rs1);
  const rs2 = new RssSource(); rs2.sourceUrl = 'r2'; rs2.sourceName = 'RSS二'; rs2.customOrder = 1; state.rssSources.push(rs2);
  const rssList = await RssSourceController.sources();
  rec('s05_rss_source', 'sources|' + base(rssList) + '|n=' + rssList.data.length + '|items=' + rssList.data.map(rssSourceBrief).join(';'));
  const rssSaveNull = await RssSourceController.saveSource(null);
  rec('s05_rss_source', 'saveNull|' + base(rssSaveNull));
  const rssSaveBad = await RssSourceController.saveSource('not-json');
  rec('s05_rss_source', 'saveBadJson|success=' + rssSaveBad.isSuccess + '|prefix=' + rssSaveBad.errorMsg.startsWith('转换源失败'));
  const rssSaveArray = await RssSourceController.saveSource('[]');
  rec('s05_rss_source', 'saveArray|success=' + rssSaveArray.isSuccess + '|prefix=' + rssSaveArray.errorMsg.startsWith('转换源失败'));
  const rssSaveMissing = await RssSourceController.saveSource('{\"sourceUrl\":\"r3\"}');
  rec('s05_rss_source', 'saveMissingName|' + base(rssSaveMissing));
  const rssSaveOk = await RssSourceController.saveSource('{\"sourceUrl\":\"r3\",\"sourceName\":\"RSS三\",\"customOrder\":3}');
  rec('s05_rss_source', 'saveOk|' + base(rssSaveOk) + '|dataIsString=' + (typeof rssSaveOk.data === 'string') + '|data=' + dataStr(rssSaveOk) + '|rows=' + rssSourceRowsBrief());
  const rssSaveSourcesNull = await RssSourceController.saveSources(null);
  rec('s05_rss_source', 'saveSourcesNull|' + base(rssSaveSourcesNull));
  const rssSaveSourcesBad = await RssSourceController.saveSources('x');
  rec('s05_rss_source', 'saveSourcesBadJson|' + base(rssSaveSourcesBad));
  const rssSaveSourcesEmpty = await RssSourceController.saveSources('[]');
  rec('s05_rss_source', 'saveSourcesEmpty|' + base(rssSaveSourcesEmpty));
  const rssSaveSourcesObject = await RssSourceController.saveSources('{}');
  rec('s05_rss_source', 'saveSourcesObject|' + base(rssSaveSourcesObject));
  const rssSaveSourcesMixed = await RssSourceController.saveSources('[{\"sourceUrl\":\"r4\",\"sourceName\":\"RSS四\",\"customOrder\":4},{\"sourceUrl\":\"r5\",\"sourceName\":\"  \",\"customOrder\":5},null,{\"sourceUrl\":\"r6\",\"sourceName\":\"RSS六\",\"customOrder\":0}]');
  rec('s05_rss_source', 'saveSourcesMixed|' + base(rssSaveSourcesMixed) + '|ok=' + rssSaveSourcesMixed.data.map(rssSourceBrief).join(';') + '|rows=' + rssSourceRowsBrief());
  const rssGetEmpty = await RssSourceController.getSource(new Map());
  rec('s05_rss_source', 'getSourceEmptyUrl|' + base(rssGetEmpty));
  const rssGetMissing = await RssSourceController.getSource(new Map([['url', ['missing']]]));
  rec('s05_rss_source', 'getSourceMissing|' + base(rssGetMissing));
  const rssGetFound = await RssSourceController.getSource(new Map([['url', ['r1']]]));
  rec('s05_rss_source', 'getSourceFound|' + base(rssGetFound) + '|data=' + rssSourceBrief(rssGetFound.data));
  const rssDeleteNull = await RssSourceController.deleteSources(null);
  rec('s05_rss_source', 'deleteNull|' + base(rssDeleteNull) + '|dataIsNull=' + (rssDeleteNull.data === null));
  const rssDeleteBad = await RssSourceController.deleteSources('nope');
  rec('s05_rss_source', 'deleteBadJson|' + base(rssDeleteBad));
  const rssDeleteOk = await RssSourceController.deleteSources('[{\"sourceUrl\":\"r1\"},{\"sourceUrl\":\"r2\"}]');
  rec('s05_rss_source', 'deleteOk|' + base(rssDeleteOk) + '|data=' + dataStr(rssDeleteOk) + '|rows=' + rssSourceRowsBrief() + '|cacheDeleted=' + state.cacheDeletedKeys.join(',') + '|clearCount=' + state.cacheClearCount);
}

const target = join(REPO, 'out', 'case', 'data-d1-api', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({
  ok: true,
  scenarios: scenarios.length,
  pages: scenarios.reduce((n: number, s: Scenario): number => n + s.pages.length, 0),
  target,
}) + '\n');
