#!/usr/bin/env node
// cases/help-h5-source-help/src/prepare.mjs —— help 批 H5（SourceHelp + SourceVerificationHelp）准备阶段：
//   1) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 SourceHelp.kt + SourceVerificationHelp.kt + BaseSourceExtensions.kt，
//      从 pin commit 用 git show 读 blob，就位到 ${refs}/help-h5-source-help/closure；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 内联注入；
//   4) 产品 .ets -> .ts 重放树：产品真身（SourceHelp / SourceVerificationHelp / BaseSourceExtensions / IntentData /
//      SourceConfig / NoStackTraceException / HandlerUtils / SourceType）+ 边界同形替身（AppModule / AppDatabase /
//      CacheManager+AppCacheManager / AppConfigStore / ConfigPrefs / SettingsGateways / Logger / EncoderUtils /
//      NetworkUtils / StringExtensions / BookSource / RssSource / BookSourcePart / SourceScopeEvaluator）。
// fail-closed：产品钉漂移 / pin blob 读不到 / 产品文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'help-h5-source-help';
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';

function fail(message) {
  process.stderr.write('prepare(' + CASE_ID + '): ' + message + '\n');
  process.exit(2);
}

const PINS = [
  ['entry/src/main/ets/help/source/SourceHelp.ets', 'aa548fb88cf2e392d1810b7f62f7a7bd8cc873c3caa9530de630a59557bcdf6d'],
  ['entry/src/main/ets/help/source/SourceVerificationHelp.ets', 'ceb97594fd19dfcc92bc970ba41b9a6ebe3fface9ae8fc90b316f94b779cea6e'],
  ['entry/src/main/ets/help/source/BaseSourceExtensions.ets', '13ae62877c2092d2d51875aaa906020049e5afad9510fb53e2ff9c3b6988e6c1'],
  ['entry/src/main/ets/help/IntentData.ets', 'f5ece93791bcfc583dbb70ab156d18da2ab1546ced97e546b930dc9269619be3'],
  ['entry/src/main/ets/help/config/SourceConfig.ets', '419a1f51bcd73fd4805cbdaf100eb7b9b65d92d08ea1de7a8bc5db758b033342'],
  ['entry/src/main/ets/exception/NoStackTraceException.ets', '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
  ['entry/src/main/ets/utils/HandlerUtils.ets', '9568d5bab20028397089830f2df58f0e2565d4367354d132b7f2422af3b94292'],
  ['entry/src/main/ets/constant/SourceType.ets', 'e9de0a97f222324ae96239b5742cc42862cead9cdbc9ff7b5df5c493f523a59c'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/source/SourceHelp.kt',
  'app/src/main/java/io/legado/app/help/source/SourceVerificationHelp.kt',
  'app/src/main/java/io/legado/app/help/source/BaseSourceExtensions.kt',
];

const refsRoot = resolve(refs);
const closure = resolve(refsRoot, CASE_ID + '/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/' + CASE_ID + '/closure')) {
  fail('闭包路径不在 refs 下或不含 ' + CASE_ID + '/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of UPSTREAM_FILES) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
function toRunnable(text) {
  return text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (whole, pre, quote, spec) => {
    if (/\.(ts|js)$/.test(spec)) return whole;
    return pre + quote + spec + '.ts' + quote;
  });
}
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8')), 'utf8');
}

const STUBS = new Map();
STUBS.set('entry/src/main/ets/di/AppModule.ts', [
  '// case 替身：AppModule 的静态仓库/DAO 槽位（scenarios 通过 __state 读写与断言）',
  'export const __state = {',
  '  books: new Map<string, any>(),',
  '  rss: new Map<string, any>(),',
  '  deletedBookKeys: [] as string[],',
  '  deletedRssKeys: [] as string[],',
  '  deletedArticles: [] as string[],',
  '  deletedCacheVars: [] as string[],',
  '  insertedBooks: [] as string[],',
  '  insertedRss: [] as string[],',
  '  enabledBook: [] as string[],',
  '  enabledRss: [] as string[],',
  '  upOrderLog: [] as string[],',
  '  maxOrder: 0,',
  '  minOrder: 0,',
  '  hasDuplicateOrder: false,',
  '  parts: [] as any[],',
  '  getBookSourceCalls: [] as string[],',
  '};',
  'export class AppModule {',
  '  static bookSourceDao = {',
  '    getBookSource: async (key: string): Promise<any> => {',
  '      __state.getBookSourceCalls.push(key);',
  '      const b = __state.books.get(key);',
  '      return b === undefined ? null : b;',
  '    },',
  '    insert: async (list: any[]): Promise<void> => {',
  '      for (const b of list) __state.insertedBooks.push(b.bookSourceUrl);',
  '    },',
  '    deleteByKey: async (key: string): Promise<void> => { __state.deletedBookKeys.push(key); },',
  '    enable: async (key: string, enable: boolean): Promise<void> => { __state.enabledBook.push(key + ":" + enable); },',
  '    maxOrder: async (): Promise<number> => __state.maxOrder,',
  '    minOrder: async (): Promise<number> => __state.minOrder,',
  '    hasDuplicateOrder: async (): Promise<boolean> => __state.hasDuplicateOrder,',
  '    allPart: async (): Promise<any[]> => __state.parts,',
  '    upOrderAll: async (list: any[]): Promise<void> => {',
  '      for (const p of list) __state.upOrderLog.push(p.bookSourceUrl + ":" + p.customOrder);',
  '    },',
  '  };',
  '  static rssSources = {',
  '    getByKey: async (key: string): Promise<any> => {',
  '      const r = __state.rss.get(key);',
  '      return r === undefined ? null : r;',
  '    },',
  '    insertSources: async (list: any[]): Promise<void> => {',
  '      for (const r of list) __state.insertedRss.push(r.sourceUrl);',
  '    },',
  '    deleteByIds: async (ids: string[]): Promise<void> => {',
  '      for (const id of ids) __state.deletedRssKeys.push(id);',
  '    },',
  '    // issue #759：SourceHelp.deleteRssSourceInternal 改走 DAO 级删源行端口（不再经 deleteByIds 回环）',
  '    deleteSourceRow: async (key: string): Promise<void> => { __state.deletedRssKeys.push(key); },',
  '    setEnabled: async (ids: string[], enable: boolean): Promise<void> => {',
  '      for (const id of ids) __state.enabledRss.push(id + ":" + enable);',
  '    },',
  '  };',
  '  static rssArticle = {',
  '    delete: async (origin: string): Promise<void> => { __state.deletedArticles.push(origin); },',
  '  };',
  '  static cache = {',
  '    deleteSourceVariables: async (key: string): Promise<void> => { __state.deletedCacheVars.push(key); },',
  '  };',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/data/AppDatabase.ts', [
  '// case 替身：AppDatabase.withTransaction 记录开启次数后直接执行回调',
  'export const __txState = { count: 0 };',
  'export class AppDatabase {',
  '  static async withTransaction<T>(fn: () => Promise<T>): Promise<T> {',
  '    __txState.count++;',
  '    return await fn();',
  '  }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/CacheManager.ts', [
  '// case 替身：CacheManager 内存段 + AppCacheManager.clearSourceVariables 计数',
  'export const __cacheState = { memory: new Map<string, string>(), file: new Map<string, string>(), clearCount: 0 };',
  'export class CacheManager {',
  '  static putMemory(key: string, value: string): void { __cacheState.memory.set(key, value); }',
  '  static getFromMemory(key: string): string | null {',
  '    const v = __cacheState.memory.get(key);',
  '    return v === undefined ? null : v;',
  '  }',
  '  static deleteMemory(key: string): void { __cacheState.memory.delete(key); }',
  '  static delete(key: string): void { __cacheState.memory.delete(key); __cacheState.file.delete(key); }',
  '  static getFile(key: string): string | null {',
  '    const v = __cacheState.file.get(key);',
  '    return v === undefined ? null : v;',
  '  }',
  '  static putFile(key: string, value: string, _saveTime: number = 0): void { __cacheState.file.set(key, value); }',
  '  static put(key: string, value: string, saveTime: number = 0): void {',
  '    CacheManager.putMemory(key, value);',
  '    CacheManager.putFile(key, value, saveTime);',
  '  }',
  '  static get(key: string): string | null { return CacheManager.getFromMemory(key) ?? CacheManager.getFile(key); }',
  '}',
  'export class AppCacheManager {',
  '  static clearSourceVariables(): void { __cacheState.clearCount++; }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/config/AppConfigStore.ts', [
  '// case 替身：AppConfigStore 内存 prefs（SourceConfig 只用到 preferences / putInt / remove）',
  'export const __prefsState: Map<string, string | number | boolean | string[] | null> = new Map();',
  'class MemPrefs {',
  '  get(key: string): string | number | boolean | string[] | null | undefined {',
  '    return __prefsState.has(key) ? __prefsState.get(key) : undefined;',
  '  }',
  '  has(key: string): boolean { return __prefsState.has(key); }',
  '  keys(): string[] { const out: string[] = []; __prefsState.forEach((_v: unknown, k: string) => { out.push(k); }); return out; }',
  '}',
  'const prefs = new MemPrefs();',
  'export class AppConfigStore {',
  '  static get preferences(): MemPrefs { return prefs; }',
  '  static putString(key: string, value: string | null): void { if (value === null) { __prefsState.delete(key); } else { __prefsState.set(key, value); } }',
  '  static putInt(key: string, value: number): void { __prefsState.set(key, value); }',
  '  static putLong(key: string, value: number): void { __prefsState.set(key, value); }',
  '  static putBoolean(key: string, value: boolean): void { __prefsState.set(key, value); }',
  '  static remove(key: string): void { __prefsState.delete(key); }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/config/ConfigPrefs.ts', [
  '// case 替身：ConfigPrefs 的类型兼容读（SourceConfig 只用到 compatDsInt）',
  'export type ConfigValue = string | number | boolean | string[] | null;',
  'export interface ConfigPrefs {',
  '  get(key: string): ConfigValue | undefined;',
  '  has(key: string): boolean;',
  '  keys(): string[];',
  '}',
  'export function compatDsInt(prefs: ConfigPrefs, key: string, defaultValue: number): number {',
  '  const raw: ConfigValue | undefined = prefs.get(key);',
  "  if (typeof raw === 'number') { return Math.trunc(raw); }",
  "  if (typeof raw === 'string' && /^[+-]?[0-9]+$/.test(raw)) { return Math.trunc(Number(raw)); }",
  '  return defaultValue;',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/config/settings/SettingsGateways.ts', [
  '// case 替身：SettingsGateways.other.currentSettings.blockSourceBrowser 可切换',
  'export const __settingsState = { other: { blockSourceBrowser: false } };',
  'export class SettingsGateways {',
  '  static readonly other = { currentSettings: __settingsState.other };',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/utils/AppLog.ts', [
  '// case 替身：Logger 三方法写入 __logState（replay 断言最后一行）',
  'export const __logState: string[] = [];',
  'export class Logger {',
  '  static info(message: string): void { __logState.push(message); }',
  '  static warn(message: string): void { __logState.push(message); }',
  '  static error(message: string): void { __logState.push(message); }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/utils/EncoderUtils.ts', [
  '// case 替身：EncoderUtils.base64Decode（UTF-8 解码）',
  'export class EncoderUtils {',
  "  static base64Decode(str: string): string { return Buffer.from(str, 'base64').toString('utf8'); }",
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/utils/NetworkUtils.ts', [
  '// case 替身：NetworkUtils.getBaseUrl（与产品真身同实现）',
  'export function getBaseUrl(url: string | null): string | null {',
  '  if (url === null) return null;',
  "  if (url.toLowerCase().startsWith('http://') || url.toLowerCase().startsWith('https://')) {",
  "    const index = url.indexOf('/', 9);",
  '    if (index === -1) return url;',
  '    return url.substring(0, index);',
  '  }',
  '  return null;',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/utils/StringExtensions.ts', [
  '// case 替身：splitNotBlank（按字面分隔符切、trim、去空）',
  'export function splitNotBlank(value: string, delimiter: string | string[], limit: number = 0): string[] {',
  '  const ds: string[] = typeof delimiter === "string" ? [delimiter] : delimiter;',
  '  let parts: string[] = [value];',
  '  for (const d of ds) {',
  '    const next: string[] = [];',
  '    for (const p of parts) { next.push(...p.split(d)); }',
  '    parts = next;',
  '  }',
  '  void limit;',
  '  return parts.map((s: string): string => s.trim()).filter((s: string): boolean => s.length > 0);',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/data/entities/BookSource.ts', [
  '// case 替身：BookSource 只暴露 SourceHelp/SourceVerificationHelp 用到的字段与方法',
  'export class BookSource {',
  "  bookSourceUrl: string = '';",
  "  bookSourceName: string = '';",
  '  jsLib: string | null = null;',
  '  getKey(): string { return this.bookSourceUrl; }',
  '  getTag(): string { return this.bookSourceName; }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/data/entities/RssSource.ts', [
  '// case 替身：RssSource 只暴露 SourceHelp/SourceVerificationHelp 用到的字段与方法',
  'export class RssSource {',
  "  sourceUrl: string = '';",
  "  sourceName: string = '';",
  '  jsLib: string | null = null;',
  '  getKey(): string { return this.sourceUrl; }',
  '  getTag(): string { return this.sourceName; }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/data/entities/BookSourcePart.ts', [
  '// case 替身：BookSourcePart 只暴露 bookSourceUrl / customOrder',
  'export class BookSourcePart {',
  "  bookSourceUrl: string = '';",
  '  customOrder: number = 0;',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/service/jsengine/SourceScopeEvaluator.ts', [
  '// case 替身：BaseSourceExtensions.getShareScope 用到 evalSourceJs（本 case 不走共享 scope 分支）',
  'export class SourceScopeEvaluator {',
  '  static evalSourceJs(_jsLib: string | null, _baseUrl: string, _infoMapJson: string | null, _jsStr: string, _extraJson: string | null = null): Object | null {',
  '    return null;',
  '  }',
  '}',
].join('\n'));
for (const [srel, content] of STUBS) {
  const p = resolve(tree, srel);
  mkdirSync(dirname(p), { recursive: true });
  writeFileSync(p, content + '\n', 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: PINS.length,
  tree,
  treeFiles: PINS.length + STUBS.size,
}) + '\n');
