#!/usr/bin/env node
/**
 * cases/backup-rss-domain/verify.mjs —— fidelity 阶段：golden.expected vs actual 逐字段项。
 * 判据：verdict=PASS、fidelityPct=100、missing=0、totalItems>0（含 2 条丢弃断言）。
 */
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const golden = JSON.parse(readFileSync(join(REPO, 'cases', 'backup-rss-domain', 'golden.json'), 'utf8'));
const actual = JSON.parse(readFileSync(join(REPO, 'out', 'backup-rss-domain', 'actual.json'), 'utf8'));
const names = Object.keys(golden.fields);
const rows = actual.rows;
const items = [];
for (let r = 0; r < Math.max(rows.length, golden.expected.length); r++) {
  const a = rows[r] || {};
  const e = golden.expected[r] || {};
  for (const name of names) {
    items.push({ row: r, field: name, expected: e[name], actual: a[name], ok: JSON.stringify(a[name]) === JSON.stringify(e[name]) });
  }
}
const missing = items.filter((it) => !it.ok).length;
const droppedOk = rows.length === golden.expected.length; // 无URL行 / null行 必须被丢弃
const totalItems = items.length + 2; // +2 = 两条丢弃断言
const pass = missing === 0 && totalItems > 0 && droppedOk;
const evidence = {
  case: 'backup-rss-domain',
  verdict: pass ? 'PASS' : 'FAIL',
  fidelityPct: totalItems === 0 ? null : Math.round(((totalItems - missing - (droppedOk ? 0 : 2)) / totalItems) * 100),
  totalItems,
  missing,
  droppedOk,
  upstreamCommit: golden.upstreamCommit,
};
mkdirSync(join(REPO, 'out', 'backup-rss-domain'), { recursive: true });
writeFileSync(join(REPO, 'out', 'backup-rss-domain', 'evidence.json'), JSON.stringify(evidence, null, 2) + '\n');
process.stdout.write('verdict=' + evidence.verdict + ' fidelityPct=' + evidence.fidelityPct + ' totalItems=' + totalItems + ' missing=' + missing + '\n');
process.exit(pass ? 0 : 1);
