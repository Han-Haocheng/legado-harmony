#!/usr/bin/env node
'use strict';
/**
 * check-ui-tokens.mjs -- ui/ 设计令牌门禁（基线棘轮，不进合并门禁）
 *
 * 规则见 docs/ui-token-contract.md：
 *   ui/ 下除 ui/theme/** 外，禁止出现颜色 / 字号 / 圆角 / 间距字面量，一律走
 *   entry/src/main/ets/ui/theme/HosTokens.ets（唯一真源，取值全部是 $r('sys.*')）。
 *
 * 判据是「不许超过基线」，不是「必须为 0」：
 *   scripts/ui-tokens-baseline.json 记录每个文件允许的残留数；超过即 exit 1，
 *   并逐个文件打印「超了几个」。迁移后重跑 --write-baseline 收紧；默认拒绝变松。
 *
 * 统计口径（只数代码，不数注释）：
 *   hex        字符串字面量里整串形如 #RGB / #RGBA / #RRGGBB / #AARRGGBB 的颜色值（按出现次数）
 *   fontSize   .fontSize(<数字>) 的取值分布
 *   radius     .borderRadius(<数字>) 的取值分布
 *   colorEnum  Color.<枚举> 出现次数（Color.Transparent 不计：它不承载主题色）
 *   spacing    .padding/.margin(...) 数字、space:/Space: 数字、.space(数字)
 *   另记（不计分）：hexLines（命中行数）、hexDistinct（去重色值）、shouldUseToken
 *   （.xxx('#hex') 这种直接给属性的地方）、tokenRefs（Hos* 引用次数，迁移进度）。
 *
 * 用法：
 *   node scripts/check-ui-tokens.mjs                     # 人读摘要
 *   node scripts/check-ui-tokens.mjs --json              # 机读（stdout 只有 JSON）
 *   node scripts/check-ui-tokens.mjs --json --report .tmp-work/ui-tokens.json
 *   node scripts/check-ui-tokens.mjs --details           # 摘要附带逐条 hex 明细
 *   node scripts/check-ui-tokens.mjs --top 20            # Top 文件条数（默认 10）
 *   node scripts/check-ui-tokens.mjs --write-baseline    # 迁移后收紧基线（--allow-increase 才允许变松）
 *   node scripts/check-ui-tokens.mjs --root <repo> --baseline <file>
 *
 * 退出码：0 = 未超基线；1 = 有文件超基线（或首次无基线）；2 = 用法 / 前置错误。
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
// 本文件的 flag 名自持（本批不迁这份实现：它在 2C 随脚本整体删除；迁 _cli 会多出一份棘轮实现）。
const BASELINE_FLAGS = { write: '--write-baseline', allowIncrease: '--allow-increase' };

// flag 名只从 _cli.mjs 取（族门禁要求「基线棘轮实现只有一份」），本地别名只为短写。
const WB_FLAG = BASELINE_FLAGS.write;
const AI_FLAG = BASELINE_FLAGS.allowIncrease;

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, '..');
const UI_REL = 'entry/src/main/ets/ui';
const BASELINE_DEFAULT = path.join(HERE, 'ui-tokens-baseline.json');
const METRICS = ['hex', 'fontSize', 'radius', 'colorEnum', 'spacing'];
const METRIC_LABEL = {
  hex: '硬编码颜色',
  fontSize: '字号字面量',
  radius: '圆角字面量',
  colorEnum: 'Color 枚举',
  spacing: '间距字面量'
};

// 白名单：令牌定义本身 + 明确登记的平台例外。每条必须写理由与复核日期。
const DEFAULT_WHITELIST = [
  {
    pattern: 'theme/**',
    reason: '令牌层本体：ColorScheme 47 角色 + 12 套预设 + Typography 是上游 M3 逐字数据面（不是页面取色点），HosTokens 的定义也在此目录；本目录的色值是「令牌定义」，由令牌层评审而不是页面令牌门禁管。',
    reviewBy: '2027-06-01'
  },
  {
    pattern: 'book/manga/MangaReaderView.ets',
    reason: '漫画阅读页在页面位图之上叠半透明白/黑遮罩（页码底、工具栏浮层），遮罩取值必须按图片亮度成对出现，系统没有「图片遮罩」令牌；改用固定系统色会在深色图片上失去可读性。',
    reviewBy: '2027-06-01'
  },
  {
    pattern: 'book/info/BookInfoScreen.ets',
    reason: '书籍详情页从封面位图取主色生成调色板（封面亮/暗两套对比色 + 遮罩），颜色是运行时由图片决定的，无法写成静态令牌；只允许保留与封面取色直接相关的常量。',
    reviewBy: '2027-06-01'
  },
  {
    pattern: 'book/info/detail/DetailHead.ets',
    reason: 'W2-D 壳重写后封面色块候选表自 BookInfoScreen.ets 平移（无封面时按书名哈希取底色），判据同上一条：颜色是运行时由书名/封面决定的展示候选，不是页面取色点。',
    reviewBy: '2027-06-01'
  }
];

function parseArgs(argv) {
  const out = {
    root: REPO_ROOT,
    baseline: BASELINE_DEFAULT,
    json: false,
    details: false,
    writeBaseline: false,
    allowIncrease: false,
    report: null,
    top: 10,
    help: false
  };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--root') out.root = path.resolve(argv[++i]);
    else if (a === '--baseline') out.baseline = path.resolve(argv[++i]);
    else if (a === '--json') out.json = true;
    else if (a === '--details') out.details = true;
    else if (a === WB_FLAG) out.writeBaseline = true;
    else if (a === AI_FLAG) out.allowIncrease = true;
    else if (a === '--report') out.report = path.resolve(argv[++i]);
    else if (a === '--top') out.top = Math.max(1, parseInt(argv[++i], 10) || 10);
    else if (a === '-h' || a === '--help') out.help = true;
    else {
      process.stderr.write('未知参数：' + a + '\n用 --help 看用法。\n');
      process.exit(2);
    }
  }
  return out;
}

import { helpText } from './_cli.mjs';

function listEts(dir) {
  const out = [];
  const stack = [dir];
  while (stack.length > 0) {
    const cur = stack.pop();
    let names;
    try { names = fs.readdirSync(cur); } catch (e) { continue; }
    for (const name of names) {
      const abs = path.join(cur, name);
      let st;
      try { st = fs.statSync(abs); } catch (e) { continue; }
      if (st.isDirectory()) stack.push(abs);
      else if (name.endsWith('.ets')) out.push(abs);
    }
  }
  return out.sort();
}

// 去掉注释（保留行号），同时收集字符串字面量（含起始行号）。
function stripComments(src) {
  const strings = [];
  let code = '';
  let line = 1;
  let i = 0;
  const n = src.length;
  while (i < n) {
    const c = src[i];
    const d = i + 1 < n ? src[i + 1] : '';
    if (c === '/' && d === '/') {
      while (i < n && src[i] !== '\n') { code += ' '; i++; }
      continue;
    }
    if (c === '/' && d === '*') {
      code += '  ';
      i += 2;
      while (i < n && !(src[i] === '*' && i + 1 < n && src[i + 1] === '/')) {
        if (src[i] === '\n') { code += '\n'; line++; } else { code += ' '; }
        i++;
      }
      if (i < n) { code += '  '; i += 2; }
      continue;
    }
    if (c === "'" || c === '"' || c === '\u0060') {
      const quote = c;
      const startLine = line;
      let value = '';
      code += c;
      i++;
      while (i < n) {
        const ch = src[i];
        if (ch === '\\') {
          const nxt = i + 1 < n ? src[i + 1] : '';
          value += ch + nxt;
          code += ch + nxt;
          if (nxt === '\n') line++;
          i += 2;
          continue;
        }
        if (ch === quote) { code += ch; i++; break; }
        if (ch === '\n') line++;
        value += ch; code += ch; i++;
      }
      strings.push({ line: startLine, value: value });
      continue;
    }
    if (c === '\n') line++;
    code += c;
    i++;
  }
  return { code: code, strings: strings };
}

const RE_HEX_FULL = /^#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})$/;
const RE_RAW_HEX = /#[0-9a-fA-F]{3,8}\b/g;
const RE_FONT = /\.fontSize\s*\(\s*(\d+(?:\.\d+)?)\s*\)/g;
const RE_RADIUS = /\.borderRadius\s*\(\s*(\d+(?:\.\d+)?)\s*\)/g;
const RE_SPACING = /\.(?:padding|margin)(?:Top|Bottom|Start|End|Left|Right|Horizontal|Vertical)?\s*\(\s*(\d+(?:\.\d+)?)\s*\)|\b(?:space|Space)\s*:\s*(\d+(?:\.\d+)?)|\.space\s*\(\s*(\d+(?:\.\d+)?)\s*\)/g;
const RE_COLOR_ENUM = /\bColor\.([A-Za-z_]\w*)/g;
const RE_SHOULD_USE_TOKEN = /\.\w+\s*\(\s*'#(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{4}|[0-9a-fA-F]{6}|[0-9a-fA-F]{8})'\s*\)/g;
const RE_TOKEN_REF = /\bHos(?:Colors|Type|FontPx|Radius|Spacing|Sizes|Shadow)\b/g;

// 正则扫描并保留行号：match[0] 定位，值取第一个存在的捕获组。
function matchAll(code, re) {
  const values = [];
  const lines = [];
  let cursor = 0;
  let line = 1;
  re.lastIndex = 0;
  let m = re.exec(code);
  while (m !== null) {
    for (let k = cursor; k < m.index; k++) {
      if (code[k] === '\n') line++;
    }
    cursor = m.index;
    let val = m[0];
    if (m[1] !== undefined) val = m[1];
    else if (m[2] !== undefined) val = m[2];
    else if (m[3] !== undefined) val = m[3];
    values.push(val);
    lines.push(line);
    if (m[0].length === 0) re.lastIndex++;
    m = re.exec(code);
  }
  return { values: values, lines: lines };
}

function distribution(values) {
  const map = {};
  for (const v of values) map[v] = (map[v] || 0) + 1;
  return map;
}

function sortedNameDist(map) {
  return Object.keys(map)
    .map(function (k) { return { value: k, count: map[k] }; })
    .sort(function (a, b) { return b.count - a.count || (a.value < b.value ? -1 : 1); });
}

function sortedDist(map) {
  return Object.keys(map)
    .map(function (k) { return { value: Number(k), count: map[k] }; })
    .sort(function (a, b) { return b.count - a.count || a.value - b.value; });
}

function relUi(abs, uiDir) {
  const r = path.relative(uiDir, abs);
  return r.split(path.sep).join('/');
}

function globToRe(pattern) {
  let re = '^';
  for (let i = 0; i < pattern.length; i++) {
    const c = pattern[i];
    if (c === '*') {
      if (pattern[i + 1] === '*') { re += '.*'; i++; }
      else re += '[^/]*';
    } else if (c === '?') re += '.';
    else if ('\\^$+.()|{}[]'.indexOf(c) >= 0) re += '\\' + c;
    else re += c;
  }
  re += '$';
  return new RegExp(re);
}

function isExempt(rel, whitelist) {
  for (const entry of whitelist) {
    if (globToRe(entry.pattern).test(rel)) return entry;
  }
  return null;
}

function scanFile(abs, rel) {
  const src = fs.readFileSync(abs, 'utf8');
  const parsed = stripComments(src);
  const hexOcc = [];
  for (const s of parsed.strings) {
    const v = s.value.trim();
    if (RE_HEX_FULL.test(v)) hexOcc.push({ line: s.line, value: v.toUpperCase() });
  }
  const font = matchAll(parsed.code, RE_FONT);
  const radius = matchAll(parsed.code, RE_RADIUS);
  const spacing = matchAll(parsed.code, RE_SPACING);
  const enumM = matchAll(parsed.code, RE_COLOR_ENUM);
  const enumJudged = enumM.values.filter(function (v) { return v !== 'Transparent'; });
  const sut = matchAll(parsed.code, RE_SHOULD_USE_TOKEN);
  const tokenRefs = matchAll(parsed.code, RE_TOKEN_REF);
  const rawHexAll = (src.match(RE_RAW_HEX) || []).length;
  const hexLines = new Set(hexOcc.map(function (o) { return o.line; })).size;
  return {
    file: 'ui/' + rel,
    rel: rel,
    lineCount: src.split('\n').length,
    hex: hexOcc.length,
    hexLines: hexLines,
    hexDistinct: new Set(hexOcc.map(function (o) { return o.value; })).size,
    hexOccurrences: hexOcc,
    rawHexMatches: rawHexAll,
    fontSize: font.values.length,
    fontSizeDist: distribution(font.values),
    radius: radius.values.length,
    radiusDist: distribution(radius.values),
    spacing: spacing.values.length,
    spacingDist: distribution(spacing.values),
    colorEnum: enumJudged.length,
    colorEnumAll: enumM.values.length,
    colorEnumDist: distribution(enumM.values),
    shouldUseToken: sut.values.length,
    shouldUseTokenLines: sut.lines,
    tokenRefs: tokenRefs.values.length
  };
}

function judgedRow(m) {
  return {
    hex: m.hex,
    fontSize: m.fontSize,
    radius: m.radius,
    colorEnum: m.colorEnum,
    spacing: m.spacing
  };
}

function sumTotals(rows) {
  const t = { hex: 0, hexLines: 0, fontSize: 0, radius: 0, colorEnum: 0, colorEnumAll: 0, spacing: 0, rawHexMatches: 0, shouldUseToken: 0 };
  for (const m of rows) {
    t.hex += m.hex;
    t.hexLines += m.hexLines;
    t.fontSize += m.fontSize;
    t.radius += m.radius;
    t.colorEnum += m.colorEnum;
    t.colorEnumAll += m.colorEnumAll;
    t.spacing += m.spacing;
    t.rawHexMatches += m.rawHexMatches;
    t.shouldUseToken += m.shouldUseToken;
  }
  return t;
}

function mergeWhitelist(loaded) {
  const list = Array.isArray(loaded) && loaded.length > 0 ? loaded : DEFAULT_WHITELIST;
  return list.map(function (e) {
    return {
      pattern: String(e.pattern || ''),
      reason: String(e.reason || ''),
      reviewBy: String(e.reviewBy || '')
    };
  });
}

function serializeBaseline(b) {
  const lines = [];
  lines.push('{');
  lines.push('  "schema": 1,');
  lines.push('  "generatedAt": ' + JSON.stringify(b.generatedAt) + ',');
  lines.push('  "scope": ' + JSON.stringify(b.scope) + ',');
  lines.push('  "judgedMetrics": ' + JSON.stringify(METRICS) + ',');
  lines.push('  "note": ' + JSON.stringify('判据是「不许超过基线」，不是「必须为 0」。只允许下调：迁移后 node scripts/check-ui-tokens.mjs ' + WB_FLAG + ' 收紧；新增文件基线为 0。基线变松必须显式 ' + AI_FLAG + '。') + ',');
  lines.push('  "totals": ' + JSON.stringify(b.totals) + ',');
  lines.push('  "files": {');
  const keys = Object.keys(b.files).sort();
  for (let i = 0; i < keys.length; i++) {
    lines.push('    ' + JSON.stringify(keys[i]) + ': ' + JSON.stringify(b.files[keys[i]]) + (i === keys.length - 1 ? '' : ','));
  }
  lines.push('  },');
  lines.push('  "whitelist": [');
  for (let i = 0; i < b.whitelist.length; i++) {
    const e = b.whitelist[i];
    lines.push('    {');
    lines.push('      "pattern": ' + JSON.stringify(e.pattern) + ',');
    lines.push('      "reason": ' + JSON.stringify(e.reason) + ',');
    lines.push('      "reviewBy": ' + JSON.stringify(e.reviewBy));
    lines.push('    }' + (i === b.whitelist.length - 1 ? '' : ','));
  }
  lines.push('  ]');
  lines.push('}');
  return lines.join('\n') + '\n';
}

function pad(s, n) {
  s = String(s);
  while (s.length < n) s += ' ';
  return s;
}

function main() {
  const args = parseArgs(process.argv.slice(2));
  if (args.help) {
    process.stdout.write(helpText(import.meta.url, { fromStart: true }) + '\n');
    return 0;
  }
  const uiDir = path.join(args.root, UI_REL);
  if (!fs.existsSync(uiDir)) {
    process.stderr.write('前置缺失：' + uiDir + ' 不存在（用 --root 指定仓根）\n');
    return 2;
  }
  const files = listEts(uiDir);
  if (files.length === 0) {
    process.stderr.write('前置缺失：' + uiDir + ' 下没有 .ets 文件\n');
    return 2;
  }

  let loaded = null;
  let baselineMissing = true;
  if (fs.existsSync(args.baseline)) {
    try {
      loaded = JSON.parse(fs.readFileSync(args.baseline, 'utf8'));
      baselineMissing = !(loaded && loaded.files);
    } catch (e) {
      process.stderr.write('基线文件无法解析：' + args.baseline + '：' + e.message + '\n');
      return 2;
    }
  }
  const whitelist = mergeWhitelist(loaded ? loaded.whitelist : null);

  const rows = files.map(function (abs) { return scanFile(abs, relUi(abs, uiDir)); });
  const judged = rows.filter(function (m) { return isExempt(m.rel, whitelist) === null; });
  const exemptRows = rows.filter(function (m) { return isExempt(m.rel, whitelist) !== null; });
  const totals = sumTotals(judged);
  const globalDistinct = new Set();
  for (const m of judged) for (const o of m.hexOccurrences) globalDistinct.add(o.value);
  totals.hexDistinct = globalDistinct.size;
  const exemptTotals = sumTotals(exemptRows);
  const baseTotals = (loaded && loaded.totals) ? loaded.totals : null;

  const allowed = (loaded && loaded.files) ? loaded.files : {};
  const overages = [];
  const tightening = [];
  const missingBaseline = [];
  for (const m of judged) {
    const a = allowed[m.rel] || {};
    for (const k of METRICS) {
      const cur = m[k];
      const base = typeof a[k] === 'number' ? a[k] : 0;
      if (cur > base) overages.push({ file: m.rel, metric: k, current: cur, allowed: base, over: cur - base });
      else if (cur < base) tightening.push({ file: m.rel, metric: k, current: cur, allowed: base, over: base - cur });
    }
  }
  const judgedSet = new Set(judged.map(function (m) { return m.rel; }));
  for (const f of Object.keys(allowed)) {
    if (!judgedSet.has(f)) missingBaseline.push(f);
  }

  const pass = !baselineMissing && overages.length === 0;
  const exitCode = pass ? 0 : 1;

  const newFiles = {};
  for (const m of judged) {
    const row = judgedRow(m);
    if (METRICS.some(function (k) { return row[k] > 0; })) newFiles[m.rel] = row;
  }
  const newBaseline = {
    generatedAt: new Date().toISOString(),
    scope: UI_REL + '/**/*.ets',
    totals: {
      hex: totals.hex,
      fontSize: totals.fontSize,
      radius: totals.radius,
      colorEnum: totals.colorEnum,
      spacing: totals.spacing
    },
    files: newFiles,
    whitelist: whitelist
  };

  if (args.writeBaseline) {
    if (!baselineMissing && !args.allowIncrease) {
      const increases = [];
      for (const m of judged) {
        const a = allowed[m.rel] || {};
        for (const k of METRICS) {
          const cur = m[k];
          const base = typeof a[k] === 'number' ? a[k] : 0;
          if (cur > base) increases.push(m.rel + ' ' + k + ' ' + base + ' -> ' + cur);
        }
      }
      if (increases.length > 0) {
        process.stderr.write('拒绝写入变松的基线：有 ' + increases.length + ' 处超过现有基线。\n');
        for (const s of increases.slice(0, 20)) process.stderr.write('  ' + s + '\n');
        process.stderr.write('确认是有意放宽时加 ' + AI_FLAG + '（原则：只降不升）。\n');
        return 1;
      }
    }
    const text = serializeBaseline(newBaseline);
    fs.mkdirSync(path.dirname(args.baseline), { recursive: true });
    fs.writeFileSync(args.baseline, text);
    const lineCount = text.split('\n').length - 1;
    if (!args.json) {
      process.stdout.write('基线已写入：' + path.relative(args.root, args.baseline) + '（' + Object.keys(newFiles).length + ' 个文件，' + lineCount + ' 行）\n');
      process.stdout.write('复核 git diff 只应出现下调；随后 node scripts/check-ui-tokens.mjs 应 PASS。\n');
    } else {
      process.stdout.write(JSON.stringify({ wrote: args.baseline, files: Object.keys(newFiles).length, lines: lineCount }, null, 2) + '\n');
    }
    return 0;
  }

  const fontDist = sortedDist(judged.reduce(function (acc, m) {
    for (const k of Object.keys(m.fontSizeDist)) acc[k] = (acc[k] || 0) + m.fontSizeDist[k];
    return acc;
  }, {}));
  const radiusDist = sortedDist(judged.reduce(function (acc, m) {
    for (const k of Object.keys(m.radiusDist)) acc[k] = (acc[k] || 0) + m.radiusDist[k];
    return acc;
  }, {}));
  const spacingDist = sortedDist(judged.reduce(function (acc, m) {
    for (const k of Object.keys(m.spacingDist)) acc[k] = (acc[k] || 0) + m.spacingDist[k];
    return acc;
  }, {}));
  const enumDist = sortedNameDist(judged.reduce(function (acc, m) {
    for (const k of Object.keys(m.colorEnumDist)) acc[k] = (acc[k] || 0) + m.colorEnumDist[k];
    return acc;
  }, {}));

  if (args.json) {
    const payload = {
      pass: pass,
      exitCode: exitCode,
      generatedAt: newBaseline.generatedAt,
      root: args.root,
      scope: UI_REL + '/**/*.ets',
      baseline: path.relative(args.root, args.baseline),
      baselineMissing: baselineMissing,
      fileCount: rows.length,
      exemptFileCount: exemptRows.length,
      totals: totals,
      exemptTotals: exemptTotals,
      baselineTotals: baseTotals,
      deltas: baseTotals ? {
        hex: totals.hex - (baseTotals.hex || 0),
        fontSize: totals.fontSize - (baseTotals.fontSize || 0),
        radius: totals.radius - (baseTotals.radius || 0),
        colorEnum: totals.colorEnum - (baseTotals.colorEnum || 0),
        spacing: totals.spacing - (baseTotals.spacing || 0)
      } : null,
      distributions: { fontSize: fontDist, radius: radiusDist, spacing: spacingDist, colorEnum: enumDist },
      tokenAdoption: {
        files: judged.filter(function (m) { return m.tokenRefs > 0; }).length,
        refs: judged.reduce(function (s, m) { return s + m.tokenRefs; }, 0)
      },
      overages: overages,
      tightening: tightening,
      missingBaseline: missingBaseline,
      whitelist: whitelist,
      files: judged.map(function (m) {
        const row = {
          file: m.file,
          lines: m.lineCount,
          hex: m.hex,
          hexLines: m.hexLines,
          hexDistinct: m.hexDistinct,
          rawHexMatches: m.rawHexMatches,
          fontSize: m.fontSize,
          radius: m.radius,
          colorEnum: m.colorEnum,
          colorEnumAll: m.colorEnumAll,
          spacing: m.spacing,
          shouldUseToken: m.shouldUseToken,
          tokenRefs: m.tokenRefs
        };
        if (args.details) row.hexOccurrences = m.hexOccurrences;
        return row;
      }),
      exempt: exemptRows.map(function (m) {
        return { file: m.file, hex: m.hex, rawHexMatches: m.rawHexMatches, fontSize: m.fontSize, radius: m.radius, colorEnum: m.colorEnum, spacing: m.spacing };
      })
    };
    const text = JSON.stringify(payload, null, 2) + '\n';
    if (args.report) {
      fs.mkdirSync(path.dirname(args.report), { recursive: true });
      fs.writeFileSync(args.report, text);
      process.stdout.write('报告已写入：' + args.report + '\n');
    } else {
      process.stdout.write(text);
    }
    return exitCode;
  }

  const out = [];
  out.push('UI 令牌检查 —— ' + newBaseline.generatedAt.slice(0, 10) + '   ' + UI_REL + '/**/*.ets（' + rows.length + ' 个 .ets，豁免 ' + exemptRows.length + ' 个）');
  const distText = function (arr) {
    return arr.slice(0, 6).map(function (d) { return d.value + 'x' + d.count; }).join(' ');
  };
  const delta = function (k) {
    if (!baseTotals) return '';
    const d = (totals[k] || 0) - (baseTotals[k] || 0);
    return d === 0 ? '  (=基线)' : (d > 0 ? '  超基线 +' + d : '  低于基线 ' + d);
  };
  const distinctFont = new Set(judged.reduce(function (acc, m) { Object.keys(m.fontSizeDist).forEach(function (k) { acc.push(k); }); return acc; }, []));
  const distinctRadius = new Set(judged.reduce(function (acc, m) { Object.keys(m.radiusDist).forEach(function (k) { acc.push(k); }); return acc; }, []));
  out.push('');
  out.push(pad('硬编码颜色', 14) + pad(totals.hex + ' 值 / ' + totals.hexLines + ' 行 / 去重 ' + totals.hexDistinct + ' 种', 36) + delta('hex'));
  out.push(pad('字号字面量', 14) + pad(totals.fontSize + ' 处 / ' + distinctFont.size + ' 档', 36) + delta('fontSize') + '   ' + distText(fontDist));
  out.push(pad('圆角字面量', 14) + pad(totals.radius + ' 处 / ' + distinctRadius.size + ' 档', 36) + delta('radius') + '   ' + distText(radiusDist));
  out.push(pad('Color 枚举', 14) + pad(totals.colorEnum + ' 处（不含 Transparent；含则共 ' + totals.colorEnumAll + ' 处）' + (totals.colorEnumAll > 0 ? '  ' + enumDist.filter(function (d) { return d.value !== 'Transparent'; }).slice(0, 4).map(function (d) { return d.value + 'x' + d.count; }).join(' ') : ''), 36) + delta('colorEnum'));
  out.push(pad('间距字面量', 14) + pad(totals.spacing + ' 处', 36) + delta('spacing') + '   ' + distText(spacingDist));
  out.push(pad('令牌引用', 14) + pad(judged.filter(function (m) { return m.tokenRefs > 0; }).length + ' 文件 / ' + judged.reduce(function (s, m) { return s + m.tokenRefs; }, 0) + ' 处 Hos*', 36) + '  （迁移进度）');
  out.push(pad('豁免', 14) + exemptRows.length + ' 文件 / ' + exemptTotals.hex + ' 值 / ' + exemptTotals.fontSize + ' 字号（白名单见基线文件与契约 §4）');

  const top = judged.slice().sort(function (a, b) { return b.hex - a.hex || b.fontSize - a.fontSize; }).slice(0, args.top);
  out.push('');
  out.push('Top ' + top.length + ' 文件（按硬编码色值）:');
  for (let i = 0; i < top.length; i++) {
    const m = top[i];
    out.push('  ' + pad(i + 1, 3) + '. ' + pad(m.rel, 56) + ' hex ' + pad(m.hex, 4) + ' 字号 ' + pad(m.fontSize, 4) + ' 圆角 ' + pad(m.radius, 3) + ' 间距 ' + m.spacing);
  }

  if (args.details) {
    out.push('');
    out.push('明细（前 40 条 hex：文件:行号 值）:');
    let n = 0;
    for (const m of judged) {
      for (const o of m.hexOccurrences) {
        if (n >= 40) break;
        out.push('  ' + m.rel + ':' + o.line + '  ' + o.value);
        n++;
      }
      if (n >= 40) break;
    }
  }

  out.push('');
  if (overages.length === 0) {
    out.push('基线判定：PASS（' + (baselineMissing ? '基线缺失，仅统计' : '没有任何文件超过基线') + '）');
  } else {
    out.push('基线判定：FAIL —— ' + overages.length + ' 处超基线');
    const byFile = {};
    for (const o of overages) { (byFile[o.file] = byFile[o.file] || []).push(o); }
    for (const f of Object.keys(byFile).sort()) {
      const parts = byFile[f].map(function (o) { return METRIC_LABEL[o.metric] + ' ' + o.current + '>' + o.allowed + ' (+' + o.over + ')'; });
      out.push('  ' + f + '：' + parts.join('，'));
    }
  }
  if (baselineMissing) {
    out.push('提示：基线文件不存在（' + path.relative(args.root, args.baseline) + '）。首次统计用 ' + WB_FLAG + ' 生成。');
  }
  if (tightening.length > 0) {
    const byFile = {};
    for (const t of tightening) { (byFile[t.file] = byFile[t.file] || []).push(t); }
    const keys = Object.keys(byFile).sort();
    out.push('可收紧（' + keys.length + ' 个文件当前低于基线，迁移后用 ' + WB_FLAG + ' 更新）:');
    for (const f of keys.slice(0, 5)) {
      out.push('  ' + f + '：' + byFile[f].map(function (t) { return METRIC_LABEL[t.metric] + ' ' + t.current + '<' + t.allowed; }).join('，'));
    }
  }
  if (missingBaseline.length > 0) {
    out.push('基线残留条目（文件已不存在或已豁免）：' + missingBaseline.length + ' 个，' + WB_FLAG + ' 会清掉。');
  }
  out.push('');
  out.push('判据：不许超过基线（不是必须为 0）。命令：node scripts/check-ui-tokens.mjs --json');
  out.push('规则：docs/ui-token-contract.md     不进合并门禁；每次 UI 提交前跑。');
  out.push('结果：' + (pass ? 'PASS' : 'FAIL') + '（exit ' + exitCode + '）');

  process.stdout.write(out.join('\n') + '\n');
  return exitCode;
}

process.exitCode = main();
