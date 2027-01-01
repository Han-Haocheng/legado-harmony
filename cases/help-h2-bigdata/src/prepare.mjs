#!/usr/bin/env node
// cases/help-h2-bigdata/src/prepare.mjs —— help 批 H2（RuleBigDataHelp + BookChapterExtensions）准备阶段：
//   1) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 RuleBigDataHelp / BookChapterExtensions / CryptoUtils / MD5Utils，
//      从 pin commit 用 git show 读 blob，就位到 ${refs}/help-h2-bigdata/closure；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 内联注入；
//   4) 产品 .ets -> .ts 重放树：RuleBigDataHelp 的 @kit.CoreFileKit 换成本地 node:fs 垫片，
//      BookChapter 的无关依赖做同形替身；MD5Utils / BookChapter 用产品真身。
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
const CASE_ID = 'help-h2-bigdata';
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
  ['entry/src/main/ets/help/RuleBigDataHelp.ets', '14580b65660af95d310236067d4bba6f916a0b0f6258934b0581c79974ac9c11'],
  ['entry/src/main/ets/help/book/BookChapterExtensions.ets', '51f59ac481928955268a720cecf2f75629bce335552ab0e5d4828d97b7dc2234'],
  ['entry/src/main/ets/data/entities/BookChapter.ets', '97f6740671f8326c20e50cb6316784f8dc380e263619b5d7074d7e199cf52e80'],
  ['entry/src/main/ets/utils/MD5Utils.ets', 'a667366a33d6e0f7f8eb6d8e5b49e2b6fa15dd138f68944bcfead98bf5e6ca54'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/RuleBigDataHelp.kt',
  'app/src/main/java/io/legado/app/help/book/BookChapterExtensions.kt',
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
function toRunnable(text, fixKit) {
  let out = text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (whole, pre, quote, spec) => {
    if (/\.(ts|js)$/.test(spec)) return whole;
    return pre + quote + spec + '.ts' + quote;
  });
  if (fixKit) out = out.replace(/'@kit\.CoreFileKit'/g, "'../kit/CoreFileKit.ts'");
  return out;
}
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8'), rel.endsWith('RuleBigDataHelp.ets')), 'utf8');
}

const STUBS = new Map();
STUBS.set('entry/src/main/ets/kit/CoreFileKit.ts', [
  "import * as nodefs from 'node:fs';",
  '// case 替身：@kit.CoreFileKit 的 fileIo 最小面（同步文件 API → node:fs）',
  'export const fileIo = {',
  '  OpenMode: { READ_ONLY: 0, WRITE_ONLY: 1, READ_WRITE: 2, CREATE: 64, TRUNC: 512 },',
  '  accessSync(path: string): void { nodefs.accessSync(path); },',
  '  mkdirSync(path: string, recursive: boolean = false): void { nodefs.mkdirSync(path, { recursive: recursive }); },',
  '  statSync(path: string): { isDirectory: () => boolean } {',
  '    const stat = nodefs.statSync(path);',
  '    return { isDirectory: (): boolean => stat.isDirectory() };',
  '  },',
  '  listFileSync(path: string): string[] { return nodefs.readdirSync(path); },',
  "  readTextSync(path: string, _options?: Object): string { return nodefs.readFileSync(path, 'utf8'); },",
  "  openSync(path: string, mode: number): { fd: number } {",
  "    const flags = (mode & 512) !== 0 ? 'w+' : ((mode & 64) !== 0 ? 'a+' : 'r');",
  '    return { fd: nodefs.openSync(path, flags) };',
  '  },',
  '  writeSync(fd: number, text: string): number { return nodefs.writeSync(fd, text); },',
  '  closeSync(file: { fd: number }): void { nodefs.closeSync(file.fd); },',
  '  unlinkSync(path: string): void { nodefs.unlinkSync(path); },',
  '  rmdirSync(path: string): void { nodefs.rmdirSync(path); },',
  '};',
].join('\n'));
STUBS.set('entry/src/main/ets/di/AppModule.ts', [
  '// case 替身：replay 通过 configure/configureDaoHooks 注入，AppModule 只保证模块可加载',
  'export class AppModule {',
  "  static context: { filesDir: string } = { filesDir: '' };",
  '  static book: { has: (bookUrl: string) => Promise<boolean> } = { has: async (_bookUrl: string): Promise<boolean> => false };',
  '  static rssSources: { getByKey: (origin: string) => Promise<Object | null> } = { getByKey: async (_origin: string): Promise<Object | null> => null };',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/data/entities/ReplaceRule.ts', 'export class ReplaceRule {}\n');
STUBS.set('entry/src/main/ets/utils/NetworkUtils.ts', "export function getAbsoluteURL(_base: string, url: string): string { return url; }\n");
STUBS.set('entry/src/main/ets/utils/ChineseUtils.ts', [
  'export class ChineseUtils {',
  '  static t2s(text: string): string { return text; }',
  '  static s2t(text: string): string { return text; }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/utils/RegexDeadlineSequence.ts', [
  "export function isNotBlank(text: string): boolean { return text.trim().length > 0; }",
  'export function replaceLiteralAll(text: string, _pattern: string, _replacement: string): string { return text; }',
  'export function replaceRegexAll(text: string, _pattern: string, _replacement: string): string { return text; }',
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
