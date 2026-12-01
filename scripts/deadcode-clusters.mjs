#!/usr/bin/env node
/**
 * 不可达簇报告（deadcode cluster report）
 *
 * 输入：scripts/deadcode-reachability.mjs --json --out <file> 的产物（同一口径的「可达 / 不可达」清单）。
 * 输出：按簇聚合的接线距离指标 + 每个不可达文件的「被可达文件按名提及」候选。
 *
 * 为什么需要第二个指标：不可达文件按定义**不会**被任何可达文件 import（否则它就可达了），
 * 所以「依赖它但可达的文件数」恒为 0，不能用来判断接线距离。这里给三个可复算的替代量：
 *   1) reachableImported        —— 簇成员 import 了多少个**可达**文件（说明它们挂在产品核心上）；
 *   2) membersImportingReachable —— 簇内有几个成员至少 import 了一个可达文件；
 *   3) mentionedByReachable     —— 成员的导出名被多少**可达**文件按名字提到（注释/文档/重复定义都算），
 *      这是「差一条 import」的候选集，需要人工判读（字符串常量、注释提及会误报）。
 *
 * 用法（仓根）：
 *   node scripts/deadcode-clusters.mjs --in .tmp-work/deadcode-reachability.json [--json]
 */
import fs from 'node:fs';
import path from 'node:path';

const argv = process.argv.slice(2);
const inIdx = argv.indexOf('--in');
const IN = path.resolve(inIdx >= 0 ? argv[inIdx + 1] : '.tmp-work/deadcode-reachability.json');
const asJson = argv.includes('--json');
const ETS_ROOT = path.resolve('entry/src/main/ets');
const rel = (abs) => path.relative(process.cwd(), abs).split(path.sep).join('/');

if (!fs.existsSync(IN)) {
  console.error('找不到可达图产物: ' + IN + '\n先跑: node scripts/deadcode-reachability.mjs --json --out ' + IN);
  process.exit(2);
}
const graph = JSON.parse(fs.readFileSync(IN, 'utf8'));
const rows = graph.unreachable;

const allEts = [];
const walk = (dir) => {
  for (const e of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, e.name);
    if (e.isDirectory()) walk(p);
    else if (e.name.endsWith('.ets')) allEts.push(rel(p));
  }
};
walk(ETS_ROOT);
const unreachableSet = new Set(rows.map((r) => r.file));
const reachable = allEts.filter((f) => !unreachableSet.has(f));
const reachableAbs = new Set(reachable.map((f) => path.resolve(f)));

const IMPORT_RE = [
  /\bfrom\s+['"]([^'"]+)['"]/g,
  /\bimport\s*\(\s*['"]([^'"]+)['"]\s*\)/g,
  /^\s*import\s+['"]([^'"]+)['"]/gm,
];
function resolveSpec(fromAbs, spec) {
  if (!spec.startsWith('.') && !spec.startsWith('/')) return null;
  const base = path.resolve(path.dirname(fromAbs), spec);
  for (const c of [base, base + '.ets', base + '.ts', path.join(base, 'index.ets'), path.join(base, 'index.ts')]) {
    if (reachableAbs.has(c)) return rel(c);
  }
  return null;
}

const clusterOf = (r) => {
  const s = r.toLowerCase();
  if (/manga|translat/.test(s)) return 'manga/translation';
  if (/readaloud|read_aloud/.test(s)) return 'readaloud';
  if (/(^|\/)rss(\/|\.|$)|rss/.test(s)) return 'rss';
  if (/(^|\/)ai(\/|\.|$)|aihelper|aichat|openai|llm/.test(s)) return 'ai';
  return 'other';
};

const reachSrc = new Map(reachable.map((f) => [f, fs.readFileSync(f, 'utf8')]));
const enriched = rows.map((r) => {
  const abs = path.resolve(r.file);
  const src = fs.readFileSync(abs, 'utf8');
  const reachImports = new Set();
  for (const re of IMPORT_RE) {
    re.lastIndex = 0;
    let m;
    while ((m = re.exec(src))) {
      const t = resolveSpec(abs, m[1]);
      if (t) reachImports.add(t);
    }
  }
  const names = [...src.matchAll(/export\s+(?:default\s+)?(?:class|function|interface|const|enum|struct)\s+([A-Za-z_$][\w$]*)/g)].map((m) => m[1]);
  const mentioned = [];
  if (names.length) {
    const res = names.map((n) => new RegExp('\\b' + n + '\\b'));
    for (const [f, s] of reachSrc) if (res.some((re) => re.test(s))) mentioned.push(f);
  }
  return {
    file: r.file,
    lines: r.lines,
    cluster: clusterOf(r.file),
    importedByUnreachable: r.importedByUnreachable.length,
    reachableImports: [...reachImports].sort(),
    mentionedByReachable: mentioned.sort(),
    exportNames: names,
  };
});

const clusters = {};
for (const r of enriched) {
  const c = (clusters[r.cluster] ||= {
    files: 0, lines: 0, reachableImported: new Set(), membersImportingReachable: 0,
    mentionedFiles: 0, mentionSources: new Set(), orphanRoots: 0,
  });
  c.files++;
  c.lines += r.lines;
  for (const t of r.reachableImports) c.reachableImported.add(t);
  if (r.reachableImports.length) c.membersImportingReachable++;
  if (r.mentionedByReachable.length) {
    c.mentionedFiles++;
    for (const f of r.mentionedByReachable) c.mentionSources.add(f);
  }
  if (r.importedByUnreachable === 0) c.orphanRoots++;
}
const summary = {};
for (const [k, v] of Object.entries(clusters)) {
  summary[k] = {
    files: v.files,
    lines: v.lines,
    reachableImported: v.reachableImported.size,
    membersImportingReachable: v.membersImportingReachable,
    mentionedByReachableFiles: v.mentionedFiles,
    mentionedByDistinctFiles: v.mentionSources.size,
    orphanRoots: v.orphanRoots,
  };
}

const otherByDir = {};
for (const r of enriched.filter((x) => x.cluster === 'other')) {
  const seg = r.file.replace('entry/src/main/ets/', '').split('/');
  const key = seg.length > 1 ? seg.slice(0, 2).join('/') : seg[0];
  const o = (otherByDir[key] ||= { files: 0, lines: 0, reachableImported: new Set() });
  o.files++;
  o.lines += r.lines;
  for (const t of r.reachableImports) o.reachableImported.add(t);
}
const otherByDirOut = Object.entries(otherByDir)
  .sort((a, b) => b[1].files - a[1].files || b[1].lines - a[1].lines)
  .map(([dir, v]) => ({ dir, files: v.files, lines: v.lines, reachableImported: v.reachableImported.size }));

const result = {
  source: rel(IN),
  totalFiles: graph.totalFiles,
  reachableFiles: graph.reachableFiles,
  unreachableFiles: graph.unreachableFiles,
  unreachableLines: graph.unreachableLines,
  clusters: summary,
  otherByDir: otherByDirOut,
  rows: enriched,
};
if (asJson) {
  console.log(JSON.stringify(result, null, 2));
  process.exit(0);
}
console.log('[deadcode-clusters] source=' + result.source + ' 总=' + result.totalFiles + ' 可达=' + result.reachableFiles + ' 不可达=' + result.unreachableFiles + ' 行=' + result.unreachableLines);
for (const [k, v] of Object.entries(summary)) {
  console.log('  ' + k.padEnd(18) + ' 文件=' + String(v.files).padStart(3) + ' 行=' + String(v.lines).padStart(6) +
    ' 引可达=' + String(v.reachableImported).padStart(2) + ' 含可达成员=' + String(v.membersImportingReachable).padStart(3) +
    ' 被提及=' + String(v.mentionedByReachableFiles).padStart(2) + '/' + String(v.mentionedByDistinctFiles).padStart(3) +
    ' 孤儿根=' + v.orphanRoots);
}
console.log('[deadcode-clusters] other 簇按目录细分：');
for (const o of otherByDirOut) {
  console.log('  ' + o.dir.padEnd(24) + ' 文件=' + String(o.files).padStart(3) + ' 行=' + String(o.lines).padStart(6) + ' 引可达=' + o.reachableImported);
}
console.log('[deadcode-clusters] 被可达文件按名提及的不可达条目（需人工判读注释/字符串误报）：');
for (const r of enriched.filter((x) => x.mentionedByReachable.length)
  .sort((a, b) => b.mentionedByReachable.length - a.mentionedByReachable.length).slice(0, 30)) {
  console.log('  ' + String(r.mentionedByReachable.length).padStart(2) + '  ' + r.file.replace('entry/src/main/ets/', ''));
}
