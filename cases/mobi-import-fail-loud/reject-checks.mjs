#!/usr/bin/env node
// #345 拒识判据对拍：拿 cases/mobi-import-fail-loud/import-golden.json（手写期望）
// 比 out/mobi-import-fail-loud/replay-actual.json（重放读数）+ 产品源码静态读数（重算不读缓存）。
// 前置：先跑 node cases/_shared/runner.mjs --case mobi-import-fail-loud。
// 静态读数直接重读产品文件：闸口在 prepare 之前、显式抛错、识别面后缀保留、兜底层先于解析器分派。
import { existsSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';

const REPO = resolve(import.meta.dirname, '..', '..');
const expectedPath = resolve(import.meta.dirname, 'import-golden.json');
const actualPath = resolve(REPO, 'out/mobi-import-fail-loud/replay-actual.json');
const importServicePath = resolve(REPO, 'entry/src/main/ets/service/ImportService.ets');
const bookExtensionsPath = resolve(REPO, 'entry/src/main/ets/help/book/BookExtensions.ets');
const wantJson = process.argv.includes('--json');

if (!existsSync(actualPath)) {
  console.error('缺 actual：' + actualPath + '（先跑 node cases/_shared/runner.mjs --case mobi-import-fail-loud）');
  process.exit(2);
}
const expected = JSON.parse(readFileSync(expectedPath, 'utf8')).results;
const actual = JSON.parse(readFileSync(actualPath, 'utf8'));

const svc = readFileSync(importServicePath, 'utf8');
const ext = readFileSync(bookExtensionsPath, 'utf8');
function staticRows() {
  const out = [];
  const gateIdx = svc.indexOf('collectUnsupportedMobiNames(uris)');
  const prepareIdx = svc.indexOf('platform.prepare(uris)');
  const guardIdx = svc.indexOf('Book.isMobi(book)');
  const parserSelIdx = svc.indexOf('Book.isPdf(book)');
  out.push(['static.isMobiImportPresent', /import \{ isMobiFileName \} from '\.\.\/help\/book\/BookExtensions'/.test(svc) ? 'true' : 'false']);
  out.push(['static.gateBeforePrepare', gateIdx >= 0 && prepareIdx >= 0 && gateIdx < prepareIdx ? 'true' : 'false']);
  out.push(['static.explicitThrowPresent', svc.includes('throw new NoStackTraceException(UNSUPPORTED_MOBI_MESSAGE') ? 'true' : 'false']);
  out.push(['static.suffixFilterKept', svc.includes('.mobi,.azw3,.azw') ? 'true' : 'false']);
  out.push(['static.secondGuardPresent', guardIdx >= 0 ? 'true' : 'false']);
  out.push(['static.secondGuardOrder', guardIdx >= 0 && parserSelIdx >= 0 && guardIdx < parserSelIdx ? 'true' : 'false']);
  out.push(['static.extMobi', ext.includes('endsWithIgnoreCase(fileName, ".mobi")') ? 'true' : 'false']);
  out.push(['static.extAzw3', ext.includes('endsWithIgnoreCase(fileName, ".azw3")') ? 'true' : 'false']);
  out.push(['static.extAzw', ext.includes('endsWithIgnoreCase(fileName, ".azw")') ? 'true' : 'false']);
  return out;
}
for (const [key, value] of staticRows()) actual.push({ case: key, value: value });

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
  process.stdout.write('mobi-import-fail-loud: ' + (report.pass ? 'PASS' : 'FAIL') + ' (' + (expected.length - fail) + '/' + expected.length + ')' + '\n');
  for (const row of rows) {
    if (!row.ok) process.stdout.write('  DIFF ' + row.case + ' expected=' + JSON.stringify(row.expected) + ' actual=' + JSON.stringify(row.actual) + '\n');
  }
}
process.exit(fail === 0 ? 0 : 1);
