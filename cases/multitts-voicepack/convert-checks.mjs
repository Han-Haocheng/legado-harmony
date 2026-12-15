#!/usr/bin/env node
// 转换器 / 去重断言：拿 cases/multitts-voicepack/convert-golden.json（手写期望）比
// out/multitts-voicepack/convert-actual.json（产品代码在 Node 重放里的输出）。
// 前置：先跑过 golden-replay（cases/_shared/runner.mjs --case multitts-voicepack）。
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const REPO = resolve(import.meta.dirname, '..', '..');
const expectedPath = resolve(import.meta.dirname, 'convert-golden.json');
const actualPath = resolve(REPO, 'out/multitts-voicepack/convert-actual.json');
const wantJson = process.argv.includes('--json');

if (!existsSync(actualPath)) {
  console.error('缺 actual：' + actualPath + '（先跑 node cases/_shared/runner.mjs --case multitts-voicepack）');
  process.exit(2);
}
const expected = JSON.parse(readFileSync(expectedPath, 'utf8')).results;
const actual = JSON.parse(readFileSync(actualPath, 'utf8'));
const amap = new Map(actual.map((r) => [r.case, r.value]));
const rows = [];
let fail = 0;
for (const want of expected) {
  const got = amap.has(want.case) ? amap.get(want.case) : '<missing>';
  const ok = got === want.value;
  if (!ok) fail++;
  rows.push({ case: want.case, ok, expected: want.value, actual: got });
}
const extra = actual.filter((r) => !expected.some((want) => want.case === r.case)).map((r) => r.case);
if (extra.length > 0) fail += extra.length;
const report = {
  pass: fail === 0,
  ran: expected.length,
  fail,
  missing: fail,
  extra,
  counts: { ran: expected.length, pass: expected.length - fail, fail, drift: 0 },
};
if (wantJson) {
  report.details = rows.filter((r) => !r.ok);
  process.stdout.write(JSON.stringify(report) + '\n');
} else {
  process.stdout.write('convert: ' + (report.pass ? 'PASS' : 'FAIL') + ' (' + (expected.length - fail) + '/' + expected.length + ')' + '\n');
  for (const row of rows) {
    if (!row.ok) process.stdout.write('  DIFF ' + row.case + ' expected=' + JSON.stringify(row.expected) + ' actual=' + JSON.stringify(row.actual) + '\n');
  }
}
process.exit(report.pass ? 0 : 1);
