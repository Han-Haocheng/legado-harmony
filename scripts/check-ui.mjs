#!/usr/bin/env node
'use strict';
/**
 * check-ui.mjs —— UI 门禁唯一实现（2026-12-13 简化口径：check-ui-tokens.mjs + check-ui-kit.mjs 合并，替换即删除）
 *
 * 判据（颜色强制；基线棘轮只降不升）：
 *   hex        字符串字面量里的整串十六进制色值：#RGB / #RGBA / #RRGGBB / #AARRGGBB（按出现次数）
 *   colorEnum  Color.White / Color.Black 直用（按出现次数；其它 Color.<枚举> 不在本批判据内）
 *
 * 作用域：entry/src/main/ets/ui/** 全量 .ets；排除 ui/theme/**（令牌层本体：色值在那里是「定义」
 * 而不是页面取色点，由令牌层评审管——理由随迁自 ui-tokens-baseline.json 的 whitelist[theme/**]）。
 *
 * 几何放宽（2026-12-13 用户令 #183）：字号 / 圆角 / 间距字面量**解禁**——组件内部自有几何，
 * 逐处棘轮的维护成本高于收益；旧 tokens 的 fontSize/radius/spacing 与旧 kit 的 dimen/radius
 * 计数与基线全部删除，不再统计、不再棘轮。
 *
 * 结构四指标（toast 收编 / 手拼返回键 / 深嵌套 / 同名 struct）**不在本脚本**：实测它们一直在
 * check-no-dup.mjs（toastDirect / uiBackKey / uiHandcraftLayout / uiDupStruct），本脚本不复制
 * 第二份（AGENTS.md §5.1：判据只许一份）；check-no-dup 本批不动（保留现状）。
 *
 * 判据是「不许超过基线」，不是「必须为 0」：scripts/ui-baseline.json 记录每族总数与逐文件计数，
 * 超过即 exit 1 并逐文件打印「变多了」；基线缺失/写坏按 fail-closed 全量超基线判红。
 * 收紧基线：node scripts/check-ui.mjs --emit-baseline > scripts/ui-baseline.json
 * （脚本自带「拒绝更松」校验；要变松必须手改基线文件并在 PR 里解释，脚本不提供放宽开关）。
 *
 * 用法：
 *   node scripts/check-ui.mjs                      # 人读摘要
 *   node scripts/check-ui.mjs --json               # 机读（stdout 只有 JSON）
 *   node scripts/check-ui.mjs --details            # 摘要 + 逐文件命中（配合 --top）
 *   node scripts/check-ui.mjs --top 30             # 逐文件明细条数（默认 15）
 *   node scripts/check-ui.mjs --emit-baseline      # 收紧基线打到 stdout，由调用方重定向
 *   node scripts/check-ui.mjs --root <repo> --baseline <file>
 *
 * 退出码：0 = 未超基线；1 = 超基线；2 = 用法 / 前置错误。
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { EXIT_OK, EXIT_FAIL, EXIT_USAGE, helpText } from './_cli.mjs';
import { parseArgs } from './_args.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, '..');
const SCAN_REL = 'entry/src/main/ets/ui';
const BASELINE_REL = 'scripts/ui-baseline.json';
/** 令牌层本体目录（scope 排除，理由见文件头）。 */
const EXCLUDE_PREFIXES = [SCAN_REL + '/theme/'];

/**
 * 文件白名单（2026-12-13 从 ui-tokens-baseline.json whitelist 原文随迁；reviewBy 2027-06-01）。
 * pattern 相对 ui/ 目录：'a/**' 按前缀匹配，其余按路径相等匹配。白名单文件整体不进计数。
 */
const WHITELIST_FILES = [
  {
    pattern: 'book/manga/MangaReaderView.ets',
    reason: '漫画阅读页在页面位图之上叠半透明白色遮罩（页码底、工具栏浮层）与黑色压暗层，取值必须与图片亮度成对出现。系统 mask 只有黑色档（mask_light #66000000 / mask_regular #99000000 / mask_thick #cc000000），没有白色档；压成不透明令牌会把白色遮罩变成实色块，直接改变视觉（白字/黑字可读性反转）。故只保留与图片遮罩直接相关的白/黑半透明值。',
  },
  {
    pattern: 'widget/WidgetTheme.ets',
    reason: '适配层的 EYE 护眼档整档 8 色（#CCE8CF / #DBEFDE / #C9E3CC / #2B3A2B / #5F6E5F / #4C7A4C / #B6CFB9，另加护眼红 #B23A3A）：护眼模式是产品自定义档位，系统色板无对应档（sysResource.js 的 463 个 ohos_id_color_* 里没有 eye / 护眼 / paper 语义）。本条只覆盖 EYE 档，新增任何其它 hex 一律按违规处理；终态是把这 8 色上移到令牌层（HosEye），迁完删除本条。',
  },
  {
    pattern: 'book/info/BookInfoScreen.ets',
    reason: '书籍详情页从封面位图取主色生成调色板（封面亮/暗两套对比色 + 遮罩），颜色是运行时由图片决定的，无法写成静态令牌；只允许保留与封面取色直接相关的常量。',
  },
  {
    pattern: 'main/explore/ExploreShowScreen.ets',
    reason: '探索页封面缺省占位调色板：6 个色值（#C0633F / #4A7C8C / #7A6BAE / #5C8C5C / #B2833F / #A3556E）与书架、详情页共用，用于「无封面时按书名散列取色并彼此区分」；系统没有「封面占位调色板」令牌语义，且这些色压在不同明亮度的位图上必须保持可区分。本条只豁免本文件的调色板常量，其它新增 hex 一律按违规处理。',
  },
];

const FAMILIES = ['hex', 'colorEnum'];
const FAMILY_LABEL = { hex: 'hex 色值', colorEnum: 'Color.White/Black' };
const BT = String.fromCharCode(96);

const ARG_SPEC = {
  flags: {
    '--json': 'boolean',
    '--help': 'boolean',
    '-h': 'boolean',
    '--details': 'boolean',
    '--emit-baseline': 'boolean',
    '--root': 'string',
    '--baseline': 'string',
    '--top': 'number',
  },
};

const parsed = parseArgs(process.argv.slice(2), ARG_SPEC);
if (parsed.values['--help'] || parsed.values['-h']) {
  process.stdout.write(helpText(import.meta.url) + '\n');
  process.exit(EXIT_OK);
}
if (!parsed.ok) {
  for (const e of parsed.errors) process.stderr.write('错误：' + e + '\n');
  process.exit(EXIT_USAGE);
}
if (parsed.positional.length > 0) {
  process.stderr.write('错误：不接受位置参数：' + parsed.positional.join(' ') + '\n');
  process.exit(EXIT_USAGE);
}

const ROOT = parsed.values['--root'] === undefined ? REPO_ROOT : path.resolve(parsed.values['--root']);
const BASELINE_PATH = parsed.values['--baseline'] === undefined
  ? path.join(ROOT, BASELINE_REL)
  : path.resolve(parsed.values['--baseline']);
const JSON_OUT = parsed.values['--json'] === true;
const DETAILS = parsed.values['--details'] === true;
const EMIT_BASELINE = parsed.values['--emit-baseline'] === true;
const TOP = parsed.values['--top'] === undefined ? 15 : parsed.values['--top'];

function isWhitelisted(relUnderScan) {
  return WHITELIST_FILES.some((w) => w.pattern.endsWith('/**')
    ? relUnderScan.startsWith(w.pattern.slice(0, -2))
    : relUnderScan === w.pattern);
}

/** 递归收集作用域内 .ets（跳过 theme/** 与白名单文件）。 */
function collectFiles(dir) {
  const out = [];
  const walk = (abs) => {
    let entries = [];
    try {
      entries = fs.readdirSync(abs, { withFileTypes: true });
    } catch (e) {
      return;
    }
    for (const ent of entries) {
      if (ent.name === 'node_modules' || ent.name === 'oh_modules' || ent.name === '.git') continue;
      const full = path.join(abs, ent.name);
      const rel = path.relative(ROOT, full).split(path.sep).join('/');
      if (EXCLUDE_PREFIXES.some((p) => rel.startsWith(p))) continue;
      if (ent.isDirectory()) { walk(full); continue; }
      if (!ent.isFile() || !ent.name.endsWith('.ets')) continue;
      const relUnderScan = rel.slice(SCAN_REL.length + 1);
      if (isWhitelisted(relUnderScan)) continue;
      out.push(rel);
    }
  };
  walk(path.join(ROOT, dir));
  return out.sort();
}

/** 去掉注释但保留行数与空白（判据只数代码）；字符串原样保留。 */
function stripComments(src) {
  let out = '';
  let i = 0;
  const n = src.length;
  let state = 'code';
  while (i < n) {
    const ch = src[i];
    const next = i + 1 < n ? src[i + 1] : '';
    if (state === 'code') {
      if (ch === '/' && next === '/') { state = 'line'; out += '  '; i += 2; continue; }
      if (ch === '/' && next === '*') { state = 'block'; out += '  '; i += 2; continue; }
      if (ch === '\'' || ch === '"' || ch === BT) { state = ch; out += ch; i++; continue; }
      out += ch;
      i++;
      continue;
    }
    if (state === 'line') {
      if (ch === '\n') { state = 'code'; out += '\n'; i++; continue; }
      out += ch === '\t' ? '\t' : ' ';
      i++;
      continue;
    }
    if (state === 'block') {
      if (ch === '*' && next === '/') { state = 'code'; out += '  '; i += 2; continue; }
      out += ch === '\n' ? '\n' : ' ';
      i++;
      continue;
    }
    if (ch === '\\') { out += ch + next; i += 2; continue; }
    if (ch === state) { state = 'code'; out += ch; i++; continue; }
    out += ch;
    i++;
  }
  return out;
}

const RE_HEX = /(['"])#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})\1/g;
const RE_COLOR_ENUM = /\bColor\.(?:White|Black)\b/g;

function countMatches(text, re) {
  const hits = text.match(re);
  return hits === null ? 0 : hits.length;
}

const files = collectFiles(SCAN_REL);
const perFamily = {};
for (const fam of FAMILIES) perFamily[fam] = { total: 0, files: {} };
let scanned = 0;

for (const rel of files) {
  let raw = '';
  try {
    raw = fs.readFileSync(path.join(ROOT, rel), 'utf8');
  } catch (e) {
    continue;
  }
  scanned++;
  const code = stripComments(raw);
  const counts = {
    hex: countMatches(code, RE_HEX),
    colorEnum: countMatches(code, RE_COLOR_ENUM),
  };
  for (const fam of FAMILIES) {
    if (counts[fam] > 0) {
      perFamily[fam].total += counts[fam];
      perFamily[fam].files[rel] = counts[fam];
    }
  }
}

function readBaseline() {
  if (!fs.existsSync(BASELINE_PATH)) return null;
  try {
    return JSON.parse(fs.readFileSync(BASELINE_PATH, 'utf8'));
  } catch (e) {
    return { corrupt: true };
  }
}

const baseline = readBaseline();
if (baseline === null) {
  process.stderr.write('警告：基线缺失（' + BASELINE_PATH + '）——fail-closed，全部计为超基线\n');
} else if (baseline.corrupt) {
  process.stderr.write('警告：基线写坏（JSON 解析失败）——fail-closed，全部计为超基线\n');
}

function baseTotalOf(fam) {
  if (baseline === null || baseline.corrupt || !baseline.families || !baseline.families[fam]) return 0;
  return baseline.families[fam].total;
}
function baseFilesOf(fam) {
  if (baseline === null || baseline.corrupt || !baseline.families || !baseline.families[fam]) return {};
  return baseline.families[fam].files || {};
}

function topOf(filesMap, limit) {
  return Object.keys(filesMap)
    .map((f) => ({ file: f, count: filesMap[f] }))
    .sort((a, b) => b.count - a.count || (a.file < b.file ? -1 : 1))
    .slice(0, limit);
}

// 收紧基线：把新基线打到 stdout 由调用方重定向（脚本不持写基线开关，也就没有「放宽」路径；
// 要变松必须手改基线文件并在 PR 里解释）。
if (EMIT_BASELINE) {
  if (baseline !== null && !baseline.corrupt) {
    const grown = [];
    for (const fam of FAMILIES) {
      if (perFamily[fam].total > baseTotalOf(fam)) grown.push(fam + '(' + baseTotalOf(fam) + '→' + perFamily[fam].total + ')');
    }
    if (grown.length > 0) {
      process.stderr.write('拒绝生成更松的基线：' + grown.join('、') + '（只许降）\n');
      process.exit(EXIT_USAGE);
    }
  }
  const doc = {
    note: 'check-ui.mjs 的棘轮基线（2026-12-13 合并口径：只统计颜色 hex/colorEnum 两族，字号/圆角/间距几何已解禁不再统计）：每族总数 + 逐文件计数，只许降不许升。收紧方式：node scripts/check-ui.mjs --emit-baseline > scripts/ui-baseline.json（脚本自带「拒绝更松」校验）。基线缺失/写坏按 fail-closed 判红。',
    scope: SCAN_REL + '/**（排除 ' + EXCLUDE_PREFIXES.join('、') + '；白名单 ' + WHITELIST_FILES.length + ' 个文件）',
    generatedAt: new Date().toISOString(),
    families: {},
  };
  for (const fam of FAMILIES) doc.families[fam] = { total: perFamily[fam].total, files: perFamily[fam].files };
  process.stdout.write(JSON.stringify(doc, null, 2) + '\n');
  process.exit(EXIT_OK);
}

const violations = [];
const familyRows = [];
for (const fam of FAMILIES) {
  const baseTotal = baseTotalOf(fam);
  const now = perFamily[fam].total;
  const over = now - baseTotal;
  const grown = [];
  const baseFiles = baseFilesOf(fam);
  for (const f of Object.keys(perFamily[fam].files)) {
    const before = baseFiles[f] === undefined ? 0 : baseFiles[f];
    if (perFamily[fam].files[f] > before) grown.push({ file: f, now: perFamily[fam].files[f], before: before });
  }
  familyRows.push({ id: fam, now: now, base: baseTotal, over: over > 0 ? over : 0, grown: grown });
  if (over > 0 || grown.length > 0) violations.push({ id: fam, over: over > 0 ? over : 0, grown: grown });
}

const ok = violations.length === 0;

if (JSON_OUT) {
  const doc = {
    ok: ok,
    scope: SCAN_REL,
    excluded: EXCLUDE_PREFIXES,
    whitelisted: WHITELIST_FILES.map((w) => w.pattern),
    scanned: scanned,
    families: {},
    violations: violations,
  };
  for (const row of familyRows) {
    doc.families[row.id] = {
      total: row.now,
      baseline: row.base,
      over: row.over,
      top: topOf(perFamily[row.id].files, TOP),
    };
  }
  process.stdout.write(JSON.stringify(doc, null, 2) + '\n');
  process.exit(ok ? EXIT_OK : EXIT_FAIL);
}

process.stdout.write('check-ui  作用域 ' + SCAN_REL + '/**（排除 ' + EXCLUDE_PREFIXES.join('、') + '；白名单 ' + WHITELIST_FILES.length + ' 文件）\n');
process.stdout.write('扫描 ' + scanned + ' 个 .ets；2026-12-13 简化口径：只统计颜色两族，字号/圆角/间距几何字面量已解禁\n');
process.stdout.write('族：' + String(FAMILIES.length) + '\n');
for (const row of familyRows) {
  const mark = row.over > 0 || row.grown.length > 0 ? '红' : '降';
  process.stdout.write('  ' + mark + ' ' + row.id.padEnd(10) + String(row.now).padStart(6)
    + '（基线 ' + row.base + '，多余 ' + String(row.over) + '）  ' + FAMILY_LABEL[row.id] + '\n');
}
if (DETAILS) {
  for (const row of familyRows) {
    const list = topOf(perFamily[row.id].files, TOP);
    process.stdout.write('  -- ' + row.id + ' Top ' + list.length + ' 文件：\n');
    if (list.length === 0) process.stdout.write('     （无命中）\n');
    for (const item of list) process.stdout.write('     ' + String(item.count).padStart(4) + '  ' + item.file + '\n');
  }
}
if (!ok) {
  process.stdout.write('违规：\n');
  for (const v of violations) {
    process.stdout.write('  ' + v.id + ' 超基线 ' + v.over + ' 个');
    if (v.grown.length > 0) {
      process.stdout.write('；变多的文件：'
        + v.grown.slice(0, 10).map((g) => g.file + '(' + g.before + '→' + g.now + ')').join('、'));
    }
    process.stdout.write('\n');
  }
  process.stdout.write('结果: FAIL（' + violations.length + ' 项）\n');
  process.exit(EXIT_FAIL);
}
process.stdout.write('结果: PASS（' + FAMILIES.length + ' 族均未上涨）\n');
process.exit(EXIT_OK);
