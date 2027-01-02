#!/usr/bin/env node
// cases/reader-highlight-style/src/prepare.mjs —— #792 / 784-a 阅读器高亮数据生产层。
//   1) 产品依赖显式钉（scripts/case-product-pin.mjs，钉形①）；
//   2) 上游闭包：pin commit 的 6 个真实上游 .kt + 3 个手工抽取抽件（upstream/*.kt）+ 边界 stub
//      只经 manual-extractions.json 注入；闭包自持干净；
//   3) 产品 .ets → .ts 重放树放 cases/reader-highlight-style/.tmp/tree（只改相对 import 后缀）。
// fail-closed：产品钉漂移、pin commit 读不到、被测文件缺失、抽取件缺失都 exit 2。
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, relative, resolve, sep } from 'node:path';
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
  process.stderr.write('prepare(reader-highlight-style): ' + message + '\n');
  process.exit(2);
}

const PRODUCT_PINS = [
  ['entry/src/main/ets/feature/reader/core/style/ReaderHighlightStyleMapper.ets', 'b97a9e6718ba4663733488317e2da5480358251e500ad640bd2f5bdf76cf5d8e'],
  ['entry/src/main/ets/feature/reader/core/style/ReaderCharacterStyle.ets', '7494de221153de3b2c94286423ced4425fb169365ba4943a1518062dc7311770'],
  ['entry/src/main/ets/feature/reader/core/style/ReaderBackgroundBounds.ets', 'd9bdbe48463a96c9cea675090b3bb5c7c7f47c28e859175fbc453e9ff00fd6fe'],
  ['entry/src/main/ets/feature/reader/core/style/ReaderPageUnderlineFactory.ets', 'fab6ed34d17252e484bf364b2caae1f17f7fa67102217186aa5edd301e56e294'],
  ['entry/src/main/ets/feature/reader/core/model/ReaderPage.ets', 'f3bf612177c5586a6a0c1fa282c32378edb6b37316f7e373d93738463be270fc'],
  ['entry/src/main/ets/feature/reader/core/model/ReaderTextBackgroundRun.ets', '508e5e0a8ed09a5bdde74a6bec7e88ab9bebfadeedbf016978c8eecab9f1e114'],
  ['entry/src/main/ets/feature/reader/core/model/ReaderUnderlineRun.ets', '613a7270eef9c90c08a437a4d5467d4bce4a2f70e7a46aae4cba30fe50b6ede5'],
  ['entry/src/main/ets/feature/reader/core/model/ReaderEmphasisUnderlineRun.ets', '077197c4f981ee621d0446cf9c1c5a0221cb2255876f4a28d7bde7b545fa9fce'],
  ['entry/src/main/ets/feature/reader/core/model/ReaderBookmarkBadge.ets', '42a31d6439b5cdbfbd6b0fcea97c0c700c55286aeae416406779e7de04cffd75'],
  ['entry/src/main/ets/feature/reader/core/layout/ReaderPaginator.ets', '7b63f16b1110398823943a7f72b9e34f0d5b654bc29a8a146693b3bddfca4aae'],
  ['entry/src/main/ets/feature/reader/core/layout/ChineseLineBreaker.ets', '6435d03d8b328f1b57e07c038a557096e13864827592fe103a523ee13599955b'],
  ['entry/src/main/ets/feature/reader/core/layout/ParagraphDecoration.ets', '80b7e120b9d0466b5d3d4abe3b5c68c9314459238d09751596672309ee6d3ac3'],
  ['entry/src/main/ets/data/repository/ReadStyleHighlightProducer.ets', 'f49d6310b4da71015f277276a06cb8bbb939f01a8bcc047037a2dfa8dc315ff5'],
  ['entry/src/main/ets/ui/common/theme/ColorUtils.ets', '371fbf9aca870884051232f8a185260cc238455cd161a1ec27a703628597a322'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PRODUCT_PINS });
assertUpstreamPin(UPSTREAM);

const REAL_UPSTREAM = [
  'app/src/main/java/io/legado/app/feature/reader/core/model/ReaderPage.kt',
  'app/src/main/java/io/legado/app/feature/reader/core/style/ReaderCharacterStyle.kt',
  'app/src/main/java/io/legado/app/feature/reader/core/model/ReaderTextBackgroundRun.kt',
  'app/src/main/java/io/legado/app/feature/reader/core/model/ReaderUnderlineRun.kt',
  'app/src/main/java/io/legado/app/feature/reader/core/style/ReaderBackgroundBounds.kt',
  'app/src/main/java/io/legado/app/feature/reader/core/model/ReaderEmphasisUnderlineRun.kt',
];
const EXTRACTS = [
  ['LegacyReaderStyleRangeMapperHighlight.kt', 'app/src/main/java/io/legado/app/feature/reader/legacy/LegacyReaderStyleRangeMapperHighlight.kt'],
  ['LegacyReaderPageUnderline.kt', 'app/src/main/java/io/legado/app/feature/reader/legacy/LegacyReaderPageUnderline.kt'],
  ['ReaderTextStyleMerge.kt', 'app/src/main/java/io/legado/app/feature/reader/core/model/ReaderTextStyleMerge.kt'],
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'reader-highlight-style/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/reader-highlight-style/closure')) {
  fail('闭包路径不在 refs 下或不含 reader-highlight-style/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of REAL_UPSTREAM) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
for (const [name, rel] of EXTRACTS) {
  const from = resolve(CASE_DIR, 'upstream', name);
  if (!existsSync(from)) fail('手工抽取件缺失：' + name);
  const target = resolve(closure, rel);
  mkdirSync(dirname(target), { recursive: true });
  const body = readFileSync(from, 'utf8');
  writeFileSync(target, body, 'utf8');
  copied.push({ entry: 'extract/' + name, bytes: Buffer.byteLength(body, 'utf8') });
}
writeFileSync(resolve(closure, 'Main.kt'), readFileSync(resolve(CASE_DIR, 'harness/Main.kt'), 'utf8'), 'utf8');

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const COPIES = [
  'entry/src/main/ets/feature/reader/core/style/ReaderHighlightStyleMapper.ets',
  'entry/src/main/ets/feature/reader/core/style/ReaderCharacterStyle.ets',
  'entry/src/main/ets/feature/reader/core/style/ReaderBackgroundBounds.ets',
  'entry/src/main/ets/feature/reader/core/style/ReaderPageUnderlineFactory.ets',
  'entry/src/main/ets/feature/reader/core/model/ReaderPage.ets',
  'entry/src/main/ets/feature/reader/core/model/ReaderTextBackgroundRun.ets',
  'entry/src/main/ets/feature/reader/core/model/ReaderUnderlineRun.ets',
  'entry/src/main/ets/feature/reader/core/model/ReaderEmphasisUnderlineRun.ets',
  'entry/src/main/ets/feature/reader/core/model/ReaderBookmarkBadge.ets',
  'entry/src/main/ets/feature/reader/core/layout/ReaderPaginator.ets',
  'entry/src/main/ets/feature/reader/core/layout/ChineseLineBreaker.ets',
  'entry/src/main/ets/feature/reader/core/layout/ParagraphDecoration.ets',
  'entry/src/main/ets/data/repository/ReadStyleHighlightProducer.ets',
  'entry/src/main/ets/ui/common/theme/ColorUtils.ets',
];
function resolvedSpec(spec) {
  if (!spec.startsWith('.')) return spec;
  if (spec.endsWith('.ets')) return spec.slice(0, -4) + '.ts';
  if (spec.endsWith('.ts') || spec.endsWith('.js') || spec.endsWith('.json')) return spec;
  return spec + '.ts';
}
function toRunnable(text) {
  return text.replace(/^(import\s+(?:type\s+)?[^;]*?\s+from\s+['"])([^'"]+)(['"];?)$/gm, (line, pre, spec, post) => {
    return pre + resolvedSpec(spec) + post;
  });
}
const written = [];
for (const rel of COPIES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8')), 'utf8');
  written.push(rel);
}

const pinDigest = createHash('sha256').update(JSON.stringify(PRODUCT_PINS)).digest('hex');
process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length + 1,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: PRODUCT_PINS.length,
  productPinsDigest: pinDigest,
  tree,
  treeFiles: written.length,
}) + '\n');
