#!/usr/bin/env node
// cases/help-h2-ratelimit/src/prepare.mjs —— help 批 H2（ConcurrentRateLimiter）准备阶段：
//   1) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 ConcurrentRateLimiter + ConcurrentException + NoStackTraceException，
//      从 pin commit 用 git show 读 blob，就位到 ${refs}/help-h2-ratelimit/closure；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 内联注入；
//   4) 产品 .ets -> .ts 重放树（Model/BaseSource 为同形边界替身）。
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
const CASE_ID = 'help-h2-ratelimit';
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
  ['entry/src/main/ets/help/ConcurrentRateLimiter.ets', 'a979080dbb2cda47ddff3b222bfd30a4b0d6e3e071fe1f34eb1822bc4fe137e4'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/ConcurrentRateLimiter.kt',
  'app/src/main/java/io/legado/app/exception/ConcurrentException.kt',
  'app/src/main/java/io/legado/app/exception/NoStackTraceException.kt',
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
const rel = PINS[0][0];
const from = resolve(SELF_ROOT, rel);
if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
mkdirSync(dirname(to), { recursive: true });
writeFileSync(to, toRunnable(readFileSync(from, 'utf8')), 'utf8');

const STUBS = new Map();
STUBS.set('entry/src/main/ets/service/localBook/import/Models.ts', [
  '// case 替身：NoStackTraceException 只保留类身份与 name/message（同上游 NoStackTraceException.kt）',
  'export class NoStackTraceException extends Error {',
  "  constructor(msg: string) { super(msg); this.name = 'NoStackTraceException'; }",
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/data/entities/BaseSource.ts', [
  '// case 替身：ConcurrentRateLimiter 构造参数只需 concurrentRate/getKey 两个成员',
  'export class BaseSource {',
  '  concurrentRate: string | null = null;',
  "  getKey(): string { return ''; }",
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
