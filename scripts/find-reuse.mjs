#!/usr/bin/env node
'use strict';
/**
 * find-reuse.mjs -- 动手前查「仓里已经有什么」（复用索引查询，单一真源 = docs/facts/reuse-index.json）
 *
 * 为什么要有它：2026-12-03 用户令「很多时候因为忘记上下文，老是重复实现」。
 * 门禁是事后（写了才红）；本命令是事前：一个命令查出一族能力现在在哪、谁在用、是否已废弃。
 *
 * 用法：
 *   node scripts/find-reuse.mjs toast          # 查一个能力（按 id/capability/别名/路径模糊匹配）
 *   node scripts/find-reuse.mjs --all          # 列出全部族（含豁免族与判据）
 *   node scripts/find-reuse.mjs --all --json   # 机读
 *   node scripts/find-reuse.mjs --exempt       # 只看「不该合」的豁免族及其判据
 *
 * 退出码：0 = 命中；3 = 未登记（会打印「先登记再实现」的提示，不许当成「没有」）；2 = 用法错误。
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, '..');
const INDEX = path.join(REPO_ROOT, 'docs/facts/reuse-index.json');
const BASELINE = path.join(HERE, 'no-dup-baseline.json');

function load(file) { try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch (e) { return null; } }

function counts(baseline) {
  const map = new Map();
  if (!baseline || !baseline.families) return map;
  for (const id of Object.keys(baseline.families)) map.set(id, baseline.families[id].count);
  return map;
}

function hit(fam, q) {
  const hay = [fam.id, fam.capability, fam.canonical, fam.mergeTarget, fam.upstream || '', (fam.aliases || []).join(' '), (fam.what || '')].join(' ').toLowerCase();
  return q.split(/\s+/).every(function (w) { return w.length === 0 || hay.indexOf(w.toLowerCase()) >= 0; });
}

function printFamily(fam, c) {
  const out = [];
  out.push('族 ' + fam.id + '  [' + (fam.status || 'migrating') + ']');
  out.push('  能力：' + (fam.capability || fam.what || '-'));
  out.push('  唯一出口 canonical：' + (fam.canonical || '-'));
  out.push('  当前副本数：' + (c.has(fam.id) ? c.get(fam.id) : '未进基线'));
  out.push('  归并目标：' + (fam.mergeTarget || '-'));
  if (fam.callers != null) out.push('  调用点：' + fam.callers);
  if (fam.upstream) out.push('  上游依据（白名单判据）：' + fam.upstream);
  if (fam.deletePlan) out.push('  删除计划：' + fam.deletePlan);
  return out.join('\n');
}

function main(argv) {
  const args = argv.slice();
  const json = args.indexOf('--json') >= 0;
  const all = args.indexOf('--all') >= 0;
  const onlyExempt = args.indexOf('--exempt') >= 0;
  const rest = args.filter(function (a) { return a !== '--json' && a !== '--all' && a !== '--exempt'; });
  if (rest.indexOf('-h') >= 0 || rest.indexOf('--help') >= 0) {
    const src = fs.readFileSync(fileURLToPath(import.meta.url), 'utf8');
    process.stdout.write(src.slice(0, src.indexOf('*/') + 2) + '\n');
    return 0;
  }
  const idx = load(INDEX);
  if (!idx || !Array.isArray(idx.families)) {
    process.stderr.write('读不到索引：' + INDEX + '\n');
    return 2;
  }
  const c = counts(load(BASELINE));
  const fams = idx.families;
  const exempt = idx.exempt || [];

  if (all) {
    if (json) { process.stdout.write(JSON.stringify({ families: fams, exempt: exempt }, null, 2) + '\n'); return 0; }
    const lines = ['复用索引（单一真源 docs/facts/reuse-index.json，共 ' + fams.length + ' 族 / 豁免 ' + exempt.length + ' 项）', ''];
    for (const fam of fams) { lines.push(printFamily(fam, c)); lines.push(''); }
    lines.push('豁免族（不该合，已给判据）：');
    for (const e of exempt) lines.push('  ' + e.id + '  ' + (e.what || '') + '  判据：' + (e.criteria || ''));
    process.stdout.write(lines.join('\n') + '\n');
    return 0;
  }
  if (onlyExempt) {
    if (json) { process.stdout.write(JSON.stringify({ exempt: exempt }, null, 2) + '\n'); return 0; }
    for (const e of exempt) process.stdout.write('豁免 ' + e.id + '\n  是什么：' + (e.what || '') + '\n  为什么不该合：' + (e.criteria || '') + '\n\n');
    return 0;
  }
  const q = rest.join(' ').trim();
  if (q.length === 0) {
    process.stderr.write('要给查询词：node scripts/find-reuse.mjs toast（或 --all）\n');
    return 2;
  }
  const hits = fams.filter(function (f) { return hit(f, q); });
  const ex = exempt.filter(function (e) { return hit(e, q); });
  if (hits.length === 0 && ex.length === 0) {
    if (json) { process.stdout.write(JSON.stringify({ query: q, hit: false, hint: HINT(q) }, null, 2) + '\n'); return 3; }
    process.stdout.write(HINT(q) + '\n');
    return 3;
  }
  if (json) { process.stdout.write(JSON.stringify({ query: q, hit: true, families: hits, exempt: ex }, null, 2) + '\n'); return 0; }
  const lines = [];
  for (const fam of hits) { lines.push(printFamily(fam, c)); lines.push(''); }
  for (const e of ex) lines.push('（豁免）' + e.id + '：' + (e.what || '') + '\n  不该合，因为：' + (e.criteria || '') + '\n');
  process.stdout.write(lines.join('\n') + '\n');
  return 0;
}

function HINT(q) {
  return [
    '未登记：reuse-index 里没有「' + q + '」这一族。',
    '先别写第二份——把族登记进 docs/facts/reuse-index.json（id / capability / canonical / status / upstream），',
    '再实现；登记 = 声明这是唯一的。若确认是「不该合」的情况，登记到 exempt 段并写判据。',
    '查已有：node scripts/find-reuse.mjs --all；查豁免：--exempt。'
  ].join('\n');
}

process.exit(main(process.argv.slice(2)));
