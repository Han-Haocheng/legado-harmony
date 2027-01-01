// cases/help-h1-basics/src/scenarios.ts —— stages[1]：重放（help 批 H1 的 8 个文件）。
// 驱动逻辑与 harness/Main.kt 逐场景逐行同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts
// （prepare.mjs 从 entry/src/main/ets/** 复制并只改 import 后缀；BookSource/RssSource/SourceScopeEvaluator
//  在重放树里是边界替身，见 prepare.mjs）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

async function load(abs: string): Promise<any> {
  return import(pathToFileURL(abs).href);
}

const BC = await load(join(ETS, 'help/book/BookContent.ts'));
const CH = await load(join(ETS, 'help/book/ChapterImageCache.ts'));
const TC = await load(join(ETS, 'help/config/TagColorGenerator.ts'));
const AX = await load(join(ETS, 'help/coroutine/ActivelyCancelException.ts'));
const ID = await load(join(ETS, 'help/IntentData.ts'));
const RA = await load(join(ETS, 'help/ReplaceAnalyzer.ts'));
const MD = await load(join(ETS, 'service/localBook/import/Models.ts'));
const NSE_MOD = await load(join(ETS, 'exception/NoStackTraceException.ts'));
const BSE = await load(join(ETS, 'help/source/BaseSourceExtensions.ts'));
const AUE = await load(join(ETS, 'help/update/AppUpdateEndpoint.ts'));
const BS = await load(join(ETS, 'data/entities/BookSource.ts'));
const RSS = await load(join(ETS, 'data/entities/RssSource.ts'));
const SSE = await load(join(ETS, 'service/jsengine/SourceScopeEvaluator.ts'));

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
let current: { scenario: string; pages: { text: string }[] } | null = null;
function rec(scenario: string, row: string): void {
  if (current === null || current.scenario !== scenario) {
    current = { scenario, pages: [] };
    scenarios.push(current);
  }
  current.pages.push({ text: row });
}
function label(i: number): string {
  return 'c' + String(i + 1).padStart(2, '0');
}
function show(v: unknown): string {
  return v === null || v === undefined ? 'null' : String(v);
}
function hex8(v: number): string {
  return (v >>> 0).toString(16).padStart(8, '0');
}
const NL = String.fromCharCode(10);
const BS_CHAR = String.fromCharCode(92);

// ---------------- BookContent ----------------
{
  const a = new BC.BookContent(true, ['a', 'b'], null);
  rec('bookContent', 'c01 sameTitleRemoved=' + a.sameTitleRemoved + ';textList=' + a.textList.join('|')
    + ';rules=' + (a.effectiveReplaceRules === null ? 'null' : String(a.effectiveReplaceRules.length))
    + ';processes=' + a.effectiveContentProcesses.length
    + ';presentationNull=' + (a.presentation === null)
    + ';toString=' + a.toString().split(NL).join(BS_CHAR + 'n'));
  const b = new BC.BookContent(false, ['x'], [{}, {}], [{}], null);
  rec('bookContent', 'c02 sameTitleRemoved=' + b.sameTitleRemoved + ';textList=' + b.textList.join('|')
    + ';rules=' + (b.effectiveReplaceRules === null ? 'null' : String(b.effectiveReplaceRules.length))
    + ';processes=' + b.effectiveContentProcesses.length
    + ';presentationNull=' + (b.presentation === null)
    + ';toString=' + b.toString().split(NL).join(BS_CHAR + 'n'));
  const c = new BC.BookContent(false, [], [], [], null);
  rec('bookContent', 'c03 sameTitleRemoved=' + c.sameTitleRemoved + ';textList=' + c.textList.join('|')
    + ';rules=' + (c.effectiveReplaceRules === null ? 'null' : String(c.effectiveReplaceRules.length))
    + ';processes=' + c.effectiveContentProcesses.length
    + ';presentationNull=' + (c.presentation === null)
    + ';toString=' + c.toString().split(NL).join(BS_CHAR + 'n'));
  const d = new BC.BookContent(true, ['a', '', 'b'], null);
  rec('bookContent', 'c04 sameTitleRemoved=' + d.sameTitleRemoved + ';textList=' + d.textList.join('|')
    + ';rules=' + (d.effectiveReplaceRules === null ? 'null' : String(d.effectiveReplaceRules.length))
    + ';processes=' + d.effectiveContentProcesses.length
    + ';presentationNull=' + (d.presentation === null)
    + ';toString=' + d.toString().split(NL).join(BS_CHAR + 'n'));
}

// ---------------- ChapterImageCache ----------------
{
  const cases: [number, boolean][] = [[0, true], [0, false], [1, true], [1, false], [-1, true], [2, false]];
  cases.forEach((pair, i) => {
    rec('chapterImageCache', label(i) + ' ' + pair[0] + ',' + pair[1] + '=' + CH.isChapterImageCacheComplete(pair[0], pair[1]));
  });
}

// ---------------- TagColorGenerator ----------------
{
  const bases = ['ffff5252', 'ff6750a4', 'ff000000', 'ffffffff', 'ff808080', 'ff00ff00', 'ff0000ff', '80123456', 'ff123456'];
  bases.forEach((hex, i) => {
    const argb = parseInt(hex, 16) | 0;
    const pairs = TC.TagColorGenerator.generateTagColors(argb);
    const parts = pairs.map((p: any) => hex8(p.textColor) + '/' + hex8(p.bgColor));
    rec('tagColor', label(i) + ' base=' + hex + ';toArgb=' + hex8(argb) + ';pairs=' + parts.join(','));
  });
}

// ---------------- ActivelyCancelException ----------------
{
  const e = new AX.ActivelyCancelException();
  const same = e.fillInStackTrace() === e;
  rec('activelyCancel', 'c01 name=' + e.name + ';stackEmpty=' + (e.stack === '')
    + ';fillReturnsSelf=' + same + ';stackEmptyAfter=' + (e.stack === ''));
  try {
    throw new AX.ActivelyCancelException();
  } catch (ex: any) {
    rec('activelyCancel', 'c02 name=' + ex.name + ';stackEmpty=' + (ex.stack === ''));
  }
}

// ---------------- IntentData ----------------
{
  {
    const p = ID.IntentData.put('k1', 'v1');
    const g1 = ID.IntentData.get('k1');
    const g2 = ID.IntentData.get('k1');
    rec('intentData', 'c01 put=' + p + ';g1=' + show(g1) + ';g2=' + show(g2));
  }
  {
    const p = ID.IntentData.put('k2', null);
    const g = ID.IntentData.get('k2');
    rec('intentData', 'c02 put=' + p + ';get=' + show(g));
  }
  {
    ID.IntentData.put('k3', 1);
    const p = ID.IntentData.put('k3', 2);
    const g = ID.IntentData.get('k3');
    rec('intentData', 'c03 put=' + p + ';get=' + show(g));
  }
  rec('intentData', 'c04 get=' + show(ID.IntentData.get(null)));
  {
    const k = ID.IntentData.putData('auto');
    const numeric = /^[0-9]+$/.test(k);
    const g1 = ID.IntentData.get(k);
    const g2 = ID.IntentData.get(k);
    rec('intentData', 'c05 numeric=' + numeric + ';g1=' + show(g1) + ';g2=' + show(g2));
  }
  {
    const k = ID.IntentData.putData(null);
    const numeric = /^[0-9]+$/.test(k);
    const g = ID.IntentData.get(k);
    rec('intentData', 'c06 numeric=' + numeric + ';get=' + show(g));
  }
  {
    ID.IntentData.put('b', true);
    ID.IntentData.put('n', 42);
    const b = ID.IntentData.get('b');
    const n = ID.IntentData.get('n');
    rec('intentData', 'c07 b=' + show(b) + ';n=' + show(n));
  }
}

// ---------------- ReplaceAnalyzer ----------------
{
  const NSE = NSE_MOD.NoStackTraceException;
  function summary(rule: any, includeId: boolean): string {
    const parts: string[] = [];
    if (includeId) parts.push('id=' + rule.id);
    parts.push('name=[' + rule.name + ']');
    parts.push('group=' + (rule.group === null || rule.group === undefined ? '<null>' : rule.group));
    parts.push('pattern=[' + rule.pattern + ']');
    parts.push('replacement=[' + rule.replacement + ']');
    parts.push('scope=' + (rule.scope === null || rule.scope === undefined ? '<null>' : rule.scope));
    parts.push('scopeTitle=' + rule.scopeTitle);
    parts.push('scopeContent=' + rule.scopeContent);
    parts.push('excludeScope=' + (rule.excludeScope === null || rule.excludeScope === undefined ? '<null>' : rule.excludeScope));
    parts.push('isEnabled=' + rule.isEnabled);
    parts.push('isRegex=' + rule.isRegex);
    parts.push('timeout=' + rule.timeoutMillisecond);
    parts.push('order=' + rule.order);
    return parts.join(';');
  }
  function failClass(e: any): string {
    if (e instanceof NSE && e.message === '格式不对') return 'FAIL_FORMAT';
    return 'FAIL_OTHER';
  }
  function ruleOutcome(json: string, includeId: boolean): string {
    try {
      return summary(RA.ReplaceAnalyzer.jsonToReplaceRule(json), includeId);
    } catch (e) {
      return failClass(e);
    }
  }
  function rulesOutcome(json: string, includeIds: boolean): string {
    try {
      const rules = RA.ReplaceAnalyzer.jsonToReplaceRules(json);
      if (rules.length === 0) return 'count=0';
      const parts = rules.map((r: any, i: number) => 'r' + (i + 1) + ':' + summary(r, includeIds));
      return 'count=' + rules.length + ';' + parts.join('|');
    } catch (e) {
      return failClass(e);
    }
  }
  rec('jsonToReplaceRule', 'c01 ' + ruleOutcome(JSON.stringify({ id: 7, name: 'n1', group: 'g1', pattern: 'abc', replacement: 'xyz', scope: 'title', scopeTitle: true, scopeContent: false, excludeScope: 'ex', isEnabled: false, isRegex: false, timeoutMillisecond: 1500, order: 3 }), true));
  rec('jsonToReplaceRule', 'c02 ' + ruleOutcome(JSON.stringify({ pattern: 'abc' }), false));
  rec('jsonToReplaceRule', 'c03 ' + ruleOutcome(JSON.stringify({ id: 9, pattern: '' }), true));
  rec('jsonToReplaceRule', 'c04 ' + ruleOutcome(JSON.stringify({ id: 5, regex: '\\d+', replaceSummary: 'num', replacement: '#', isRegex: true, useTo: 'content', enable: true, serialNumber: 2 }), true));
  rec('jsonToReplaceRule', 'c05 ' + ruleOutcome(JSON.stringify({ regex: 'abc', replaceSummary: 'n', replacement: 'r' }), false));
  rec('jsonToReplaceRule', 'c06 ' + ruleOutcome(JSON.stringify({ id: 5, replaceSummary: 'n' }), true));
  rec('jsonToReplaceRule', 'c07 ' + ruleOutcome('{not json', true));
  rec('jsonToReplaceRule', 'c08 ' + ruleOutcome('', true));
  rec('jsonToReplaceRule', 'c09 ' + ruleOutcome('null', true));
  rec('jsonToReplaceRule', 'c10 ' + ruleOutcome(JSON.stringify([{ pattern: 'a' }]), true));

  rec('jsonToReplaceRules', 'c01 ' + rulesOutcome(JSON.stringify([{ id: 1, pattern: 'a', isRegex: false, name: 'n1' }, { id: 2, pattern: 'b', replacement: 'B' }]), true));
  rec('jsonToReplaceRules', 'c02 ' + rulesOutcome(JSON.stringify([{ id: 1, pattern: 'a' }, { id: 2, pattern: '(unclosed' }, { id: 3, pattern: 'x|' }]), true));
  rec('jsonToReplaceRules', 'c03 ' + rulesOutcome('[]', true));
  rec('jsonToReplaceRules', 'c04 ' + rulesOutcome(JSON.stringify({ pattern: 'a' }), true));
  rec('jsonToReplaceRules', 'c05 ' + rulesOutcome(JSON.stringify([{ id: 1, regex: 'a', isRegex: true, enable: true }]), true));
  rec('jsonToReplaceRules', 'c06 ' + rulesOutcome(JSON.stringify([{ id: 1, pattern: '' }]), true));
}

// ---------------- BaseSourceExtensions ----------------
{
  const calls: string[] = SSE.sourceScopeCalls;
  function makeBook(lib: string | null): any {
    const b = new BS.BookSource();
    b.jsLib = lib;
    return b;
  }
  function makeRss(lib: string | null): any {
    const r = new RSS.RssSource();
    r.jsLib = lib;
    return r;
  }
  function scopeCase(id: string, src: any, withLast: boolean): string {
    const res = BSE.getShareScope(src, null);
    const last = calls.length > 0 ? calls[calls.length - 1] : null;
    const base = id + ':res=' + (res === null ? 'null' : 'non-null');
    return withLast ? base + ';last=[' + (last === null ? '<null>' : last) + ']' : base;
  }
  rec('baseSourceExtensions', 'c01 ' + scopeCase('send(null)', makeBook(null), false));
  rec('baseSourceExtensions', 'c02 ' + scopeCase('send(empty)', makeBook(''), false));
  rec('baseSourceExtensions', 'c03 ' + scopeCase('send(blank)', makeBook('   '), false));
  rec('baseSourceExtensions', 'c04 ' + scopeCase('send(js1)', makeBook('var a=1'), true));
  rec('baseSourceExtensions', 'c05 ' + scopeCase('sendRss(js2)', makeRss('var b=2'), true));
  rec('baseSourceExtensions', 'c06 getSourceType(book)=' + BSE.getSourceType(makeBook(null)));
  rec('baseSourceExtensions', 'c07 getSourceType(rss)=' + BSE.getSourceType(makeRss(null)));
  let typeText = 'ERROR';
  try {
    typeText = String(BSE.getSourceType({ jsLib: null }));
  } catch (e) {
    typeText = 'ERROR';
  }
  rec('baseSourceExtensions', 'c08 getSourceType(unknown)=' + typeText);
}

// ---------------- AppUpdateEndpoint ----------------
{
  const E = AUE.AppUpdateEndpoint;
  rec('appUpdateEndpoint', 'c01 auto=' + E.AUTO.manifestUrls('owner/repo', 'stable').join('|'));
  rec('appUpdateEndpoint', 'c02 github=' + E.GITHUB.manifestUrls('owner/repo', 'beta').join('|'));
  rec('appUpdateEndpoint', 'c03 mirror=' + E.MIRROR.manifestUrls('owner/repo', 'stable').join('|'));
  rec('appUpdateEndpoint', 'c04 api=' + E.AUTO.usesGitHubApi + ',' + E.GITHUB.usesGitHubApi + ',' + E.MIRROR.usesGitHubApi);
  rec('appUpdateEndpoint', 'c05 of=' + [null, 'auto', 'github', 'mirror', 'bogus', ''].map((v: any) => E.of(v).value).join(','));
  const gh = AUE.githubManifestUrl('a/b', 'beta');
  rec('appUpdateEndpoint', 'c06 githubUrl=' + gh + ';mirror=' + AUE.mirrorUrl(gh) + ';idem=' + (AUE.mirrorUrl(AUE.mirrorUrl(gh)) === AUE.mirrorUrl(gh)) + ';prefix=' + AUE.UPDATE_MIRROR_PREFIX);
  rec('appUpdateEndpoint', 'c07 values=' + E.AUTO.value + ',' + E.GITHUB.value + ',' + E.MIRROR.value);
}

const target = join(REPO, 'out', 'case', 'help-h1-basics', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({
  ok: true,
  scenarios: scenarios.length,
  pages: scenarios.reduce((n: number, s: { scenario: string; pages: { text: string }[] }): number => n + s.pages.length, 0),
  target,
}) + '\n');
