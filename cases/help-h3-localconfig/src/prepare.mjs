#!/usr/bin/env node
// cases/help-h3-localconfig/src/prepare.mjs —— help 批 H3（LocalConfig）准备阶段：
//   1) 产品依赖显式钉（LocalConfig.ets + constant/PreferKey.ets + constant/LocalPreferenceKeys.ets）；
//   2) 上游闭包 = pin 2e2c63c3 的 LocalConfig.kt + constant/PreferKey.kt，从 pin commit 读 blob；
//   3) harness/Main.kt 拷进闭包；边界 stub 只经 manual-extractions.json 注入（共享于 cases/_shared-stubs/help-h3/）；
//   4) 产品 .ets -> .ts 重放树：AppConfigStore / ConfigPrefs 为内存同形替身（cases/_shared-stubs/help-h3/replay/）。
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
const CASE_ID = 'help-h3-localconfig';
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
  ['entry/src/main/ets/help/config/LocalConfig.ets', '89bd773f9ee14f99e85ad32f50215ac5dd3725be971a3be328cd8999ec41744e'],
  ['entry/src/main/ets/constant/PreferKey.ets', '3c4c8921c6cb2ea9b06956cfb942eeb306bbffe3b4a220d93f02c3f6fc24640c'],
  ['entry/src/main/ets/constant/LocalPreferenceKeys.ets', '0e4d68f1e58a94362c43dfe39ad70861aa76e7ecb5260685828694a59db066fb'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/config/LocalConfig.kt',
  'app/src/main/java/io/legado/app/constant/PreferKey.kt',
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

const REPLAY_STUBS = [
  ['entry/src/main/ets/help/config/AppConfigStore.ts', '../_shared-stubs/help-h3/replay/AppConfigStore.ts'],
  ['entry/src/main/ets/help/config/ConfigPrefs.ts', '../_shared-stubs/help-h3/replay/ConfigPrefs.ts'],
];
for (const [srel, shared] of REPLAY_STUBS) {
  const p = resolve(tree, srel);
  mkdirSync(dirname(p), { recursive: true });
  writeFileSync(p, readFileSync(resolve(CASE_DIR, shared), 'utf8'), 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: PINS.length,
  tree,
  treeFiles: PINS.length + REPLAY_STUBS.length,
}) + '\n');