#!/usr/bin/env node
// cases/utils-u1-pure-extensions/src/prepare.mjs —— utils 批 U1（5 个纯函数基础文件）的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = 5 个目标文件，从 UPSTREAM.lock 的 pin commit 用 git show 读 blob（与上游工作副本 HEAD 解耦），
//      逐文件 sha256 断言，就位到 ${refs}/utils-u1-pure-extensions/closure；
//   3) harness/Main.kt 拷进闭包；边界类型 BookChapter 只经 manual-extractions 内联注入（不在闭包内预置 stub）；
//   4) 把 5 个产品 .ets + 其唯一本地依赖 utils/kt/KtErrors.ets 转成 .ts 放进 cases/<id>/.tmp/tree，
//      供 src/scenarios.ts 直接跑产品真身（ETS 语义等价，不是 ArkTS 运行时等价）。
// fail-closed：产品钉漂移 / pin blob 读不到或 sha 不符 / 产品文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'utils-u1-pure-extensions';
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';
const sha256 = (text) => createHash('sha256').update(text).digest('hex');

function fail(message) {
  process.stderr.write('prepare(' + CASE_ID + '): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/utils/BookChapterExtensions.ets', '9fc7fbf66fb05dee77bd6549d4babdc1ebafcb989f743016096919be6109ef3a'],
    ['entry/src/main/ets/utils/ByteArrayExtensions.ets', '565850db2e1c62310251f784fb01e43e2f299acb43c6b463b724230106cbb9ef'],
    ['entry/src/main/ets/utils/CollectionExtensions.ets', '750ed356f99bed3b80fa91463f4fae31757f981f2f178f3933d39937a619b191'],
    ['entry/src/main/ets/utils/MapExtensions.ets', '04afa66ba491b10510a61b711d3b72a0a20033ea04416af85823060a8396feee'],
    ['entry/src/main/ets/utils/SvgBitmapSizePolicy.ets', '719ec11e9540077f4f25fecdbdbe8d53c1ed087edd04d3a8d4287c0da8cf805d'],
    ['entry/src/main/ets/utils/kt/KtErrors.ets', '45eebccb2211278c6f59453a648668d40f5857aed4e3bcbf71b2577a9ef76e0c'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单），先于第一个写操作。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：5 个目标文件（pin commit 的 git blob + 逐文件 sha256 断言）。
const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/utils/BookChapterExtensions.kt', '78c99b94c3859d9a17cd4e86dec93428cf502d4ee9d6c52f40821879f5270be4'],
  ['app/src/main/java/io/legado/app/utils/ByteArrayExtensions.kt', '8a0a809269d6e56075c118f28d4b962cd74a0694425010503cc757b220674e7b'],
  ['app/src/main/java/io/legado/app/utils/CollectionExtensions.kt', 'e66b7bdd2d77027d7425906beb1d494bd7fe2a66d08c0dd5ab7330a9cc007d06'],
  ['app/src/main/java/io/legado/app/utils/MapExtensions.kt', '0effe0ef6110e295eb6364a57e05e96c4d9c13a2acf68200d2daef1b63727c85'],
  ['app/src/main/java/io/legado/app/utils/SvgBitmapSizePolicy.kt', 'cc266a97ac829162a41195fd9c739ab5f3dff700e79141b9504c376dff8dce19'],
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, CASE_ID + '/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/' + CASE_ID + '/closure')) {
  fail('闭包路径不在 refs 下或不含 ' + CASE_ID + '/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const [entry, want] of UPSTREAM_FILES) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const got = sha256(blob.stdout);
  if (got !== want) fail('上游文件 sha256 与 pin 期望不符：' + entry + ' 实际 ' + got + ' 期望 ' + want);
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

// 3) 产品 .ets -> .ts 语料树（cases/utils-u1-pure-extensions/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = [
  'entry/src/main/ets/utils/BookChapterExtensions.ets',
  'entry/src/main/ets/utils/ByteArrayExtensions.ets',
  'entry/src/main/ets/utils/CollectionExtensions.ets',
  'entry/src/main/ets/utils/MapExtensions.ets',
  'entry/src/main/ets/utils/SvgBitmapSizePolicy.ets',
  'entry/src/main/ets/utils/kt/KtErrors.ets',
];
function toRunnable(text) {
  return text.replace(/^import (type )?\{ ([^}]+) \} from (['"])([^'"]+)\3;$/gm, (line, isType, names, quote, spec) => {
    let next = spec;
    if (spec.startsWith('.') && !/\.(ts|js)$/.test(spec)) {
      next = spec + '.ts';
    }
    return 'import ' + (isType ?? '') + '{ ' + names + ' } from ' + quote + next + quote + ';';
  });
}
const written = [];
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8')), 'utf8');
  written.push(to);
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 6,
  tree,
  treeFiles: written.length,
}) + '\n');
