#!/usr/bin/env node
// cases/cache-download-state-store/src/prepare.mjs —— model 批 M-1（cache 纯模型 5 文件）的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']，判据 scripts/check-case-pin-drift.mjs）；
//   2) 上游闭包 = 5 个目标文件（CacheDownloadModels / CacheDownloadQueue / CacheDownloadAdmissionQueue /
//      CacheDownloadStateStore / ExplicitCacheBookFifo），从 UPSTREAM.lock 的 pin commit 用 git show 读 blob，
//      就位到 ${refs}/cache-download-state-store/closure；边界 stub（kotlinx.coroutines.flow）只经
//      manual-extractions 内联 content 注入，闭包自身保持干净；
//   3) 把 5 个产品 .ets 按原目录树转成 .ts 放进 cases/cache-download-state-store/.tmp/tree（只改 import 后缀、
//      接口类型导入与纯值 enum 展开），供 src/scenarios.ts 直接跑产品真身（ETS 语义等价，不是 ArkTS 运行时等价）。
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
  process.stderr.write('prepare(cache-download-state-store): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/model/cache/CacheDownloadModels.ets', '6eeac905d124b3a213b4a13856a1e68dccfbd947544431fb401c33d699aa7a83'],
    ['entry/src/main/ets/model/cache/CacheDownloadQueue.ets', '923ccee52c376f1bffb7aefb9a513c7a535bed8c6d702ba4979ea035fdaa7272'],
    ['entry/src/main/ets/model/cache/CacheDownloadAdmissionQueue.ets', '784df752b099a647ab1f2b57feea177c778c51f0e73bc20cb2666b52383df660'],
    ['entry/src/main/ets/model/cache/CacheDownloadStateStore.ets', 'ee8aa59a976dfb46231d94aaabb385581d265106e99a3309ef13f6d872ef1a16'],
    ['entry/src/main/ets/model/cache/ExplicitCacheBookFifo.ets', '52bda2d12b66da050db08e5255ffc212e7c7c1407a247ff4ad0e1c7953beb52c'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files 清单），先于第一个写操作。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：5 文件，全部按 pin commit 的 git blob 读取（与上游工作副本 HEAD 解耦）。
const ENTRIES = [
  'app/src/main/java/io/legado/app/model/cache/CacheDownloadModels.kt',
  'app/src/main/java/io/legado/app/model/cache/CacheDownloadQueue.kt',
  'app/src/main/java/io/legado/app/model/cache/CacheDownloadAdmissionQueue.kt',
  'app/src/main/java/io/legado/app/model/cache/CacheDownloadStateStore.kt',
  'app/src/main/java/io/legado/app/model/cache/ExplicitCacheBookFifo.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'cache-download-state-store/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/cache-download-state-store/closure')) {
  fail('闭包路径不在 refs 下或不含 cache-download-state-store/closure: ' + closure);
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

// 3) 产品 .ets -> .ts 语料树（cases/cache-download-state-store/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = [
  'entry/src/main/ets/model/cache/CacheDownloadModels.ets',
  'entry/src/main/ets/model/cache/CacheDownloadQueue.ets',
  'entry/src/main/ets/model/cache/CacheDownloadAdmissionQueue.ets',
  'entry/src/main/ets/model/cache/CacheDownloadStateStore.ets',
  'entry/src/main/ets/model/cache/ExplicitCacheBookFifo.ets',
];
const TYPE_ONLY = new Set(['ChapterSelection']);
/** node strip-types 不支持 enum：纯值 enum 机械展开为常量对象 + 同名字面量联合类型 */
function deEnum(text) {
  return text.replace(/export\s+enum\s+(\w+)\s*\{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',')
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith('//') && !line.startsWith('*'))
      .map((line) => {
        const eq = line.indexOf('=');
        if (eq < 0) return null;
        const key = line.slice(0, eq).trim();
        let value = line.slice(eq + 1).trim().replace(/,$/, '');
        if (/^'(.*)'$/.test(value)) value = JSON.stringify(value.slice(1, -1));
        if (/^-?\d+$/.test(value)) value = String(Number(value));
        return '  ' + key + ': ' + value + ' as const,';
      })
      .filter(Boolean);
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n} as const;\nexport type ' + name
      + ' = typeof ' + name + '[keyof typeof ' + name + '];';
  });
}
function toRunnable(text) {
  const swapped = text.replace(/^import \{([^}]+)\} from '([^']+)';$/gm, (line, names, spec) => {
    const list = names.split(',').map((s) => s.trim()).filter(Boolean);
    const types = list.filter((n) => TYPE_ONLY.has(n));
    const values = list.filter((n) => !TYPE_ONLY.has(n));
    const next = spec.endsWith('.ets') ? spec.replace(/\.ets$/, '.ts') : (spec.startsWith('.') ? spec + '.ts' : spec);
    const parts = [];
    if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + JSON.stringify(next) + ';');
    if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + JSON.stringify(next) + ';');
    return parts.join('\n');
  });
  return deEnum(swapped);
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
  productPins: 5,
  tree,
  treeFiles: written.length,
}) + '\n');
