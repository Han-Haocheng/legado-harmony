#!/usr/bin/env node
// cases/help-h1-basics/src/prepare.mjs —— help 批 H1（8 文件）准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 8 个目标 Kotlin 文件 + 4 个上游依赖真身（SourceType / ReplaceRule /
//      NoStackTraceException / JsonExtensions），从 pin commit 用 git show 读 blob，就位到 ${refs}/help-h1-basics/closure；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 内联/引用注入；
//   4) 把 8 个产品 .ets 与其重放依赖（ReplaceRule / JavaRegexCompat / JsonExtensions / Models）
//      转成 .ts 放进 cases/help-h1-basics/.tmp/tree；BookSource / RssSource / SourceScopeEvaluator
//      在重放树里用同形边界替身（只需 class 身份 / jsLib 字段 / 调用记录）。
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
const CASE_ID = 'help-h1-basics';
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
  ['entry/src/main/ets/help/book/BookContent.ets', '2f1a75602bf13fec671866e29a9d12f5836096238fabc26509638233a2770a92'],
  ['entry/src/main/ets/help/book/ChapterImageCache.ets', 'cd69ca5459ddf5aec74d2d24ca43e5c62a2d03908101a230e6b7df6763014d5f'],
  ['entry/src/main/ets/help/config/TagColorGenerator.ets', '5a030113fcb9e99ffe631f575da18d43e4f733316472803dad09ec54d333017c'],
  ['entry/src/main/ets/help/coroutine/ActivelyCancelException.ets', 'd828ef3ad36a26fbdf79a79e1a7bbe292c9f940776b227fe1bd1505304b48324'],
  ['entry/src/main/ets/help/IntentData.ets', 'f5ece93791bcfc583dbb70ab156d18da2ab1546ced97e546b930dc9269619be3'],
  ['entry/src/main/ets/help/ReplaceAnalyzer.ets', '8ec292b2e63a0bbf45520f2ba3e46b29444d21e02b77a61818b8f3531d6f1cf9'],
  ['entry/src/main/ets/help/source/BaseSourceExtensions.ets', '13ae62877c2092d2d51875aaa906020049e5afad9510fb53e2ff9c3b6988e6c1'],
  ['entry/src/main/ets/help/update/AppUpdateEndpoint.ets', '48ef4be0fee11d29e127a54fcb9b71bda1307faa3bac42a8cc6add42e8f177dd'],
  ['entry/src/main/ets/data/entities/ReplaceRule.ets', '15bbb3ab2f2853b58b353760f1de57804f8f88751c9693a7dcfe3a7f86249fe4'],
  ['entry/src/main/ets/utils/JavaRegexCompat.ets', 'f7948506c8b6288d9aeadb28ca8facec57e9bcea270d460da141671a8b6d4cec'],
  ['entry/src/main/ets/utils/JsonExtensions.ets', '21cc7ae975033848469c8bf8c51df6a0757fb43874aeac9ec5c6aa5b8cf8f29c'],
  ['entry/src/main/ets/service/localBook/import/Models.ets', 'c9defba5dd561d661098f4f9d1dae73c89b906f8654f644b4965b7600a67bd80'],
  ['entry/src/main/ets/constant/SourceType.ets', 'e9de0a97f222324ae96239b5742cc42862cead9cdbc9ff7b5df5c493f523a59c'],
  ['entry/src/main/ets/exception/NoStackTraceException.ets', '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/book/BookContent.kt',
  'app/src/main/java/io/legado/app/help/book/ChapterImageCache.kt',
  'app/src/main/java/io/legado/app/help/config/TagColorGenerator.kt',
  'app/src/main/java/io/legado/app/help/coroutine/ActivelyCancelException.kt',
  'app/src/main/java/io/legado/app/help/IntentData.kt',
  'app/src/main/java/io/legado/app/help/ReplaceAnalyzer.kt',
  'app/src/main/java/io/legado/app/help/source/BaseSourceExtensions.kt',
  'app/src/main/java/io/legado/app/help/update/AppUpdateEndpoint.kt',
  'app/src/main/java/io/legado/app/constant/SourceType.kt',
  'app/src/main/java/io/legado/app/data/entities/ReplaceRule.kt',
  'app/src/main/java/io/legado/app/exception/NoStackTraceException.kt',
  'app/src/main/java/io/legado/app/utils/JsonExtensions.kt',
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

// 产品 .ets -> .ts 语料树（cases/<id>/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = PINS.map(([rel]) => rel);
function toRunnable(text) {
  let out = text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (whole, pre, quote, spec) => {
    if (/\.(ts|js)$/.test(spec)) return whole;
    return pre + quote + spec + '.ts' + quote;
  });
  return out;
}
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8')), 'utf8');
}

// 重放边界替身（只覆盖被测函数用到的字段/类身份；不是 ArkTS 运行时等价证据）。
const STUBS = new Map();
STUBS.set('entry/src/main/ets/data/entities/BookSource.ts', [
  '// case 替身：BookSource 在同一运行里只需要类身份（instanceof）与 jsLib 字段。',
  'export class BookSource {',
  '  jsLib: string | null = null;',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/data/entities/RssSource.ts', [
  '// case 替身：RssSource 在同一运行里只需要类身份（instanceof）与 jsLib 字段。',
  'export class RssSource {',
  '  jsLib: string | null = null;',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/service/jsengine/SourceScopeEvaluator.ts', [
  '// case 替身：记录 evalSourceJs 调用的 jsLib（验证 getShareScope 的 jsLib 透传）。',
  'export const sourceScopeCalls: string[] = [];',
  'export class SourceScopeEvaluator {',
  '  static evalSourceJs(jsLib: string | null, _baseUrl: string, _infoMapJson: string | null, _jsStr: string): Object | null {',
  "    sourceScopeCalls.push(jsLib === null ? '' : jsLib);",
  '    return null;',
  '  }',
  '}',
].join('\n'));

for (const [rel, content] of STUBS) {
  const to = resolve(tree, rel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, content + '\n', 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: PINS.length,
  tree,
  treeFiles: PRODUCT_FILES.length + STUBS.size,
}) + '\n');
