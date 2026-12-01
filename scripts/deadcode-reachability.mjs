#!/usr/bin/env node
/**
 * 死代码可达图（deadcode reachability）
 *
 * 从真实入口出发，解析 entry/src/main/ets 下所有 .ets 的 import/export-from/dynamic import，
 * 递归求可达集合；输出「可达 / 不可达」清单，并对每个不可达文件给出「谁在不可达集内 import 它」，
 * 用于证明删除一个文件后它的专属依赖确实变成孤儿。
 *
 * 入口来源（缺一不可，全部从仓内文件读出，不硬编码猜测）：
 *   1 entry/src/main/ets/pages/Index.ets                     （页面注册表指向的页面）
 *   2 entry/src/main/ets/entryability/EntryAbility.ets       （module.json5 abilities[].srcEntry）
 *   3 entry/src/main/resources/base/profile/main_pages.json  （pages[].src）
 *   4 module.json5 里任何 *.json5 的 abilities/extensionAbilities srcEntry
 *   5 代码里的字面量动态引用：new worker.ThreadWorker('entry/ets/workers/X.ets')、import('...')
 *
 * 用法（必须在仓根跑）：
 *   node scripts/deadcode-reachability.mjs                 # 人读摘要
 *   node scripts/deadcode-reachability.mjs --json          # 机器读 JSON（stdout）
 *   node scripts/deadcode-reachability.mjs --json --out .tmp-work/deadcode.json
 * 退出码：0 = 图构建完成（不论有无不可达）；2 = 入口缺失/参数错误。
 */
import fs from 'node:fs';
import path from 'node:path';

const argv = process.argv.slice(2);
const asJson = argv.includes('--json');
const outIdx = argv.indexOf('--out');
const outFile = outIdx >= 0 ? argv[outIdx + 1] : null;
const rootIdx = argv.indexOf('--root');
const ETS_ROOT = path.resolve(rootIdx >= 0 ? argv[rootIdx + 1] : 'entry/src/main/ets');
const MODULE_JSON = path.resolve('entry/src/main/module.json5');
const PAGES_JSON = path.resolve('entry/src/main/resources/base/profile/main_pages.json');

if (!fs.existsSync(ETS_ROOT)) { console.error('ets root not found: ' + ETS_ROOT); process.exit(2); }

/** 递归收集 .ets（排除 given 目录名） */
function walk(dir, acc) {
  for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
    const p = path.join(dir, ent.name);
    if (ent.isDirectory()) walk(p, acc);
    else if (ent.isFile() && ent.name.endsWith('.ets')) acc.push(p);
  }
  return acc;
}

const allFiles = walk(ETS_ROOT, []).sort();
const fileSet = new Set(allFiles);

/** 路径归一化到仓根相对形式（/ 分隔） */
const rel = (abs) => path.relative(process.cwd(), abs).split(path.sep).join('/');

/** 把 './x' 解析成真实文件；找不到返回 null */
function resolveSpec(fromAbs, spec) {
  if (!spec.startsWith('.') && !spec.startsWith('/')) return null; // @ohos/@kit/npm 等外部依赖
  const base = path.resolve(path.dirname(fromAbs), spec);
  const cands = [];
  if (/\.(ets|ts)$/.test(spec)) cands.push(base);
  cands.push(base + '.ets', base + '.ts', path.join(base, 'index.ets'), path.join(base, 'index.ts'));
  for (const c of cands) if (fileSet.has(c)) return c;
  return null;
}

const IMPORT_RE = [
  /\bfrom\s+['"]([^'"]+)['"]/g,
  /\bimport\s*\(\s*['"]([^'"]+)['"]\s*\)/g,
  /^\s*import\s+['"]([^'"]+)['"]/gm,
];
// 动态字面量引用：worker 路径 / 其它 'entry/ets/...' 字符串
const LITERAL_RE = /['"](entry\/ets\/[A-Za-z0-9_./-]+\.ets)['"]/g;

const edges = new Map();   // abs -> Set<abs>
const literalRefs = new Map(); // abs -> Set<abs> (来自字符串字面量)
for (const f of allFiles) {
  const src = fs.readFileSync(f, 'utf8');
  const out = new Set();
  for (const re of IMPORT_RE) {
    re.lastIndex = 0;
    let m;
    while ((m = re.exec(src))) {
      const t = resolveSpec(f, m[1]);
      if (t && t !== f) out.add(t);
    }
  }
  edges.set(f, out);
  const lits = new Set();
  LITERAL_RE.lastIndex = 0;
  let m;
  while ((m = LITERAL_RE.exec(src))) {
    // 'entry/ets/workers/X.ets' -> entry/src/main/ets/workers/X.ets
    // 2026-12-01 修：原先 resolve(dirname(ETS_ROOT), 'entry/ets/...') 会拼成
    // entry/src/main/entry/ets/...（多一层），导致 worker 链整体被误判为不可达。
    // 正确做法：先剥掉字面量里的 `entry/` 前缀，再相对 module 根解析。
    const mapped = path.resolve(path.dirname(ETS_ROOT), m[1].replace(/^entry\//, ''));
    if (fileSet.has(mapped) && mapped !== f) lits.add(mapped);
  }
  if (lits.size) literalRefs.set(f, lits);
}

/** 入口收集 */
const entryReasons = new Map(); // abs -> reason
function addEntry(abs, reason) {
  if (!abs || !fileSet.has(abs)) return;
  if (!entryReasons.has(abs)) entryReasons.set(abs, reason);
}
addEntry(path.join(ETS_ROOT, 'pages/Index.ets'), 'pages/Index.ets (约定入口)');
addEntry(path.join(ETS_ROOT, 'entryability/EntryAbility.ets'), 'entryability/EntryAbility.ets (约定入口)');

if (fs.existsSync(PAGES_JSON)) {
  try {
    const pages = JSON.parse(fs.readFileSync(PAGES_JSON, 'utf8'));
    for (const p of pages.src || []) addEntry(path.join(ETS_ROOT, p + '.ets'), 'main_pages.json 注册页面');
  } catch (e) { console.error('main_pages.json 解析失败: ' + e.message); process.exit(2); }
}
if (fs.existsSync(MODULE_JSON)) {
  const txt = fs.readFileSync(MODULE_JSON, 'utf8');
  const re = /"srcEntry"\s*:\s*"([^"]+)"/g;
  let m;
  while ((m = re.exec(txt))) {
    const abs = path.resolve(path.dirname(MODULE_JSON), m[1]);
    addEntry(abs, 'module.json5 srcEntry');
  }
}
for (const [from, targets] of literalRefs)
  for (const t of targets) addEntry(t, '字符串字面量引用（worker/' + rel(from) + '）');

if (entryReasons.size === 0) { console.error('没有任何入口被解析到，拒绝给出错误结论'); process.exit(2); }

/** BFS 可达 */
const reachable = new Set(addAll());
function addAll() {
  const seen = new Set();
  const stack = [...entryReasons.keys()];
  const all = new Set();
  while (stack.length) {
    const cur = stack.pop();
    if (seen.has(cur)) continue;
    seen.add(cur);
    all.add(cur);
    for (const n of edges.get(cur) || []) if (!seen.has(n)) stack.push(n);
    for (const n of literalRefs.get(cur) || []) if (!seen.has(n)) stack.push(n);
  }
  return all;
}

/** 不可达 + 不可达内部反查 */
const unreachable = allFiles.filter((f) => !reachable.has(f));
const unSet = new Set(unreachable);
const inUnreachableImporters = new Map(); // abs -> [importers within unreachable]
for (const f of unreachable) inUnreachableImporters.set(f, []);
for (const f of unreachable) {
  for (const t of edges.get(f) || []) if (unSet.has(t)) inUnreachableImporters.get(t).push(f);
}
const lineCount = (abs) => fs.readFileSync(abs, 'utf8').split('\n').length;

const rows = unreachable.map((f) => ({
  file: rel(f),
  lines: lineCount(f),
  importedByUnreachable: inUnreachableImporters.get(f).map(rel).sort(),
}));
// 根孤儿 = 不可达集内没有其它不可达文件 import 它（即「入口级」孤儿）
const roots = rows.filter((r) => r.importedByUnreachable.length === 0);

const result = {
  etsRoot: rel(ETS_ROOT),
  totalFiles: allFiles.length,
  reachableFiles: reachable.size,
  unreachableFiles: unreachable.length,
  unreachableLines: rows.reduce((a, r) => a + r.lines, 0),
  entries: [...entryReasons.entries()].map(([k, v]) => ({ file: rel(k), reason: v })).sort((a, b) => a.file.localeCompare(b.file)),
  unreachable: rows.sort((a, b) => a.file.localeCompare(b.file)),
  orphanRoots: roots.map((r) => r.file),
};

if (outFile) fs.writeFileSync(path.resolve(outFile), JSON.stringify(result, null, 2) + '\n');
if (asJson) { console.log(JSON.stringify(result, null, 2)); process.exit(0); }

console.log('[deadcode-reachability] root=' + result.etsRoot);
console.log('[deadcode-reachability] 入口 ' + result.entries.length + ' 个:');
for (const e of result.entries) console.log('  + ' + e.file + '  <- ' + e.reason);
console.log('[deadcode-reachability] 总 .ets=' + result.totalFiles + '  可达=' + result.reachableFiles + '  不可达=' + result.unreachableFiles + '  不可达行数=' + result.unreachableLines);
if (!rows.length) { console.log('[deadcode-reachability] 没有不可达文件'); process.exit(0); }
console.log('[deadcode-reachability] 不可达清单:');
for (const r of rows) {
  const who = r.importedByUnreachable.length ? '  <= ' + r.importedByUnreachable.map((x) => x.replace(/^entry\/src\/main\/ets\//, '')).join(', ') : '  <- 孤儿根';
  console.log('  - ' + r.file + '  (' + r.lines + ' 行)' + who);
}
process.exit(0);
