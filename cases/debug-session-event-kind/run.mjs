#!/usr/bin/env node
/**
 * cases/debug-session-event-kind/run.mjs
 *
 * 读 golden.json（期望值转写自上游 model/Debug.kt L403-406 与 log 的 state->kind 映射），
 * 与 debug-pure.ts（从 Debug.ets 逐字复制的纯函数）逐条比对。
 *
 * 用法（仓库根）：node cases/debug-session-event-kind/run.mjs [--json]
 * 退出码：0 = pass，1 = 有 FAIL，2 = 用法/加载失败。
 */
import { existsSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { assertProductPins } from "../../scripts/case-product-pin.mjs";

const CASE = dirname(fileURLToPath(import.meta.url));
const json = process.argv.includes('--json');

// #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是 runner 模式（无 prepare stage），
// 故 pin 断言放在 runner 入口最先执行；产品漂移即本 case 需复跑，直接 fail-closed 退 2。
function failPins(msg) { process.stderr.write("pin(debug-session-event-kind): " + msg + "\n"); process.exit(2); }
assertProductPins({
  selfRoot: resolve(CASE, "../.."),
  caseDir: CASE,
  fail: failPins,
  pins: [
    ['entry/src/main/ets/model/Debug.ets',
     'f0164d1447d17ba73caac8a4945faf9db6bd046ebbf739ac8db41594c7fb2cfb'],
  ],
});


async function loadCase() {
  const pureFile = join(CASE, 'debug-pure.ts');
  const goldenFile = join(CASE, 'golden.json');
  if (!existsSync(pureFile)) {
    return { error: 'missing debug-pure.ts' };
  }
  if (!existsSync(goldenFile)) {
    return { error: 'missing golden.json' };
  }
  const golden = JSON.parse(readFileSync(goldenFile, 'utf8'));
  if (!Array.isArray(golden.items) || golden.items.length === 0) {
    return { error: 'golden.json: items 为空' };
  }
  const pure = await import(pathToFileURL(pureFile).href);
  return { golden, pure };
}

const loaded = await loadCase();
if (loaded.error) {
  console.error('加载失败：' + loaded.error);
  process.exit(2);
}
const { golden, pure } = loaded;
const { DebugEventKind, kindOf } = pure;

const results = golden.items.map((item) => {
  let actual;
  if (item.kind === 'predicate') {
    actual = DebugEventKind[item.input.predicate](item.input.kind);
  } else if (item.kind === 'kindOf') {
    actual = kindOf(item.input.state);
  } else {
    return { id: item.id, expected: item.expected, actual: '<unknown item.kind>', pass: false };
  }
  return { id: item.id, expected: item.expected, actual, pass: item.expected === actual };
});

const passed = results.filter((r) => r.pass).length;
const out = { pass: passed === results.length, items: results.length, passed, missing: results.length - passed, cases: results };
if (json) {
  console.log(JSON.stringify(out, null, 2));
} else {
  for (const r of results) {
    if (!r.pass) {
      console.log('FAIL ' + r.id + ' expected=' + r.expected + ' actual=' + r.actual);
    }
  }
  console.log('items=' + out.items + ' passed=' + out.passed + ' missing=' + out.missing + ' pass=' + out.pass);
}
process.exit(out.pass ? 0 : 1);
