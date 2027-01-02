#!/usr/bin/env node
// cases/misc-m1-constants/src/prepare.mjs —— 其余逻辑根批 M-1（#709，A 档常量表 5 件：EventBus / IntentAction /
// NotificationId / Status / PageAnim）准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 5 个目标 Kotlin 文件 + harness/Main.kt
//      （从 pin commit 用 git show 读 blob，就位到 ${refs}/misc-m1-constants/closure）；
//   3) 产品 5 个 .ets 按原目录树转成 .ts 放进 cases/misc-m1-constants/.tmp/tree，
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
  process.stderr.write('prepare(misc-m1-constants): ' + message + '\n');
  process.exit(2);
}

const PINS = [
  ['entry/src/main/ets/constant/EventBus.ets', '1f9020f12b97062e8bdda36c5d6db49a1598ace4b09926812f35173c13cf1127'],
  ['entry/src/main/ets/constant/IntentAction.ets', '0deb55cd0980cd0ff72c3c8b3404d667171bca58d46555d3c295c34dd7cd5d87'],
  ['entry/src/main/ets/constant/NotificationId.ets', 'd1867622cd139822db5d0501e58e083e15b1432471b52df0a8f03cb21ace7ea8'],
  ['entry/src/main/ets/constant/Status.ets', 'c8dd7b9c2fc879375a7c9125bdb14c34ba45f5301b4cf9aa1c5c5304b994d161'],
  ['entry/src/main/ets/constant/PageAnim.ets', '0b557b05864d8915f71362067bd2f5df6a6a2c315ee1fe3272dff243cb7e3f40'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const ENTRIES = [
  'constant/EventBus.kt',
  'constant/IntentAction.kt',
  'constant/NotificationId.kt',
  'constant/Status.kt',
  'constant/PageAnim.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'misc-m1-constants/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/misc-m1-constants/closure')) {
  fail('闭包路径不在 refs 下或不含 misc-m1-constants/closure: ' + closure);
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
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  // 纯常量文件无 import；仍机械改一次相对 import 后缀，保持与其它 case 相同的重放口径。
  const text = readFileSync(from, 'utf8').replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, spec) => {
    let next = spec;
    if (next.endsWith('.ets')) next = next.slice(0, -4) + '.ts';
    else if (next.endsWith('.js')) next = next.slice(0, -3) + '.ts';
    else if (!next.endsWith('.ts')) next += '.ts';
    return pre + q + next + q;
  });
  writeFileSync(to, text, 'utf8');
}
process.stdout.write(JSON.stringify({ ok: true, pins: PINS.length, closure, tree }) + '\n');
