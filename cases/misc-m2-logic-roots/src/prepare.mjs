#!/usr/bin/env node
// cases/misc-m2-logic-roots/src/prepare.mjs —— 其余逻辑根批 M-2（#727，A 档 8 件：ReadTipType / SourceType / Theme /
// LegacyUiConfiguration / ConcurrentException / EmptyFileException / InvalidBooksDirException / NoStackTraceException）准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 8 个目标 Kotlin 文件 + harness/Main.kt
//      （从 pin commit 用 git show 读 blob，就位到 refs/misc-m2-logic-roots/closure）；
//   3) 产品 8 个 .ets + 重放依赖 utils/ConfigurationExtensions.ets 按原目录树转成 .ts 放进
//      cases/misc-m2-logic-roots/.tmp/tree（import 后缀改写 + 纯值 enum 展开），供 src/scenarios.ts 直接跑产品真身
//      （ETS 语义等价，不是 ArkTS 运行时等价）。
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
  process.stderr.write('prepare(misc-m2-logic-roots): ' + message + '\n');
  process.exit(2);
}

const PINS = [
  ['entry/src/main/ets/constant/ReadTipType.ets', '8bee4657f4373ac0f92004bea0bb3f00268837f7dd09662c820837f1098f72d7'],
  ['entry/src/main/ets/constant/SourceType.ets', 'e9de0a97f222324ae96239b5742cc42862cead9cdbc9ff7b5df5c493f523a59c'],
  ['entry/src/main/ets/constant/Theme.ets', '33aac113573fe2c5928a58107d6fb3bbe54d1d8478221398b8436e28d9fdf434'],
  ['entry/src/main/ets/base/LegacyUiConfiguration.ets', '74dfd744968752ecb03cab41406cd118dabcfd43f7175078207efff8eae8fa0a'],
  ['entry/src/main/ets/exception/ConcurrentException.ets', '5d39ed16840b412d65768c42ebc095447babe9c6d1d2c3cc8f6af3c2b5a990f6'],
  ['entry/src/main/ets/exception/EmptyFileException.ets', '01fac92235fb3b4c721f003da0cef3e6f993a04c06af181410677a635bdeeca4'],
  ['entry/src/main/ets/exception/InvalidBooksDirException.ets', '702728a4700922b4fbffc2d8e21d40aa9a94988bbd59cedce2700da241f30e79'],
  ['entry/src/main/ets/exception/NoStackTraceException.ets', '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
  ['entry/src/main/ets/utils/ConfigurationExtensions.ets', 'dd5581c36f1506ffee33b6e1a5ddc2bc4b71485170e873321230b43a51ae0fc3'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const ENTRIES = [
  'constant/ReadTipType.kt',
  'constant/SourceType.kt',
  'constant/Theme.kt',
  'base/LegacyUiConfiguration.kt',
  'exception/ConcurrentException.kt',
  'exception/EmptyFileException.kt',
  'exception/InvalidBooksDirException.kt',
  'exception/NoStackTraceException.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'misc-m2-logic-roots/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/misc-m2-logic-roots/closure')) {
  fail('闭包路径不在 refs 下或不含 misc-m2-logic-roots/closure: ' + closure);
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

/** node strip-types 不支持 enum：纯值 enum 机械展开为常量对象（成员顺序保留） */
function deEnum(text) {
  return text.replace(/export\s+enum\s+(\w+)\s*\{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',')
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith('//') && !line.startsWith('*'))
      .map((line) => {
        const eq = line.indexOf('=');
        if (eq > 0) {
          const key = line.slice(0, eq).trim();
          let value = line.slice(eq + 1).trim();
          if (value.startsWith("'") && value.endsWith("'")) value = JSON.stringify(value.slice(1, -1));
          return '  ' + key + ': ' + value + ',';
        }
        return '  ' + line + ': ' + JSON.stringify(line) + ',';
      });
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n};';
  });
}

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  const text = readFileSync(from, 'utf8').replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, spec) => {
    let next = spec;
    if (next.endsWith('.ets')) next = next.slice(0, -4) + '.ts';
    else if (next.endsWith('.js')) next = next.slice(0, -3) + '.ts';
    else if (!next.endsWith('.ts')) next += '.ts';
    return pre + q + next + q;
  });
  writeFileSync(to, deEnum(text), 'utf8');
}
process.stdout.write(JSON.stringify({ ok: true, pins: PINS.length, closure, tree }) + '\n');
