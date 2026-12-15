#!/usr/bin/env node
// 导入编排断言：拿 cases/multitts-import/import-golden.json（手写期望）比
// out/multitts-import/import-actual.json（产品 importer 在 Node 重放里的输出）。
// 前置：先跑 node cases/_shared/runner.mjs --case multitts-import。
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const REPO = resolve(import.meta.dirname, '..', '..');
const expectedPath = resolve(import.meta.dirname, 'import-golden.json');
const actualPath = resolve(REPO, 'out/multitts-import/import-actual.json');
const wantJson = process.argv.includes('--json');

if (!existsSync(actualPath)) {
  console.error('缺 actual：' + actualPath + '（先跑 node cases/_shared/runner.mjs --case multitts-import）');
  process.exit(2);
}
const expected = JSON.parse(readFileSync(expectedPath, 'utf8')).results;
const actual = JSON.parse(readFileSync(actualPath, 'utf8'));
const amap = new Map(actual.map((row) => [row.case, row.value]));
const rows = [];
let fail = 0;
for (const want of expected) {
  const got = amap.has(want.case) ? amap.get(want.case) : '<missing>';
  const ok = got === want.value;
  if (!ok) fail++;
  rows.push({ case: want.case, ok, expected: want.value, actual: got });
}
const extra = actual.filter((row) => !expected.some((want) => want.case === row.case)).map((row) => row.case);
if (extra.length > 0) fail += extra.length;
const report = { pass: fail === 0, ran: expected.length, fail, extra, counts: { ran: expected.length, pass: expected.length - fail, fail } };
if (wantJson) {
  report.details = rows.filter((row) => !row.ok);
  process.stdout.write(JSON.stringify(report) + '\n');
} else {
  process.stdout.write('multitts-import: ' + (report.pass ? 'PASS' : 'FAIL') + ' (' + (expected.length - fail) + '/' + expected.length + ')' + '\n');
  for (const row of rows) {
    if (!row.ok) process.stdout.write('  DIFF ' + row.case + ' expected=' + JSON.stringify(row.expected) + ' actual=' + JSON.stringify(row.actual) + '\n');
  }
}
process.exit(fail === 0 ? 0 : 1);
