#!/usr/bin/env node
'use strict';
/**
 * check-ui-kit.mjs -- 设计令牌单源门禁（arkui-kit HAR 路线；基线棘轮，不进合并门禁）
 *
 * 取代 check-ui-tokens.mjs（后者只扫 entry/src/main/ets/ui/** 且把 ui/theme/** 排除在外，
 * 于是「ui/ 以外」与「主题层自己」两片盲区从来没被守过）。本脚本按三批 2A 口径重写：
 *
 * 作用域：entry/src/main/ets/** 全量 .ets（不只 ui/）。
 * 白名单：entry/src/main/ets/kit/**（旧源码同步残留目录，若存在）、任何 oh_modules/**。
 *
 * 三条判据（只数代码，不数注释）：
 *   hex        字符串字面量里的整串十六进制色值：#RGB / #RGBA / #RRGGBB / #AARRGGBB（按出现次数）
 *   dimen      尺寸字面量：.fontSize(<数字) / .padding(<数字) / .margin(<数字)（按出现次数）
 *   colorEnum  Color.White / Color.Black 直用（按出现次数；其它 Color.<枚举> 不在本批判据内）
 *   radius     圆角字面量：.borderRadius(<数字)（口径与旧 check-ui-tokens 的 RE_RADIUS 逐字一致，便于对账）
 *
 * 判据是「不许超过基线」，不是「必须为 0」：scripts/ui-kit-baseline.json 记录每族总数与逐文件计数，
 * 超过即 exit 1 并逐文件打印「变多了」。迁移后收紧基线（flag 名见 scripts/_cli.mjs#BASELINE_FLAGS）；默认拒绝变松。
 *
 * 用法：
 *   node scripts/check-ui-kit.mjs                      # 人读摘要
 *   node scripts/check-ui-kit.mjs --json               # 机读（stdout 只有 JSON）
 *   node scripts/check-ui-kit.mjs --details            # 摘要 + 逐文件命中（配合 --top）
 *   node scripts/check-ui-kit.mjs --top 30             # 逐文件明细条数（默认 15）
 *   node scripts/check-ui-kit.mjs （收紧基线 flag）     # 收紧基线；放宽带对应 flag，二者名字见 scripts/_cli.mjs#BASELINE_FLAGS
 *   node scripts/check-ui-kit.mjs --root <repo> --baseline <file>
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
const SCAN_REL = 'entry/src/main/ets';
const BASELINE_REL = 'scripts/ui-kit-baseline.json';
const WHITELIST_PREFIXES = [SCAN_REL + '/kit/', 'oh_modules/'];

/**
 * 豁免：上游 1:1 数据面（AGENTS.md §5.1 白名单），它不是「视图里写了色值」，而是**数据本身**。
 * 这类文件计入「豁免读数」但不进棘轮——否则基线永远挂在 1100+，迁移进度被噪音淹没。
 * 判据：① 有上游文件:行 依据；② 文件是数据/生成物，不含布局与组件取色。
 */
const EXEMPT = {
  'entry/src/main/ets/ui/theme/ColorSchemeData.ets':
    '上游 ui/theme/colorScheme/*.kt 逐值 1:1 生成（scripts/gen-color-scheme.mjs；12 套 × 47 角色 × 2 明暗）',
  'entry/src/main/ets/help/DefaultData.ets':
    '上游 help/DefaultData.kt 的 readConfigs/txtTocRules/dictRules 数据面（本站 1:1 落地，见该文件头「上游 help/DefaultData.kt（158 行）」）：'
    + '这里出现的是**默认数据里的颜色串**（如 wechatReading() 的 bgStr/bgStrEInk/bgStrNight），'
    + '不是视图取色。数据面白名单（AGENTS.md §5.1），不给上游 文件:行 就不该豁免——上游依据见该文件头声明的 DefaultData.kt',
  'entry/src/main/ets/help/config/ReadBookConfig.ets':
    '上游 app/src/main/java/io/legado/app/help/config/ReadBookConfig.kt 的 1:1 默认值数据面：'
    + '§394 val menuBgColor、§549 val bgStr = "#EEEEEE"、§550 val bgStrNight = "#000000"；'
    + '本站 help/config/ReadBookConfig.ets:137-141 是同一批默认值（bgStr/bgStrNight/menuBgColor），'
    + '属数据面而非视图取色'
};
const FAMILIES = ['hex', 'dimen', 'colorEnum', 'radius'];
const FAMILY_LABEL = { hex: 'hex 色值', dimen: '尺寸字面量', colorEnum: 'Color.White/Black', radius: '圆角字面量' };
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
    '--top': 'number'
  }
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

/** 递归收集作用域内 .ets（跳过白名单）。 */
function collectFiles(dir) {
  const out = [];
  const exempt = [];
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
      if (WHITELIST_PREFIXES.some((p) => rel.startsWith(p))) continue;
      if (ent.isDirectory()) { walk(full); continue; }
      if (!ent.isFile() || !ent.name.endsWith('.ets')) continue;
      if (EXEMPT[rel] !== undefined) exempt.push(rel);
      else out.push(rel);
    }
  };
  walk(path.join(ROOT, dir));
  return { files: out.sort(), exempt: exempt.sort() };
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
const RE_DIMEN = /\.(?:fontSize|padding|margin)\s*\(\s*\d/g;
const RE_COLOR_ENUM = /\bColor\.(?:White|Black)\b/g;
const RE_RADIUS = /\.borderRadius\s*\(\s*\d/g;

function countMatches(text, re) {
  const hits = text.match(re);
  return hits === null ? 0 : hits.length;
}

const collected = collectFiles(SCAN_REL);
const files = collected.files;
const exemptList = collected.exempt;
const exemptFamily = { hex: 0, dimen: 0, colorEnum: 0, radius: 0, files: {} };
const perFamily = {};
for (const fam of FAMILIES) perFamily[fam] = { total: 0, files: {} };
let scanned = 0;
const notes = { kitImportFiles: 0, kitImports: 0 };

for (const rel of files) {
  let raw = '';
  try {
    raw = fs.readFileSync(path.join(ROOT, rel), 'utf8');
  } catch (e) {
    continue;
  }
  scanned++;
  const kitImports = (raw.match(/from\s+'@arkui-kit\/md3'/g) || []).length;
  if (kitImports > 0) notes.kitImportFiles++;
  notes.kitImports += kitImports;
  const code = stripComments(raw);
  const counts = {
    hex: countMatches(code, RE_HEX),
    dimen: countMatches(code, RE_DIMEN),
    colorEnum: countMatches(code, RE_COLOR_ENUM),
    radius: countMatches(code, RE_RADIUS)
  };
  for (const fam of FAMILIES) {
    if (counts[fam] > 0) {
      perFamily[fam].total += counts[fam];
      perFamily[fam].files[rel] = counts[fam];
    }
  }
}

// 豁免文件单独读一遍，只报数不进棘轮
for (const rel of exemptList) {
  let raw = '';
  try {
    raw = fs.readFileSync(path.join(ROOT, rel), 'utf8');
  } catch (e) {
    continue;
  }
  const code = stripComments(raw);
  const counts = {
    hex: countMatches(code, RE_HEX),
    dimen: countMatches(code, RE_DIMEN),
    colorEnum: countMatches(code, RE_COLOR_ENUM),
    radius: countMatches(code, RE_RADIUS)
  };
  let sum = 0;
  for (const fam of FAMILIES) {
    exemptFamily[fam] += counts[fam];
    sum += counts[fam];
  }
  if (sum > 0) exemptFamily.files[rel] = counts;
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

// 收紧基线：把新基线打到 stdout 由调用方重定向（不自己写文件——棘轮实现只许一份的精神下，
// 本脚本不持写基线开关，也就没有「放宽」路径；要变松必须手改基线文件并在 PR 里解释）。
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
    note: 'check-ui-kit.mjs 的棘轮基线：每族总数 + 逐文件计数，只许降不许升。收紧方式：node scripts/check-ui-kit.mjs --emit-baseline > scripts/ui-kit-baseline.json（脚本自带「拒绝更松」校验）。',
    scope: SCAN_REL + '/**（白名单：' + WHITELIST_PREFIXES.join('、') + '）',
    generatedAt: new Date().toISOString(),
    families: {}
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
  const doc = { ok: ok, scope: SCAN_REL, scanned: scanned, families: {}, exempt: exemptFamily, violations: violations, notes: notes };
  for (const row of familyRows) {
    doc.families[row.id] = {
      total: row.now,
      baseline: row.base,
      over: row.over,
      top: topOf(perFamily[row.id].files, TOP)
    };
  }
  process.stdout.write(JSON.stringify(doc, null, 2) + '\n');
  process.exit(ok ? EXIT_OK : EXIT_FAIL);
}

process.stdout.write('check-ui-kit  作用域 ' + SCAN_REL + '/**（白名单 ' + WHITELIST_PREFIXES.join('、') + '）\n');
process.stdout.write('豁免（1:1 数据面，不进棘轮）' + exemptList.length + ' 个文件：hex ' + exemptFamily.hex
  + ' / dimen ' + exemptFamily.dimen + ' / colorEnum ' + exemptFamily.colorEnum + '\n');
process.stdout.write('扫描 ' + scanned + ' 个 .ets；已接 @arkui-kit/md3 的文件 ' + notes.kitImportFiles
  + ' 个（' + notes.kitImports + ' 处 import）\n');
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
