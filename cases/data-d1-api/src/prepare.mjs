#!/usr/bin/env node
// cases/data-d1-api/src/prepare.mjs —— data 层批 D1（#682，A 档 5 件：ReturnData / ReaderWebChapter /
// ReplaceRuleController / BookSourceController / RssSourceController）准备阶段：
//   1) 产品依赖显式钉（#459 钉形①）；
//   2) 上游闭包 = pin 2e2c63c3 的 5 个目标 Kotlin 文件（git blob 就位到 refs/data-d1-api/closure）；
//   3) 产品 .ets（5 目标 + 其直接依赖的产品文件）按原目录树转成 .ts 放进 cases/data-d1-api/.tmp/tree；
//   4) 重放边界 stub（AppModule 假 DAO / CacheManager / DomBridge / BookSource 的静态依赖）只写进 .tmp/tree。
// fail-closed：产品钉漂移、pin commit 读不到、被测文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';

function fail(message) {
  process.stderr.write('prepare(data-d1-api): ' + message + '\n');
  process.exit(2);
}

const PINS = [
  ['entry/src/main/ets/api/ReturnData.ets', 'f8aae973d96310312566824e6e823ab5941b205e716869392b252b74ab5489e5'],
  ['entry/src/main/ets/api/ReaderWebChapter.ets', 'd7a16355455e67ad1d879d632fc8d916515da86da7c4974dfacbf2a8038731fc'],
  ['entry/src/main/ets/api/controller/ReplaceRuleController.ets', 'f566d297a0a37eb4cefee5c19425633447d0a7b050781dbb0a65f8d9889594c1'],
  ['entry/src/main/ets/api/controller/BookSourceController.ets', '8624e2048927adad22e3e8193779f742222534ba87d9a5b3a0aafa6bca500c25'],
  ['entry/src/main/ets/api/controller/RssSourceController.ets', '1870d19de9cca1ce9988f875d6d78005c45b6719021589624b56ded4830f33f1'],
  ['entry/src/main/ets/lib/jsoup/Dom.ets', 'e4e0a4776a4b0b2d583fd374944bcdc4758632082c4552f62be3fc5c8c56118b'],
  ['entry/src/main/ets/service/source/engine/Utils.ets', '3a099f5b40a57b30a7fb57aab254d3e54aece456f16d9d8964e2fbec05fbe8d9'],
  ['entry/src/main/ets/utils/ReplaceRuleEngine.ets', '4a9b427bdeee9c09b83b3344cf5092ad77a073026f39a035709598d9f6deda51'],
  ['entry/src/main/ets/utils/JavaRegexCompat.ets', 'f7948506c8b6288d9aeadb28ca8facec57e9bcea270d460da141671a8b6d4cec'],
  ['entry/src/main/ets/utils/ThrowableExtensions.ets', '0839e65dd7d3b9fcbf3a5afed0f29bc325bcae93eca5eecf4674ffed8af4a1ce'],
  ['entry/src/main/ets/utils/RegexDeadlineSequence.ets', '1944423d66c473873f14f7576654aade8d6b4f853fe30622c135565aeda5aee4'],
  ['entry/src/main/ets/exception/RegexTimeoutException.ets', 'ef8bd2c7e8ac353b375db0ba19dc1899f7bb0e2208af7cda9e89e0344ca99f69'],
  ['entry/src/main/ets/help/http/IOException.ets', 'a4586c1280b74cc450a52f1dee79b4bf648ea8dead89016f15335c7bfffd1e73'],
  ['entry/src/main/ets/data/entities/ReplaceRule.ets', '15bbb3ab2f2853b58b353760f1de57804f8f88751c9693a7dcfe3a7f86249fe4'],
  ['entry/src/main/ets/data/entities/BookSource.ets', 'f9de13613d6bbd6a622e86dec52aad8040d65471a4b20a179216f826b4180c6a'],
  ['entry/src/main/ets/data/entities/rule/RuleJson.ets', '69a65a224b6eee5eb68a805dd589abb4dadbbd9302f365510f0bc12b22259b73'],
  ['entry/src/main/ets/data/entities/rule/BookListRule.ets', 'e99b62d2128d829a0221cf1c4d60e3049b8cbdb872475860a2d6aff5135970b5'],
  ['entry/src/main/ets/data/entities/rule/SearchRule.ets', '3a0b655aa28eed68cccb6e81b63d64d8dbcc471102b396b9a4233f0810a2d274'],
  ['entry/src/main/ets/data/entities/rule/ExploreRule.ets', '5caec0f7ac1e92941d2304551596267a28f6fc0e3587b9b85104708705032afe'],
  ['entry/src/main/ets/data/entities/rule/BookInfoRule.ets', '62f365e39dfe8fe576b17bbc49934f44de43b21e26a69607993ef3292e1493d3'],
  ['entry/src/main/ets/data/entities/rule/TocRule.ets', 'cb68bf443cea9cb552353bf9bcf7d3ae69dfd176f92a4d7bc1bc4966390dcae2'],
  ['entry/src/main/ets/data/entities/rule/ContentRule.ets', '5256749bcb45d3af837d9a78ddd3c35c4a87a9de25b6845cbea3fc30a4aea535'],
  ['entry/src/main/ets/data/entities/rule/ReviewRule.ets', 'f45fa5148d53691cd2db642900821f4b361b6a61ef99d887bfb63e5b6abf4766'],
  ['entry/src/main/ets/data/entities/rule/ExploreKind.ets', '8647432c0346b953f48c8d68f87cd7af373ab7555b1ddc934c2dd9c7ed15d24d'],
  ['entry/src/main/ets/data/entities/rule/FlexChildStyle.ets', '1cc6829e840595c8cc8e8ea781805e5667f9b95275a9e9ec6eb329354cdc3a1c'],
  ['entry/src/main/ets/data/entities/Cache.ets', '96ab8670d81d1ee08cff9ba3e126b5dd521310f2e5816466ab57a03f5503750c'],
  ['entry/src/main/ets/data/entities/RssSource.ets', 'adee434d929d696b3fdcf03167b5ba42daad877869e3bd85e81794872f1ac110'],
  ['entry/src/main/ets/data/repository/RssSourceJson.ets', '9705fa4c9e6ed74b4f051b3d326b428c7e9ce23cd068231264ad96936b1f88d4'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const ENTRIES = [
  'api/ReturnData.kt',
  'api/ReaderWebChapter.kt',
  'api/controller/ReplaceRuleController.kt',
  'api/controller/BookSourceController.kt',
  'api/controller/RssSourceController.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'data-d1-api/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/data-d1-api/closure')) {
  fail('闭包路径不在 refs 下或不含 data-d1-api/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of ENTRIES) {
  const upstreamRel = 'app/src/main/java/io/legado/app/' + entry;
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + upstreamRel], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + upstreamRel + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const target = resolve(closure, upstreamRel);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry: upstreamRel, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const treeFile = (rel) => resolve(tree, rel.replace(/\.ets$/, '.ts'));
function rewriteImports(rel, text, interfaceNames) {
  let out = text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, spec) => {
    let next = spec;
    if (next.endsWith('.ets')) next = next.slice(0, -4) + '.ts';
    else if (next.endsWith('.js')) next = next.slice(0, -3) + '.ts';
    else if (!next.endsWith('.ts')) next += '.ts';
    return pre + q + next + q;
  });
  out = out.replace(/^import\s*\{([^}]+)\}\s*from\s*(['"][^'"]+['"]);/gm, (m, names, fromPart) => {
    const list = names.split(',').map((s) => s.trim()).filter(Boolean);
    const types = list.filter((n) => interfaceNames.has(n));
    const values = list.filter((n) => !interfaceNames.has(n));
    const parts = [];
    if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + fromPart + ';');
    if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + fromPart + ';');
    return parts.join('\n');
  });
  return out;
}
const COPIED = PINS.map(([rel]) => rel);
const sourceTexts = new Map();
const interfaceNames = new Set(['DomNode', 'CacheDao']);
for (const rel of COPIED) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('产品文件缺失：' + rel);
  const text = readFileSync(from, 'utf8');
  sourceTexts.set(rel, text);
  for (const m of text.matchAll(/export\s+(?:abstract\s+)?interface\s+(\w+)/g)) interfaceNames.add(m[1]);
}
for (const rel of COPIED) {
  const to = treeFile(rel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, rewriteImports(rel, sourceTexts.get(rel), interfaceNames), 'utf8');
}

const STUBS = new Map();
STUBS.set('entry/src/main/ets/__replay__/state.ts', [
  '// case 替身：内存状态（与 Kotlin harness 的 appDb 假 DAO 同语义）。',
  'export const state = { replaceRules: [], bookSources: [], rssSources: [], cacheDeletedKeys: [], cacheClearCount: 0 };',
  'export function resetAll(): void {',
  '  state.replaceRules.length = 0;',
  '  state.bookSources.length = 0;',
  '  state.rssSources.length = 0;',
  '  state.cacheDeletedKeys.length = 0;',
  '  state.cacheClearCount = 0;',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/di/AppModule.ts', [
  "// case 替身：AppModule 的假 DAO（product 控制器的数据边界；与 Kotlin harness 的 appDb 假 DAO 同语义）。",
  "import { state } from '../__replay__/state.ts';",
  "export const AppModule = {",
  "  replaceRules: {",
  "    async getAll(): Promise<any[]> { return state.replaceRules.slice().sort((a: any, b: any) => a.order - b.order); },",
  "    async maxOrder(): Promise<number> {",
  "      let max: number | null = null;",
  "      for (const r of state.replaceRules) if (max === null || r.order > max) max = r.order;",
  "      return max === null ? 0 : max;",
  "    },",
  "    async insert(rule: any): Promise<number> {",
  "      state.replaceRules.splice(0, state.replaceRules.length, ...state.replaceRules.filter((r: any) => r.id !== rule.id));",
  "      state.replaceRules.push(rule);",
  "      return 0;",
  "    },",
  "    async delete(id: number): Promise<void> {",
  "      state.replaceRules.splice(0, state.replaceRules.length, ...state.replaceRules.filter((r: any) => r.id !== id));",
  "    },",
  "  },",
  "  bookSources: {",
  "    async getAll(): Promise<any[]> { return state.bookSources.slice().sort((a: any, b: any) => a.customOrder - b.customOrder); },",
  "    async getBookSource(key: string): Promise<any | null> { return state.bookSources.find((s: any) => s.bookSourceUrl === key) ?? null; },",
  "    async upsert(source: any): Promise<boolean> {",
  "      state.bookSources.splice(0, state.bookSources.length, ...state.bookSources.filter((s: any) => s.bookSourceUrl !== source.bookSourceUrl));",
  "      state.bookSources.push(source);",
  "      return true;",
  "    },",
  "    async delete(key: string): Promise<void> {",
  "      state.bookSources.splice(0, state.bookSources.length, ...state.bookSources.filter((s: any) => s.bookSourceUrl !== key));",
  "    },",
  "  },",
  "  rssSources: {",
  "    async flowAll(): Promise<any[]> { return state.rssSources.slice().sort((a: any, b: any) => a.customOrder - b.customOrder); },",
  "    async getByKey(key: string): Promise<any | null> { return state.rssSources.find((s: any) => s.sourceUrl === key) ?? null; },",
  "    async insertSources(sources: any[]): Promise<void> {",
  "      for (const s of sources) { state.rssSources.splice(0, state.rssSources.length, ...state.rssSources.filter((x: any) => x.sourceUrl !== s.sourceUrl)); state.rssSources.push(s); }",
  "    },",
  "    async deleteSources(sources: any[]): Promise<void> {",
  "      for (const s of sources) {",
  "        state.rssSources.splice(0, state.rssSources.length, ...state.rssSources.filter((x: any) => x.sourceUrl !== s.sourceUrl));",
  "        state.cacheDeletedKeys.push(s.sourceUrl);",
  "      }",
  "    },",
  "  },",
  "  cache: {",
  "    async deleteSourceVariables(key: string): Promise<void> { state.cacheDeletedKeys.push(key); },",
  "  },",
  "};",
].join('\n'));
STUBS.set('entry/src/main/ets/help/CacheManager.ts', [
  '// case 替身：上游 AppCacheManager.clearSourceVariables 只记调用次数；CacheManager 供 BookSource 静态加载。',
  "import { state } from '../__replay__/state.ts';",
  'export class AppCacheManager { static clearSourceVariables(): void { state.cacheClearCount++; } }',
  'export class CacheManager {',
  '  static getFile(_key: string): string | null { return null; }',
  '  static putFile(_key: string, _value: string, _saveTime: number): void {}',
  '  static delete(_key: string): void {}',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/utils/AppLog.ts', [
  '// case 替身：Logger 静默。',
  'export class Logger {',
  '  static error(_message: string): void {}',
  '  static warn(_message: string): void {}',
  '  static info(_message: string): void {}',
  '  static debug(_message: string): void {}',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/source/BookSourceExtensions.ts', [
  '// case 替身：BookSource 静态加载依赖（BookSource 的 exploreKinds/clearExploreKindsCache 改委托 help/source/BookSourceExtensions；本案不触及 exploreKinds）。',
  'export async function exploreKindsOf(_source: any): Promise<any[]> { return []; }',
  'export function clearExploreKindsCacheOf(_source: any): void {}',
].join('\n'));
STUBS.set('entry/src/main/ets/service/jsengine/SourceScopeBindings.ts', [
  '// case 替身：BookSource 静态加载依赖（本案不触及 exploreKinds）。',
  "export function exploreKindsKey(_url: string, _exploreUrl: string): string { return 'k'; }",
  "export function extractExploreJsStr(_exploreUrl: string): string { return ''; }",
].join('\n'));
STUBS.set('entry/src/main/ets/service/jsengine/SourceScopeEvaluator.ts', [
  '// case 替身：BookSource 静态加载依赖。',
  'export class SourceScopeEvaluator { static evalSourceJs(_jsLib: string | null, _url: string, _info: string, _js: string): Object | null { return null; } }',
].join('\n'));
STUBS.set('entry/src/main/ets/data/dao/CacheDao.ts', [
  '// case 替身：BookSource 静态类型依赖。',
  'export interface CacheDao {}',
].join('\n'));
STUBS.set('entry/src/main/ets/utils/StringExtensions.ts', [
  '// case 替身：RssSource 静态加载依赖（本案不触及 addGroup/removeGroup 的分组切分）。',
  'export function splitNotBlankRegex(value: string, regex: RegExp, _limit: number = 0): string[] {',
  '  return value.split(regex).map((s) => s.trim()).filter((s) => s.length > 0);',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/lib/jsoup/lib/DomBridge.ts', [
  '// case 替身：Dom.outerHtmlOf 的合成节点序列化不需要真实 htmlparser2；只提供类型与空解析入口。',
  'export interface DomNode {',
  '  type: string;',
  '  name: string;',
  '  data: string;',
  '  attribs: Record<string, string>;',
  '  children: DomNode[];',
  '  parent: DomNode | null;',
  '  xmlMode: boolean;',
  '}',
  'export function parseHtmlNative(_html: string): any { throw new Error("DomBridge stub: parse not used"); }',
  'export function selectAllNative(_selector: string, _nodes: any, _xmlMode: boolean): any[] { return []; }',
].join('\n'));

STUBS.set('entry/src/main/ets/help/source/SourceHelp.ts', [
  '// case 替身：SourceHelp 边界（issue #759 接线后两控制器改走 SourceHelp；与 Kotlin harness 的 SourceHelp stub 同语义：删源 + 变量缓存 + clear 计数）',
  "import { AppModule } from '../../di/AppModule.ts';",
  "import { state } from '../../__replay__/state.ts';",
  'export class SourceHelp {',
  '  static async deleteBookSources(sources: any[]): Promise<void> {',
  '    for (const s of sources) {',
  '      await AppModule.bookSources.delete(s.bookSourceUrl);',
  '      await AppModule.cache.deleteSourceVariables(s.bookSourceUrl);',
  '    }',
  '    state.cacheClearCount++;',
  '  }',
  '  static async deleteRssSources(sources: any[]): Promise<void> {',
  '    await AppModule.rssSources.deleteSources(sources);',
  '    state.cacheClearCount++;',
  '  }',
  '}',
].join('\n'));

const written = [];
for (const [rel, content] of STUBS) {
  const to = resolve(tree, rel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, content + '\n', 'utf8');
  written.push(rel);
}
process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: PINS.length,
  tree,
  treeFiles: COPIED.length + written.length,
}) + '\n');
