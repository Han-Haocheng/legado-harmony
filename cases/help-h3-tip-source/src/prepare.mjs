#!/usr/bin/env node
// cases/help-h3-tip-source/src/prepare.mjs —— help 批 H3（CustomTipPlaceholder + SourceConfig）准备阶段：
//   1) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 CustomTipPlaceholder.kt + SourceConfig.kt，
//      从 pin commit 用 git show 读 blob，就位到 ${refs}/help-h3-tip-source/closure；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 注入；
//   4) 产品 .ets -> .ts 重放树：AppConfigStore / ConfigPrefs 为内存同形替身。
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
const CASE_ID = 'help-h3-tip-source';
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
  ['entry/src/main/ets/help/config/CustomTipPlaceholder.ets', '866c3d20c9482ac0cb621d3a59b0ec139068686dfcd90c6f6e8246556210cc8e'],
  ['entry/src/main/ets/help/config/SourceConfig.ets', '419a1f51bcd73fd4805cbdaf100eb7b9b65d92d08ea1de7a8bc5db758b033342'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/config/CustomTipPlaceholder.kt',
  'app/src/main/java/io/legado/app/help/config/SourceConfig.kt',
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
STUBS.set('entry/src/main/ets/help/config/AppConfigStore.ts', [
  '// case 替身：AppConfigStore 的最小内存面（SourceConfig 只用到 preferences / putInt / remove）',
  "const map: Map<string, string | number | boolean | string[] | null> = new Map();",
  'class MemPrefs {',
  '  get(key: string): string | number | boolean | string[] | null | undefined {',
  '    return map.has(key) ? map.get(key) : undefined;',
  '  }',
  '  has(key: string): boolean { return map.has(key); }',
  '  keys(): string[] {',
  '    const out: string[] = [];',
  '    map.forEach((_value: string | number | boolean | string[] | null, key: string): void => { out.push(key); });',
  '    return out;',
  '  }',
  '}',
  'const prefs = new MemPrefs();',
  'export const stubPrefsState = map;',
  'export class AppConfigStore {',
  '  static get preferences(): MemPrefs { return prefs; }',
  '  static putString(key: string, value: string | null): void { if (value === null) { map.delete(key); } else { map.set(key, value); } }',
  '  static putInt(key: string, value: number): void { map.set(key, value); }',
  '  static putLong(key: string, value: number): void { map.set(key, value); }',
  '  static putBoolean(key: string, value: boolean): void { map.set(key, value); }',
  '  static remove(key: string): void { map.delete(key); }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/config/ConfigPrefs.ts', [
  '// case 替身：ConfigPrefs 的类型兼容读（SourceConfig 只用到 compatDsInt）',
  "export type ConfigValue = string | number | boolean | string[] | null;",
  'export interface ConfigPrefs {',
  '  get(key: string): ConfigValue | undefined;',
  '  has(key: string): boolean;',
  '  keys(): string[];',
  '}',
  'function isIntegerString(raw: string): boolean {',
  "  return /^[+-]?[0-9]+$/.test(raw);",
  '}',
  'export function compatDsInt(prefs: ConfigPrefs, key: string, defaultValue: number): number {',
  '  const raw: ConfigValue | undefined = prefs.get(key);',
  "  if (typeof raw === 'number') { return Math.trunc(raw); }",
  "  if (typeof raw === 'string' && isIntegerString(raw)) { return Math.trunc(Number(raw)); }",
  '  return defaultValue;',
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