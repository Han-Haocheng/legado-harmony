#!/usr/bin/env node
// cases/latest-chapter-scheduler/src/prepare.mjs —— model 批 M-4（#651）latest-chapter-scheduler 准备：
//   1) 产品依赖显式钉（#459 钉形①）；
//   2) 上游闭包 = LatestChapterTaskScheduler.kt（UPSTREAM.lock pin commit 的 git blob 读取）就位到
//      ${refs}/latest-chapter-scheduler/closure；边界 stub（kotlinx.coroutines）只经 manual-extractions 内联注入；
//   3) 把产品 LatestChapterTaskScheduler.ets 按原目录树转成 .ts 放进 cases/latest-chapter-scheduler/.tmp/tree，
//      供 src/scenarios.ts 重放产品真身。
// fail-closed：产品钉漂移、pin commit 读不到、任一被测文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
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
  process.stderr.write('prepare(latest-chapter-scheduler): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/model/LatestChapterTaskScheduler.ets', 'd12fe326cb68655b17a26544566244d71102d614907eadea38a3f2e800d59549'],
  ],
});

// 1) 上游 pin 校验，先于第一个写操作。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：1 文件，按 pin commit 的 git blob 读取。
const ENTRIES = ['app/src/main/java/io/legado/app/model/LatestChapterTaskScheduler.kt'];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'latest-chapter-scheduler/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/latest-chapter-scheduler/closure')) {
  fail('闭包路径不在 refs 下或不含 latest-chapter-scheduler/closure: ' + closure);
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

// 3) 产品 .ets -> .ts 语料树（cases/latest-chapter-scheduler/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = ['entry/src/main/ets/model/LatestChapterTaskScheduler.ets'];
const written = [];
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, readFileSync(from, 'utf8'), 'utf8');
  written.push(to);
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 1,
  tree,
  treeFiles: written.length,
}) + '\n');
