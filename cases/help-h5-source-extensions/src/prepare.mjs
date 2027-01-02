#!/usr/bin/env node
// cases/help-h5-source-extensions/src/prepare.mjs —— help 批 H5（BookSourceExtensions）准备阶段：
//   1) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 BookSourceExtensions.kt + CryptoUtils.kt + MD5Utils.kt，
//      从 pin commit 用 git show 读 blob，就位到 ${refs}/help-h5-source-extensions/closure；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 内联注入；
//   4) 产品 .ets -> .ts 重放树：产品真身（BookSourceExtensions / SourceScopeBindings / ExploreKind /
//      FlexChildStyle / BookSourceType / BookType）+ 边界同形替身（BookSource / BookSourcePart / CacheManager /
//      SourceScopeEvaluator / InfoMap / AppLog）。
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
const CASE_ID = 'help-h5-source-extensions';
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
  ['entry/src/main/ets/help/source/BookSourceExtensions.ets', '400f0d8574fdc0970399167220aca821454fe5cc3b2588fbda65a7978a8c2433'],
  ['entry/src/main/ets/service/jsengine/SourceScopeBindings.ets', 'd7bdc0097bccdd60fa65afec597b32ad47d17235acef09fc830fdda1773772a9'],
  ['entry/src/main/ets/data/entities/rule/ExploreKind.ets', '8647432c0346b953f48c8d68f87cd7af373ab7555b1ddc934c2dd9c7ed15d24d'],
  ['entry/src/main/ets/data/entities/rule/FlexChildStyle.ets', '1cc6829e840595c8cc8e8ea781805e5667f9b95275a9e9ec6eb329354cdc3a1c'],
  ['entry/src/main/ets/constant/BookSourceType.ets', '15ebc4ce2d22ce718343b01c702dbb5dadccf0c7cb237f9dbfcdd31ed22e1389'],
  ['entry/src/main/ets/constant/BookType.ets', 'f853a801d14dcd60d014e4dbb4def6523b98b2e1370ca226a38e50d57526332b'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/source/BookSourceExtensions.kt',
  'app/src/main/java/io/legado/app/help/crypto/CryptoUtils.kt',
  'app/src/main/java/io/legado/app/utils/MD5Utils.kt',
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
STUBS.set('entry/src/main/ets/data/entities/BookSource.ts', [
  '// case 替身：BookSourceExtensions 只读 bookSourceUrl / bookSourceName / exploreUrl / bookSourceType / jsLib',
  'export class BookSource {',
  "  bookSourceUrl: string = '';",
  "  bookSourceName: string = '';",
  '  exploreUrl: string | null = null;',
  '  bookSourceType: number = 0;',
  '  jsLib: string | null = null;',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/data/entities/BookSourcePart.ts', [
  '// case 替身：BookSourcePart 只暴露 bookSourceUrl（getBookSource 走可注入 lookup）',
  'export class BookSourcePart {',
  "  bookSourceUrl: string = '';",
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/CacheManager.ts', [
  '// case 替身：CacheManager 文件段（getFile/putFile/delete）的最小内存实现',
  'const fileStore: Map<string, string> = new Map();',
  'export function __resetCacheFiles(): void { fileStore.clear(); }',
  'export function __cacheFileCount(): number { return fileStore.size; }',
  'export class CacheManager {',
  '  static getFile(key: string): string | null { const v = fileStore.get(key); return v === undefined ? null : v; }',
  '  static putFile(key: string, value: string, _saveTime: number = 0): void { fileStore.set(key, value); }',
  '  static delete(key: string): void { fileStore.delete(key); }',
  '  static get(key: string): string | null { return CacheManager.getFile(key); }',
  '  static put(key: string, value: string, saveTime: number = 0): void { CacheManager.putFile(key, value, saveTime); }',
  '  static putMemory(key: string, value: string): void { fileStore.set(key, value); }',
  '  static getFromMemory(key: string): string | null { return CacheManager.getFile(key); }',
  '  static deleteMemory(key: string): void { fileStore.delete(key); }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/utils/InfoMap.ts', [
  '// case 替身：InfoMap 只保留 sourceUrl / put / get / getMap（内容按插入序）',
  'export class InfoMap {',
  '  readonly sourceUrl: string;',
  '  private readonly actualMap: Map<string, string> = new Map();',
  '  constructor(sourceUrl: string) { this.sourceUrl = sourceUrl; }',
  '  put(key: string, value: string): string | null {',
  '    const old = this.actualMap.get(key);',
  '    this.actualMap.set(key, value);',
  '    return old === undefined ? null : old;',
  '  }',
  '  get(key: string): string | null {',
  '    const v = this.actualMap.get(key);',
  '    return v === undefined ? null : v;',
  '  }',
  '  getMap(): Map<string, string | null> {',
  '    const out: Map<string, string | null> = new Map<string, string | null>();',
  '    this.actualMap.forEach((v: string, k: string) => { out.set(k, v); });',
  '    return out;',
  '  }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/service/jsengine/SourceScopeEvaluator.ts', [
  '// case 替身：SourceScopeEvaluator.evalSourceJs 记录调用参数并返回预设结果（不跑 JS 引擎）',
  'export interface EvalSourceCall { jsLib: string | null; baseUrl: string; infoMapJson: string | null; jsStr: string }',
  'export class SourceScopeEvaluator {',
  '  static calls: EvalSourceCall[] = [];',
  '  static result: Object | null = null;',
  '  static failure: string | null = null;',
  '  static reset(): void { SourceScopeEvaluator.calls = []; SourceScopeEvaluator.result = null; SourceScopeEvaluator.failure = null; }',
  '  static evalSourceJs(jsLib: string | null, baseUrl: string, infoMapJson: string | null, jsStr: string, _extraJson: string | null = null): Object | null {',
  '    SourceScopeEvaluator.calls.push({ jsLib, baseUrl, infoMapJson, jsStr });',
  '    if (SourceScopeEvaluator.failure !== null) { throw new Error(SourceScopeEvaluator.failure); }',
  '    return SourceScopeEvaluator.result;',
  '  }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/utils/AppLog.ts', [
  '// case 替身：Logger 三方法空实现（replay 不观察日志）',
  'export class Logger {',
  '  static info(_message: string): void {}',
  '  static warn(_message: string): void {}',
  '  static error(_message: string): void {}',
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
