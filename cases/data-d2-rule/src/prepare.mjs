#!/usr/bin/env node
// cases/data-d2-rule/src/prepare.mjs —— data 层批 D2（#688，rule 实体 7 件：BookListRule / SearchRule /
// ExploreRule / BookInfoRule / TocRule / ContentRule / ReviewRule）准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 7 个目标 Kotlin 文件 + 共享 Gson 注册表 utils/GsonExtensions.kt
//      （从 pin commit 用 git show 读 blob，就位到 ${refs}/data-d2-rule/closure）；
//   3) 产品 8 个 .ets（7 个 rule 文件 + RuleJson.ets）按原目录树转成 .ts 放进 cases/data-d2-rule/.tmp/tree，
//      供 src/scenarios.ts 直接跑产品真身（ETS 语义等价，不是 ArkTS 运行时等价）。
// fail-closed：产品钉漂移、pin commit 读不到、被测文件缺失都 exit 2。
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
  process.stderr.write('prepare(data-d2-rule): ' + message + '\n');
  process.exit(2);
}

const PINS = [
  ['entry/src/main/ets/data/entities/rule/RuleJson.ets', '69a65a224b6eee5eb68a805dd589abb4dadbbd9302f365510f0bc12b22259b73'],
  ['entry/src/main/ets/data/entities/rule/BookListRule.ets', 'e99b62d2128d829a0221cf1c4d60e3049b8cbdb872475860a2d6aff5135970b5'],
  ['entry/src/main/ets/data/entities/rule/SearchRule.ets', '3a0b655aa28eed68cccb6e81b63d64d8dbcc471102b396b9a4233f0810a2d274'],
  ['entry/src/main/ets/data/entities/rule/ExploreRule.ets', '5caec0f7ac1e92941d2304551596267a28f6fc0e3587b9b85104708705032afe'],
  ['entry/src/main/ets/data/entities/rule/BookInfoRule.ets', '62f365e39dfe8fe576b17bbc49934f44de43b21e26a69607993ef3292e1493d3'],
  ['entry/src/main/ets/data/entities/rule/TocRule.ets', 'cb68bf443cea9cb552353bf9bcf7d3ae69dfd176f92a4d7bc1bc4966390dcae2'],
  ['entry/src/main/ets/data/entities/rule/ContentRule.ets', '5256749bcb45d3af837d9a78ddd3c35c4a87a9de25b6845cbea3fc30a4aea535'],
  ['entry/src/main/ets/data/entities/rule/ReviewRule.ets', 'f45fa5148d53691cd2db642900821f4b361b6a61ef99d887bfb63e5b6abf4766'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const ENTRIES = [
  'data/entities/rule/BookListRule.kt',
  'data/entities/rule/SearchRule.kt',
  'data/entities/rule/ExploreRule.kt',
  'data/entities/rule/BookInfoRule.kt',
  'data/entities/rule/TocRule.kt',
  'data/entities/rule/ContentRule.kt',
  'data/entities/rule/ReviewRule.kt',
  'utils/GsonExtensions.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'data-d2-rule/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/data-d2-rule/closure')) {
  fail('闭包路径不在 refs 下或不含 data-d2-rule/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
for (const entry of ENTRIES) {
  const upstreamRel = 'app/src/main/java/io/legado/app/' + entry;
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + upstreamRel], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + upstreamRel + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const target = resolve(closure, upstreamRel);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const treeFile = (rel) => resolve(tree, rel.replace(/\.ets$/, '.ts'));
function rewriteImports(text, interfaceNames) {
  let out = text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, spec) => {
    let next = spec;
    if (next.endsWith('.ets')) next = next.slice(0, -4) + '.ts';
    else if (next.endsWith('.js')) next = next.slice(0, -3) + '.ts';
    else if (!next.endsWith('.ts')) next += '.ts';
    return pre + q + next + q;
  });
  out = out.replace(/^import\s*\{([^}]+)\}\s*from\s*(['"][^'"]+['"]);/gm, (m, names, fromPart) => {
    const list = names.split(',').map((s) => s.trim()).filter(Boolean);
    const types = list.filter((n) => interfaceNames.has(n));
    const values = list.filter((n) => !interfaceNames.has(n));
    const parts = [];
    if (types.length > 0) parts.push('import type { ' + types.join(', ') + ' } from ' + fromPart + ';');
    if (values.length > 0) parts.push('import { ' + values.join(', ') + ' } from ' + fromPart + ';');
    return parts.join('\n');
  });
  return out;
}
const sourceTexts = new Map();
const interfaceNames = new Set();
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('产品文件缺失：' + rel);
  const text = readFileSync(from, 'utf8');
  sourceTexts.set(rel, text);
  for (const m of text.matchAll(/export\s+interface\s+(\w+)/g)) interfaceNames.add(m[1]);
}
for (const [rel] of PINS) {
  const to = treeFile(rel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, rewriteImports(sourceTexts.get(rel), interfaceNames), 'utf8');
}
process.stdout.write(JSON.stringify({ ok: true, pins: PINS.length, closure, tree }) + '\n');
