#!/usr/bin/env node
// cases/reader-chapter-input/src/prepare.mjs —— model 批 M-4（#651）ReaderChapterInput 准备：
//   1) 产品依赖显式钉（#459 钉形①）；
//   2) 上游闭包 = ReaderChapterInput.kt（UPSTREAM.lock pin commit 的 git blob 读取）就位到
//      ${refs}/reader-chapter-input/closure；边界 stub（Book/BookChapter/BookSource/ReaderChapterSource/
//      BookContent/isLocal）只经 manual-extractions 内联注入，闭包自身干净；
//   3) 把产品 ReaderChapterInput.ets 按原目录树转成 .ts 放进 cases/reader-chapter-input/.tmp/tree，
//      并把 help/book/BookExtensions 的 isLocal 改写为本案重放替身 __replay__/BookExtensions.ts。
// fail-closed：产品钉漂移、pin commit 读不到、任一被测文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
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
  process.stderr.write('prepare(reader-chapter-input): ' + message + '\n');
  process.exit(2);
}

assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/model/reader/ReaderChapterInput.ets', '83655ad625fe89af05b8c6f843e3d7de23c08ce85c1983eca75a34a69a9ce5b6'],
  ],
});

assertUpstreamPin(UPSTREAM);

const ENTRIES = ['app/src/main/java/io/legado/app/model/reader/ReaderChapterInput.kt'];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'reader-chapter-input/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/reader-chapter-input/closure')) {
  fail('闭包路径不在 refs 下或不含 reader-chapter-input/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of ENTRIES) {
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
const isLocalStub = resolve(tree, '__replay__/BookExtensions.ts');
mkdirSync(dirname(isLocalStub), { recursive: true });
writeFileSync(isLocalStub, [
  '// 本案重放替身：上游 help/book/BookExtensions.kt 的 isLocal 扩展属性（读 stub Book 的 local 字段）。',
  'export function isLocal(book: { local?: boolean }): boolean {',
  '  return book.local === true;',
  '}',
  '',
].join('\n'), 'utf8');
const TYPE_ONLY = new Set(['Book', 'BookChapter', 'BookSource', 'ReaderChapterSource', 'BookContent']);
const REWRITES = new Map([['../../help/book/BookExtensions', isLocalStub]]);
function resolvedSpec(spec, fileAbs) {
  const rewritten = REWRITES.get(spec);
  if (rewritten !== undefined) {
    let rel = relative(dirname(fileAbs), rewritten).split(sep).join('/');
    if (!rel.startsWith('.')) rel = './' + rel;
    return rel;
  }
  if (spec.endsWith('.ets')) return spec.replace(/\.ets$/, '.ts');
  if (spec.startsWith('.')) return spec.endsWith('.ts') ? spec : spec + '.ts';
  return spec;
}
function toRunnable(text, fileAbs) {
  return text.replace(/^import \{([^}]+)\} from '([^']+)';$/gm, (line, names, spec) => {
    const list = names.split(',').map((s) => s.trim()).filter(Boolean);
    const types = list.filter((n) => TYPE_ONLY.has(n));
    const values = list.filter((n) => !TYPE_ONLY.has(n));
    const next = resolvedSpec(spec, fileAbs);
    const parts = [];
    if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + JSON.stringify(next) + ';');
    if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + JSON.stringify(next) + ';');
    return parts.join('\n');
  });
}
const relProduct = 'entry/src/main/ets/model/reader/ReaderChapterInput.ets';
const from = resolve(SELF_ROOT, relProduct);
if (!existsSync(from)) fail('被测产品文件缺失：' + relProduct);
const to = resolve(tree, relProduct.replace(/\.ets$/, '.ts'));
mkdirSync(dirname(to), { recursive: true });
writeFileSync(to, toRunnable(readFileSync(from, 'utf8'), to), 'utf8');

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 1,
  tree,
  treeFiles: 1,
}) + '\n');
