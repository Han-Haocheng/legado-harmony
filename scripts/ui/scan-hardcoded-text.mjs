#!/usr/bin/env node
/**
 * scan-hardcoded-text.mjs — ArkTS 里「未迁移的中文硬编码文案」扫描器（只读）。
 *
 * 口径（严格版，见 harmony/scripts/ui/string-resources.md 第 13 节）：
 *   计入（未迁移）：注释外、面向用户位置上的中文字面量（含模板串），即含至少一个 CJK 汉字的字符串
 *   排除：注释（行/块）、纯中文标点、纯符号、logger/hilog/console 日志串、资源名、ASCII 串
 *   已迁移：$r('app.string.*') / $r('app.strarray.*') 调用点数
 *   进度 = 已迁移 / (已迁移 + 未迁移)
 *
 * 用法：
 *   node harmony/scripts/ui/scan-hardcoded-text.mjs [--root <repo>] [--depth 3] [--json] [--top N]
 *        [--baseline <json>] [--compare <json>]
 * 退出码：恒 0（度量工具，不是门禁）。
 */
import { existsSync, mkdirSync, readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';

const CJK = /[\u3400-\u4dbf\u4e00-\u9fff\uf900-\ufaff]/;
// UI 位置一：UI 组件/展示方法调用的第一个参数
const UI_CALL = /(?:^|[^\w$])(Text|Button|Span|Title|Subtitle|Label|Description|Heading|MenuItem|Select|TextInput|TextArea|Toggle|Checkbox|Radio|AlertDialog|showToast|toast|message|alert|confirm|promptAction|showDialog|openDialog|accessibilityText|accessibilityDescription|a11yText|prefixed|banner|tip|notice)\s*\(\s*$/;
// UI 位置二：组件参数里的展示型属性
const UI_PROP = /(?:^|[^\w$.])(text|title|subtitle|label|description|message|hint|placeholder|content|summary|option|confirm|cancel|okText|cancelText|negativeText|positiveText|emptyText|hintText|tip|banner|notice|header|footer)\s*:\s*$/;
// UI 位置三：展示型属性是数组字面量时，数组元素同样是文案（如 displayEntries: ['A','B']）
const UI_ARRAY = /(?:^|[^\w$.])(displayEntries|entries|options|items|labels|hints|messages|descriptions|tips|names|texts|titles|values)\s*:\s*\[[^\]]*$/;
// UI 位置四：对话框按钮对象里的文案（primaryButton: { value: '...' }）
const UI_ACTION = /(?:primaryButton|secondaryButton|leftButton|rightButton|buttons?|action)\s*:\s*\{[^{}]*$/;
const LOGGER = /\b(hilog|console|Log|Logger|LogUtils|LogHelper|print|trace|debug)\b\s*[.(]/;
const ERROR_CTX = /\b(Error|Exception|throw)\b/;
const QUOTES = ['"', "'", '\x60'];
// 调试页白名单（Lead 2026-11-21 批准，仅这三条）：路径含 /debug/、文件名以 Debug 结尾、ui/widget/WidgetGallery*
const DEBUG_RE = /(?:^|\/)debug\/|Debug$|(?:^|\/)WidgetGallery[^/]*$/;
const DEBUG_MARKER = 'DEBUG-ONLY';
let BROAD = false;

export function stripComments(src) {
  const out = src.split('');
  let i = 0, state = null;
  while (i < src.length) {
    const c = src[i];
    if (state === 'line') { if (c === '\n') state = null; else out[i] = ' '; i++; continue; }
    if (state === 'block') {
      if (c === '*' && src[i + 1] === '/') { out[i] = ' '; out[i + 1] = ' '; i += 2; state = null; continue; }
      if (c !== '\n') out[i] = ' ';
      i++;
      continue;
    }
    if (state) {
      if (c === '\\') { i += 2; continue; }
      if (c === state) state = null;
      i++;
      continue;
    }
    if (c === '/' && src[i + 1] === '/') { state = 'line'; out[i] = ' '; out[i + 1] = ' '; i += 2; continue; }
    if (c === '/' && src[i + 1] === '*') { state = 'block'; out[i] = ' '; out[i + 1] = ' '; i += 2; continue; }
    if (QUOTES.indexOf(c) >= 0) { state = c; i++; continue; }
    i++;
  }
  return out.join('');
}

function scanLiterals(src) {
  const out = [];
  let i = 0;
  while (i < src.length) {
    const c = src[i];
    if (QUOTES.indexOf(c) >= 0) {
      const q = c;
      let j = i + 1, body = '';
      while (j < src.length) {
        if (src[j] === '\\') { body += src[j + 1] || ''; j += 2; continue; }
        if (src[j] === q) break;
        body += src[j];
        j++;
      }
      out.push({ start: i, end: j, body, quote: q });
      i = j + 1;
      continue;
    }
    i++;
  }
  return out;
}

function lineOf(src, idx) {
  let n = 1;
  for (let i = 0; i < idx && i < src.length; i++) if (src[i] === '\n') n++;
  return n;
}

export function scanFile(abs, relNoExt, onlyLines, debugFile) {
  const raw = readFileSync(abs, 'utf8');
  const src = stripComments(raw);
  const migrated = (src.match(/\$r\s*\(\s*['"]app\.(?:string|strarray)\./g) || []).length;
  const pending = [];
  const errorMessages = [];
  const logs = [];
  const fragments = [];
  const dataBlobs = [];
  const exempt = [];
  for (const lit of scanLiterals(src)) {
    if (!CJK.test(lit.body)) continue;
    const prefix = src.slice(Math.max(0, lit.start - 200), lit.start);
    const line = lineOf(src, lit.start);
    if (onlyLines && !onlyLines.has(line)) continue;
    if (LOGGER.test(prefix) && /\([^()]*$/.test(prefix)) { logs.push({ line, text: lit.body.slice(0, 40) }); continue; }
    if (ERROR_CTX.test(prefix) && /\(\s*$|,\s*$/.test(prefix)) { errorMessages.push({ line, text: lit.body.slice(0, 40) }); continue; }
    const isUi = UI_CALL.test(prefix) || UI_PROP.test(prefix) || UI_ARRAY.test(prefix) || (UI_ACTION.test(prefix) && /(?:value|text|label)\s*:\s*$/.test(prefix)) || (BROAD && /(?:^|[^\w$])[\w$.]*\s*\+\s*$/.test(prefix));
    if (isUi) {
      if (debugFile) { exempt.push({ line, text: lit.body.slice(0, 60) }); continue; }
      pending.push({ line, text: lit.body.slice(0, 60) });
      continue;
    }
    // 非 UI 位置：长串视为数据表（繁简字典、词表），短串记为「疑似片段」
    if (lit.body.length > 120) { dataBlobs.push({ line, text: lit.body.slice(0, 40), len: lit.body.length }); continue; }
    fragments.push({ line, text: lit.body.slice(0, 60) });
  }
  return {
    file: relNoExt, migrated, pending: pending.length,
    fragments: fragments.length, dataBlobs: dataBlobs.length,
    errorMessages: errorMessages.length, logs: logs.length,
    exempt: exempt.length, debugFile: !!debugFile,
    hasMarker: debugFile ? raw.indexOf(DEBUG_MARKER) >= 0 : true,
    samples: pending.slice(0, 5), fragmentSamples: fragments.slice(0, 3), exemptSamples: exempt.slice(0, 3),
  };
}

function walk(dir, out) {
  for (const n of readdirSync(dir)) {
    const abs = join(dir, n);
    let st;
    try { st = statSync(abs); } catch { continue; }
    if (st.isDirectory()) walk(abs, out);
    else if (n.endsWith('.ets') || n.endsWith('.ts')) out.push(abs);
  }
  return out;
}

import { execFileSync } from 'node:child_process';

const ETS_MARKER = 'harmony/entry/src/main/ets/';

function relKey(p) {
  if (!p) return null;
  if (!p.endsWith('.ets') && !p.endsWith('.ts')) return null;
  const idx = p.indexOf(ETS_MARKER);
  if (idx < 0) return null;
  return p.slice(idx + ETS_MARKER.length).replace(/\.(ets|ts)$/, '');
}

/** 取「本轮改动」：文件集合 + 每个文件的新增行号（未跟踪文件视为全新增） */
export function changedFiles(root, since) {
  const run = (args) => {
    try { return execFileSync('git', ['-C', root, ...args], { encoding: 'utf8' }); } catch { return ''; }
  };
  const files = new Set();
  const added = new Map();
  const push = (rel, lineNo) => {
    if (!added.has(rel)) added.set(rel, new Set());
    added.get(rel).add(lineNo);
  };
  // 已跟踪文件：解析 diff 里的新增行
  // 与工作树比较：既含 since 之后的提交，也含当前未提交改动
  const diffArgs = since ? ['diff', '-U0', since] : ['diff', '-U0', 'HEAD'];
  const diff = run(diffArgs);
  let curRel = null;
  for (const line of diff.split('\n')) {
    if (line.indexOf('+++ b/') === 0) { curRel = relKey(line.slice(6).trim()); if (curRel) files.add(curRel); continue; }
    const hunk = /^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@/.exec(line);
    if (hunk && curRel) {
      const start = Number(hunk[1]);
      const count = hunk[2] === undefined ? 1 : Number(hunk[2]);
      for (let i = 0; i < count; i++) push(curRel, start + i);
    }
  }
  // 未跟踪文件：整体视为新增
  const worktreeSet = new Set();
  for (const line of run(['diff', '--name-only', 'HEAD']).split('\n')) {
    const rel = relKey(line.trim());
    if (rel) worktreeSet.add(rel);
  }
  for (const line of run(['ls-files', '--others', '--exclude-standard']).split('\n')) {
    const rel = relKey(line.trim());
    if (!rel) continue;
    worktreeSet.add(rel);
    files.add(rel);
    added.set(rel, null);
  }
  // 基线陈旧度：since 覆盖到的文件里，有多少不在「当前工作树改动」内
  let staleCount = 0;
  for (const rel of files) if (!worktreeSet.has(rel)) staleCount++;
  return { files, added, total: files.size, staleCount };
}

export function runScan(opts) {
  const root = resolve(opts.root || process.cwd());
  const etsRoot = join(root, 'harmony/entry/src/main/ets');
  let files = walk(etsRoot, []).sort();
  let addedLines = null;
  let baselineInfo = null;
  if (opts.changed) {
    const changed = changedFiles(root, opts.since);
    addedLines = changed.added;
    if (opts.since) {
      const stalePct = changed.total ? Math.round(1000 * changed.staleCount / changed.total) / 10 : 0;
      baselineInfo = { since: opts.since, total: changed.total, stale: changed.staleCount, stalePct, threshold: 30, tooOld: stalePct > 30 };
    }
    files = files.filter((abs) => {
      const rel = relative(etsRoot, abs).split('\\').join('/').replace(/\.(ets|ts)$/, '');
      return changed.files.has(rel);
    });
  }
  const rows = [];
  for (const abs of files) {
    const rel = relative(etsRoot, abs).split('\\').join('/').replace(/\.(ets|ts)$/, '');
    const debugFile = DEBUG_RE.test(rel);
    const r = scanFile(abs, rel, addedLines ? addedLines.get(rel) : undefined, debugFile);
    if (r.migrated + r.pending + r.fragments + r.dataBlobs + r.logs + r.errorMessages + r.exempt === 0) continue;
    rows.push(r);
  }
  const depth = opts.depth == null ? 3 : opts.depth;
  const dirMap = new Map();
  for (const r of rows) {
    const segs = r.file.split('/');
    const key = segs.length > depth ? segs.slice(0, depth).join('/') : (segs.slice(0, -1).join('/') || '(root)');
    const d = dirMap.get(key) || { dir: key, migrated: 0, pending: 0, files: 0 };
    d.migrated += r.migrated;
    d.pending += r.pending;
    d.files++;
    dirMap.set(key, d);
  }
  const dirs = [...dirMap.values()].sort((a, b) => b.pending - a.pending || b.migrated - a.migrated);
  const sum = rows.reduce((acc, r) => {
    acc.migrated += r.migrated;
    acc.pending += r.pending;
    acc.errorMessages += r.errorMessages;
    acc.logs += r.logs;
    acc.fragments += r.fragments;
    acc.dataBlobs += r.dataBlobs;
    acc.exempt += r.exempt;
    return acc;
  }, { migrated: 0, pending: 0, errorMessages: 0, logs: 0, fragments: 0, dataBlobs: 0, exempt: 0 });
  const total = sum.migrated + sum.pending;
  return {
    baselineInfo,
    files: rows.length,
    rows: rows.sort((a, b) => b.pending - a.pending || a.file.localeCompare(b.file)),
    dirs, sum, total, depth,
    ratio: total ? Math.round(1000 * sum.migrated / total) / 10 : 100,
  };
}

export function filterScan(r, prefixes) {
  const rows = r.rows.filter((row) => prefixes.some((p) => row.file.indexOf(p) === 0));
  const sum = rows.reduce((acc, row) => {
    acc.migrated += row.migrated;
    acc.pending += row.pending;
    acc.errorMessages += row.errorMessages;
    acc.logs += row.logs;
    acc.fragments += row.fragments;
    acc.dataBlobs += row.dataBlobs;
    return acc;
  }, { migrated: 0, pending: 0, errorMessages: 0, logs: 0, fragments: 0, dataBlobs: 0 });
  const total = sum.migrated + sum.pending;
  const dirMap = new Map();
  for (const row of rows) {
    const segs = row.file.split('/');
    const key = segs.slice(0, r.depth).join('/');
    const d = dirMap.get(key) || { dir: key, migrated: 0, pending: 0, files: 0 };
    d.migrated += row.migrated;
    d.pending += row.pending;
    d.files++;
    dirMap.set(key, d);
  }
  return {
    ...r, rows, sum, total: total,
    dirs: [...dirMap.values()].sort((a, b) => b.pending - a.pending),
    ratio: total ? Math.round(1000 * sum.migrated / total) / 10 : 100,
  };
}

function fmt(n, w) {
  const s = String(n);
  return ' '.repeat(Math.max(0, w - s.length)) + s;
}

const USAGE = 'node harmony/scripts/ui/scan-hardcoded-text.mjs [--root <repo>] [--depth 3] [--json] [--top N] [--baseline <json>] [--compare <json>]';

export function main(argv) {
  const opts = { root: process.cwd(), depth: 3, json: false, top: 30, baseline: null, compare: null };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--root') opts.root = argv[++i];
    else if (a === '--depth') opts.depth = Number(argv[++i]);
    else if (a === '--json') opts.json = true;
    else if (a === '--top') opts.top = Number(argv[++i]);
    else if (a === '--only') { opts.only = opts.only || []; opts.only.push(argv[++i]); }
    else if (a === '--changed') opts.changed = true;
    else if (a === '--since') { opts.changed = true; opts.since = argv[++i]; }
    else if (a === '--broad') { opts.broad = true; BROAD = true; }
    else if (a === '--samples') opts.samples = Number(argv[++i]);
    else if (a === '--baseline') opts.baseline = argv[++i];
    else if (a === '--compare') opts.compare = argv[++i];
    else if (a === '-h' || a === '--help') { console.log(USAGE); return 0; }
  }
  let r = runScan(opts);
  const root = resolve(opts.root);
  if (opts.only && opts.only.length) {
    r = filterScan(r, opts.only);
    r.top = opts.top;
  }
  mkdirSync(join(root, '.refs/i18n'), { recursive: true });
  writeFileSync(join(root, '.refs/i18n/hardcoded-scan.json'), JSON.stringify(r, null, 2) + '\n');
  if (opts.json) { console.log(JSON.stringify(r, null, 2)); return 0; }
  console.log('未迁移中文硬编码扫描（只读）');
  console.log('');
  console.log('按目录：');
  console.log('  ' + '目录'.padEnd(42) + '  中文串   已迁移   未迁移');
  for (const d of r.dirs.slice(0, r.top)) {
    const tot = d.migrated + d.pending;
    console.log('  ' + d.dir.padEnd(42) + '  ' + fmt(tot, 6) + '   ' + fmt(d.migrated, 6) + '   ' + fmt(d.pending, 6));
  }
  console.log('');
  console.log('按文件（未迁移降序，前 ' + r.top + '）：');
  console.log('  ' + '文件'.padEnd(50) + '  中文串   已迁移   未迁移');
  for (const row of r.rows.slice(0, r.top)) {
    const tot = row.migrated + row.pending;
    console.log('  ' + row.file.padEnd(50) + '  ' + fmt(tot, 6) + '   ' + fmt(row.migrated, 6) + '   ' + fmt(row.pending, 6));
  }
  console.log('');
  console.log('合计：中文串 ' + r.total + '，已迁移 ' + r.sum.migrated + '，未迁移 ' + r.sum.pending + '（进度 ' + r.ratio + '%）');
  if (opts.samples) {
    console.log('');
    console.log('未迁移样例：');
    for (const row of r.rows.slice(0, 8)) {
      for (const smp of row.samples.slice(0, 3)) console.log('  ' + row.file + ':' + smp.line + '  ' + JSON.stringify(smp.text));
    }
  }
  const noMarker = r.rows.filter((x) => x.debugFile && !x.hasMarker);
  console.log('调试页豁免 ' + r.sum.exempt + ' 处（白名单：路径含 /debug/、文件名以 Debug 结尾、ui/widget/WidgetGallery*）');
  console.log('缺 DEBUG-ONLY 标记：' + noMarker.length + ' 处' + (noMarker.length ? '（' + noMarker.map((x) => x.file).join(', ') + '）' : ''));
  console.log('未计入（非 UI 位置）：疑似片段 ' + r.sum.fragments + ' 处、数据表长串 ' + r.sum.dataBlobs + ' 处、logger ' + r.sum.logs + ' 处、错误消息 ' + r.sum.errorMessages + ' 处');
  if (r.baselineInfo) {
    const b = r.baselineInfo;
    console.log('基线检查（--since ' + b.since + '）：' + b.total + ' 个改动文件中 ' + b.stale + ' 个不在本次工作树改动里（' + b.stalePct + '%，阈值 ' + b.threshold + '%）');
    if (b.tooOld) console.log('  ⚠ 基线过旧：该比例超过 ' + b.threshold + '%，增量口径正在退化成全量，请换新基线 commit');
  }
  console.log('新代码合规率：' + (r.total ? Math.round(1000 * r.sum.migrated / r.total) / 10 : 100) + '%（已迁移 ' + r.sum.migrated + ' / 中文串 ' + r.total + '）');
  if (opts.baseline) {
    writeFileSync(resolve(root, opts.baseline), JSON.stringify(r, null, 2) + '\n');
    console.log('基线已写入 ' + opts.baseline);
  }
  if (opts.compare && existsSync(resolve(root, opts.compare))) {
    const base = JSON.parse(readFileSync(resolve(root, opts.compare), 'utf8'));
    const d = r.total - base.total;
    console.log('对比基线：中文串 ' + base.total + ' → ' + r.total + '（' + (d >= 0 ? '+' : '') + d + '），未迁移 ' + base.sum.pending + ' → ' + r.sum.pending);
  }
  return 0;
}

const isMain = (() => { try { return (process.argv[1] || '').endsWith('scan-hardcoded-text.mjs'); } catch { return false; } })();
if (isMain) process.exitCode = main(process.argv.slice(2));
