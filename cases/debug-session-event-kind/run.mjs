#!/usr/bin/env node
/**
 * cases/debug-session-event-kind/run.mjs
 *
 * 期望表来自上游 model/Debug.kt L403-406（isSourcePayload / isTerminal）与 Debug.log 的 state->kind 映射
 * （-1->Error, 10->SearchSource, 20->InfoSource, 30->TocSource, 40->ContentSource, 1000->Completed）：
 *   - 14 条：7 个枚举值 × 2 个判定
 *   - 6 条：kindOf 六档映射
 * 合计 items=20，missing=0 才算 pass=true。
 *
 * 用法（仓库根）：node cases/debug-session-event-kind/run.mjs [--json]
 * 退出码：0 = pass，1 = 有 FAIL，2 = 用法/加载失败。
 */
import { existsSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const CASE = dirname(fileURLToPath(import.meta.url));
const json = process.argv.includes('--json');

const KINDS = ['Message', 'SearchSource', 'InfoSource', 'TocSource', 'ContentSource', 'Error', 'Completed'];
// 上游 isSourcePayload = Search/Info/Both/Toc/Content；isTerminal = Error || Completed
const PAYLOAD = new Set(['SearchSource', 'InfoSource', 'TocSource', 'ContentSource']);
const TERMINAL = new Set(['Error', 'Completed']);
const KIND_OF = [[-1, 'Error'], [10, 'SearchSource'], [20, 'InfoSource'], [30, 'TocSource'],
  [40, 'ContentSource'], [1000, 'Completed']];

async function loadPure() {
  const file = join(CASE, 'debug-pure.ts');
  if (!existsSync(file)) {
    return { error: 'missing debug-pure.ts' };
  }
  return await import(pathToFileURL(file).href);
}

const mod = await loadPure();
if (mod.error) {
  console.error('加载失败：' + mod.error);
  process.exit(2);
}

const { DebugEventKind, kindOf } = mod;
const items = [];
const fail = (id, expected, actual) => items.push({ id, expected, actual, pass: expected === actual });

for (const kind of KINDS) {
  fail(kind + '.isSourcePayload', PAYLOAD.has(kind), DebugEventKind.isSourcePayload(kind));
  fail(kind + '.isTerminal', TERMINAL.has(kind), DebugEventKind.isTerminal(kind));
}
for (const [state, expected] of KIND_OF) {
  fail('kindOf(' + state + ')', expected, kindOf(state));
}

const passed = items.filter((item) => item.pass).length;
const result = { pass: passed === items.length, items: items.length, passed, missing: items.length - passed, cases: items };
if (json) {
  console.log(JSON.stringify(result, null, 2));
} else {
  for (const item of items) {
    if (!item.pass) {
      console.log('FAIL ' + item.id + ' expected=' + item.expected + ' actual=' + item.actual);
    }
  }
  console.log('items=' + result.items + ' passed=' + result.passed + ' missing=' + result.missing
    + ' pass=' + result.pass);
}
process.exit(result.pass ? 0 : 1);
