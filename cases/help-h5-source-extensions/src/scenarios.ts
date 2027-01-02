// cases/help-h5-source-extensions/src/scenarios.ts —— 重放（help 批 H5：BookSourceExtensions）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const BSE = await import(join(ETS, 'help/source/BookSourceExtensions.ts'));
const SB = await import(join(ETS, 'service/jsengine/SourceScopeBindings.ts'));
const SSE = await import(join(ETS, 'service/jsengine/SourceScopeEvaluator.ts'));
const CM = await import(join(ETS, 'help/CacheManager.ts'));
const BS = await import(join(ETS, 'data/entities/BookSource.ts'));
const BSP = await import(join(ETS, 'data/entities/BookSourcePart.ts'));

const SourceScopeEvaluator = SSE.SourceScopeEvaluator;
const CacheManager = CM.CacheManager;
const BookSource = BS.BookSource;
const BookSourcePart = BSP.BookSourcePart;

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
let current: { scenario: string; pages: { text: string }[] } | null = null;
function rec(scenario: string, row: string): void {
  if (current === null || current.scenario !== scenario) {
    current = { scenario, pages: [] };
    scenarios.push(current);
  }
  current.pages.push({ text: row });
}
function resetAll(): void {
  CM.__resetCacheFiles();
  SourceScopeEvaluator.reset();
}
function source(url: string, exploreUrl: string | null): any {
  const s = new BookSource();
  s.bookSourceUrl = url;
  s.exploreUrl = exploreUrl;
  return s;
}
function fmtKinds(kinds: any[]): string {
  return kinds.map((k: any): string => {
    const title: string = k.title;
    if (title.startsWith('ERROR:')) return title + '=<stack>';
    return title + '=' + (k.url === null || k.url === undefined ? 'null' : k.url);
  }).join(';');
}
function keyOf(src: any): string {
  return SB.exploreKindsKey(src.bookSourceUrl, src.exploreUrl ?? '');
}
function infoMapJson(im: any): string {
  if (im === null || im === undefined) return 'null';
  const entries: string[] = [];
  im.getMap().forEach((v: string | null, k: string): void => {
    entries.push('"' + k + '":"' + (v === null ? 'null' : v) + '"');
  });
  return '{' + entries.join(',') + '}';
}

async function main(): Promise<void> {
  // s1 文本规则：A::u1 && B::u2 + 换行 C；第二次命中内存缓存（同一实例）
  {
    resetAll();
    const src = source('s1', 'A::u1&&B::u2\nC');
    const k1 = await BSE.exploreKindsOf(src);
    const k2 = await BSE.exploreKindsOf(src);
    rec('s1_text_kinds', 'kinds=' + fmtKinds(k1));
    rec('s1_text_kinds', 'count=' + k1.length);
    rec('s1_text_kinds', 'cachedSame=' + (k1 === k2));
  }

  // s2 JSON 规则：GSON 反序列化 ExploreKind 列表；第二次命中内存缓存
  {
    resetAll();
    const src = source('s2', '[{"title":"T1","url":"u1"},{"title":"T2","url":"u2"}]');
    const k1 = await BSE.exploreKindsOf(src);
    const k2 = await BSE.exploreKindsOf(src);
    rec('s2_json_kinds', 'kinds=' + fmtKinds(k1));
    rec('s2_json_kinds', 'cachedSame=' + (k1 === k2));
  }

  // s3 exploreUrl 为 null / 空串 / 纯空白 → 空列表
  {
    resetAll();
    for (const u of [null, '', '   ']) {
      const src = source('s3', u);
      const k = await BSE.exploreKindsOf(src);
      rec('s3_empty_explore', 'n=' + k.length);
    }
  }

  // s4 文本分支边界：尾随分隔符空段、无 url、前置冒号、多个冒号
  {
    resetAll();
    const cases: [string, string][] = [['trailing', 'A::B&&'], ['noUrl', 'A'], ['prefix', '::b'], ['three', 'A::B::C']];
    for (const [name, u] of cases) {
      const src = source('s4-' + name, u);
      const k = await BSE.exploreKindsOf(src);
      rec('s4_text_edges', name + '=' + fmtKinds(k));
    }
  }

  // s5 @js: 分支：求值返回 JSON 数组；jsStr 去前缀；infoMap 绑定（内容）；ACache 落 ruleStr
  {
    resetAll();
    const src = source('s5', '@js:getKinds()');
    const im = BSE.getExploreInfoMap('s5');
    im.put('k', 'v');
    SourceScopeEvaluator.result = '[{"title":"J1","url":"j1"},{"title":"J2","url":"j2"}]';
    const k = await BSE.exploreKindsOf(src);
    rec('s5_js_branch', 'kinds=' + fmtKinds(k));
    rec('s5_js_branch', 'evalCalls=' + SourceScopeEvaluator.calls.length);
    const call = SourceScopeEvaluator.calls[0];
    rec('s5_js_branch', 'jsStr=' + call.jsStr);
    rec('s5_js_branch', 'infoMapJson=' + call.infoMapJson);
    rec('s5_js_branch', 'cachedRule=' + (CacheManager.getFile(keyOf(src)) ?? 'null'));
  }

  // s6 JS 求值抛错：落 ERROR 项、不写 ACache、结果进内存缓存（重试不再求值）
  {
    resetAll();
    const src = source('s6', '@js:boom()');
    SourceScopeEvaluator.failure = 'boom';
    const k1 = await BSE.exploreKindsOf(src);
    const calls1 = SourceScopeEvaluator.calls.length;
    const k2 = await BSE.exploreKindsOf(src);
    rec('s6_js_error', 'kinds=' + fmtKinds(k1));
    rec('s6_js_error', 'evalCalls=' + calls1);
    rec('s6_js_error', 'retryCalls=' + SourceScopeEvaluator.calls.length);
    rec('s6_js_error', 'cachedRule=' + (CacheManager.getFile(keyOf(src)) ?? 'null'));
    rec('s6_js_error', 'sameAfterError=' + (k1 === k2));
  }

  // s7 exploreKindsJson + clearExploreKindsCache：清后重新求值；JSON 规则直接返回 exploreUrl
  {
    resetAll();
    const jsSrc = source('s7js', '@js:getKinds()');
    SourceScopeEvaluator.result = '[{"title":"K","url":"ku"}]';
    await BSE.exploreKindsOf(jsSrc);
    rec('s7_clear_json', 'jsonAfterEval=' + BSE.exploreKindsJsonOf(jsSrc));
    BSE.clearExploreKindsCacheOf(jsSrc);
    rec('s7_clear_json', 'jsonAfterClear=' + BSE.exploreKindsJsonOf(jsSrc));
    const again = await BSE.exploreKindsOf(jsSrc);
    rec('s7_clear_json', 'evalCallsAfterClear=' + SourceScopeEvaluator.calls.length);
    rec('s7_clear_json', 'kindsAfterClear=' + fmtKinds(again));
    const jsonSrc = source('s7json', '[{"title":"T","url":"u"}]');
    rec('s7_clear_json', 'jsonRuleExplore=' + BSE.exploreKindsJsonOf(jsonSrc));
  }

  // s8 getBookType：0 文本 / 1 音频 / 2 图片 / 3 文件 / 4 视频 / 99 其它
  {
    for (const t of [0, 1, 2, 3, 4, 99]) {
      const src = source('bt' + t, null);
      src.bookSourceType = t;
      rec('s8_book_type', 'type' + t + '=' + BSE.getBookTypeOf(src));
    }
  }

  // s9 BookSourcePart 版本（getBookSource()!! 语义：缺源抛错）
  {
    resetAll();
    const src = source('s9', 'P::p');
    const part = new BookSourcePart();
    part.bookSourceUrl = 's9';
    const lookup = async (url: string): Promise<any> => (url === 's9' ? src : null);
    const k = await BSE.exploreKindsOfPart(part, lookup);
    rec('s9_part', 'kinds=' + fmtKinds(k));
    await BSE.clearExploreKindsCacheOfPart(part, lookup);
    const k2 = await BSE.exploreKindsOfPart(part, lookup);
    rec('s9_part', 'afterClear=' + fmtKinds(k2));
    const missing = new BookSourcePart();
    missing.bookSourceUrl = 'missing';
    let threw = false;
    try {
      await BSE.exploreKindsOfPart(missing, lookup);
    } catch (e) {
      threw = true;
    }
    rec('s9_part', 'missingThrows=' + threw);
  }

  // s10 getExploreInfoMap：同 sourceUrl 同一实例；LruCache(99) 访问刷新 + 最旧淘汰
  {
    resetAll();
    const a1 = BSE.getExploreInfoMap('a');
    const a2 = BSE.getExploreInfoMap('a');
    rec('s10_info_map', 'same=' + (a1 === a2) + '|sourceUrl=' + a2.sourceUrl);
    const firsts = new Map<string, any>();
    for (let i = 0; i < 99; i++) firsts.set('u' + i, BSE.getExploreInfoMap('u' + i));
    BSE.getExploreInfoMap('u0');
    BSE.getExploreInfoMap('u99');
    const keptU0 = BSE.getExploreInfoMap('u0') === firsts.get('u0');
    const keptU2 = BSE.getExploreInfoMap('u2') === firsts.get('u2');
    const evictedU1 = BSE.getExploreInfoMap('u1') !== firsts.get('u1');
    rec('s10_info_map', 'keptU0=' + keptU0 + '|keptU2=' + keptU2 + '|evictedU1=' + evictedU1);
  }

  // s11 <js>…</js> 形态：jsStr 取 4..lastIndexOf("<")；文本结果分支
  {
    resetAll();
    const src = source('s11', '<js>bar()</js>');
    SourceScopeEvaluator.result = 'TA::ua&&TB::ub';
    const k = await BSE.exploreKindsOf(src);
    rec('s11_js_tag', 'kinds=' + fmtKinds(k));
    rec('s11_js_tag', 'jsStr=' + SourceScopeEvaluator.calls[0].jsStr);
  }

  const target = join(REPO, 'out', 'case', 'help-h5-source-extensions', 'actual.json');
  const outfs = await import('node:fs');
  outfs.mkdirSync(dirname(target), { recursive: true });
  outfs.writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: unknown[] }): number => n + s.pages.length, 0), target }) + '\n');
}
main().catch((error) => { console.error(error); process.exit(1); });
