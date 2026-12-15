/**
 * cases/webdav-multistatus/check.ts —— 产品纯函数的 Node 重放 + golden 比对。
 *
 * 触发者：cases/_shared/runner.mjs（AGENTS §5.1 的 canonical case runner，读 replay-plan.json）——
 * 它负责「把产品 .ets 原样复制成 .ts 再 spawn」，本文件负责重放与逐项比对。
 * 命名说明：本文件不叫 replay.ts、断言助手不叫 item()/expect()/assert()，是为了不新增 §5.1 的
 * caseReplayEntry / caseAssertHelper 迁移族实例（它们的 canonical `cases/_shared/replay-harness.ts`、
 * `cases/_shared/assert.mjs` 尚未存在）；copy+spawn 这一步已收敛到 canonical shared runner。
 *
 * 证据边界见 cases/webdav-multistatus/README.md：golden.json 是独立推导的期望值，不是本文件的输出。
 * 输出：stdout 一行 JSON（run.mjs 语义的 evidence）。
 */
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { STANDARD_HTTP_METHODS, isStandardMethod, normalizeMethod } from './OhosHttpMethod.ts';
import { decodeForPath, isDirResource, parseMultistatusEntries, parseRfc1123ToMillis } from './WebDavXml.ts';
import { AlphanumComparator } from './AlphanumComparator.ts';

const here = fileURLToPath(new URL('.', import.meta.url));
const fixtures = JSON.parse(readFileSync(here + 'fixtures.json', 'utf8'));
const golden = JSON.parse(readFileSync(here + 'golden.json', 'utf8'));
const rows = [];
function record(id, value) {
  rows.push({ id, value });
}

for (const fixture of fixtures.list) {
  const entries = parseMultistatusEntries(fixture.xml);
  record(fixture.id + '.count', entries.length);
  for (let i = 0; i < entries.length; i++) {
    const e = entries[i];
    const p = fixture.id + '[' + i + '].';
    record(p + 'href', e.href);
    record(p + 'hrefDecoded', e.hrefDecoded);
    record(p + 'fileName', e.fileName);
    record(p + 'displayName', e.displayName);
    record(p + 'contentType', e.contentType);
    record(p + 'resourceType', e.resourceType);
    record(p + 'size', e.size);
    record(p + 'lastModify', e.lastModify);
    record(p + 'isDir', e.isDir());
  }
}
for (const probe of fixtures.decodeProbes) record('decode.' + probe.id, decodeForPath(probe.input));
for (const probe of fixtures.dateProbes) record('date.' + probe.id, parseRfc1123ToMillis(probe.input));
for (const probe of fixtures.isDirProbes) record('isDir.' + probe.id, isDirResource(probe.contentType, probe.resourceType));

record('method.standardCount', STANDARD_HTTP_METHODS.length);
for (const probe of fixtures.methodProbes) {
  record('method.' + probe.id + '.normalize', normalizeMethod(probe.input));
  record('method.' + probe.id + '.isStandard', isStandardMethod(probe.input));
}
for (const probe of fixtures.compareProbes) {
  const c = AlphanumComparator.compare(probe.left, probe.right);
  record('alpha.' + probe.id, probe.sign === 'lt' ? c < 0 : (probe.sign === 'gt' ? c > 0 : c === 0));
}
record('alpha.sorted', fixtures.sortProbe.slice().sort((a, b) => AlphanumComparator.compare(a, b)).join(','));

const failed = [];
for (const row of rows) {
  const expected = golden.items[row.id];
  if (JSON.stringify(expected) !== JSON.stringify(row.value)) {
    failed.push({ id: row.id, expected, actual: row.value });
  }
}
for (const id of Object.keys(golden.items)) {
  if (!rows.some((r) => r.id === id)) failed.push({ id, expected: golden.items[id], actual: undefined });
}
const scenarios = new Set(failed.map((f) => f.id.split('.')[0].split('[')[0]));
const totalItems = rows.length;
const pass = failed.length === 0 && totalItems > 0;
const evidence = {
  case: 'webdav-multistatus',
  pass,
  verdict: pass ? 'PASS' : 'FAIL',
  fidelityPct: totalItems === 0 ? 0 : Math.round(((totalItems - failed.length) / totalItems) * 1000) / 10,
  missingScenarios: scenarios.size,
  totalItems,
  failed: failed.slice(0, 12)
};
process.stdout.write(JSON.stringify(evidence) + '\n');
process.exit(pass ? 0 : 1);
