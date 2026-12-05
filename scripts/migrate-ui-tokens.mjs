#!/usr/bin/env node
'use strict';
/**
 * migrate-ui-tokens.mjs —— 2B 波次迁移器：把旧令牌引用改成 arkui-kit HAR 的取法。
 *
 * 只做**取值表达式**替换（AGENTS.md 2B 纪律：不许顺手改布局）：
 *   HosColors.<slot>   → AppTheme.scheme(this.kitRevision).<role>    （同时给所在 struct 补订阅属性）
 *   HosSpacing.<slot>  → AppTheme.spacing.<slot>                    （仅值相等的档）
 *   HosRadius.<slot>   → AppTheme.radius.<slot>                     （仅值相等的档）
 *   HosType.<slot>     → **不迁**（kit 字号是固定 vp、不随系统字体缩放；迁了等于关掉无障碍缩放）
 *   WidgetColors.<slot>→ **不迁**（小组件配色是另一套语义，kit 无对应档）
 * 每个文件处理前逐条判「该 slot 是否有同值档」，没有就留档不迁，并登记（见 --report）。
 *
 * 用法：
 *   node scripts/migrate-ui-tokens.mjs --dir entry/src/main/ets/ui/main --dry-run
 *   node scripts/migrate-ui-tokens.mjs --dir entry/src/main/ets/ui/main --write
 * 退出码：0 = 完成（可能含跳过项，报告里列出）；2 = 用法/前置错误。
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { EXIT_OK, EXIT_USAGE } from './_cli.mjs';
import { parseArgs } from './_args.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, '..');

/** 颜色：只收「语义能对上」的槽位；对不上的一律留档（见 REGISTER 说明）。 */
const COLOR_MAP = {
  background: 'background',
  surface: 'surface',
  surfaceContainerLow: 'surfaceContainerLow',
  textPrimary: 'onSurface',
  textSecondary: 'onSurfaceVariant',
  textTertiary: 'outline',
  textHint: 'outlineVariant',
  separator: 'outlineVariant',
  emphasize: 'primary',
  onEmphasize: 'onPrimary',
  activated: 'primaryContainer',
  alert: 'error',
  dangerContainer: 'errorContainer',
  selectionContainer: 'secondaryContainer'
};

/** 颜色留档：kit 47 角色里没有对应语义（不是「都能找到相近的」就算）。 */
const COLOR_KEEP = {
  componentNormal: 'kit 无「组件常态底」角色；surfaceContainerHigh 是容器层级，语义不同',
  textFieldBackground: 'kit 无输入框专用底；surfaceContainerHighest 属容器层级',
  dialogBackground: 'kit 无弹窗专用底；surfaceContainerHigh 属容器层级',
  warning: 'kit 色板无 warning 角色（只有 error）',
  success: 'kit 色板无 success 角色',
  maskLight: '半透明遮罩档（色值带 alpha），kit 只有不透明角色',
  maskRegular: '半透明遮罩档（色值带 alpha），kit 只有不透明角色',
  maskThick: '半透明遮罩档（色值带 alpha），kit 只有不透明角色',
  transparent: 'Color.Transparent 直用，不是主题色'
};

/** 间距：kit md3 = xs4 / sm8 / md12 / lg16 / xl24 / xxl32；HosSpacing.xl=20、xxl=24 → 不同值，留档。 */
const SPACING_MAP = { xs: 'xs', sm: 'sm', md: 'md', lg: 'lg' };
const SPACING_KEEP = {
  xl: 'HosSpacing.xl=20vp，kit.xl=24vp，值不等',
  xxl: 'HosSpacing.xxl=24vp，kit.xxl=32vp（kit.xl=24）——档位名不同值，硬套会改字面值',
  pageHorizontal: '系统 $r(sys.float...) 资源形态，kit 只给数字',
  pageTop: '系统 $r(sys.float...) 资源形态，kit 只给数字'
};

/** 圆角：kit md3 = none0 / xs4 / sm8 / md12 / lg16 / xl28 / full9999。 */
const RADIUS_MAP = { lg: 'lg', grid: 'md', icon: 'sm' };
const RADIUS_KEEP = {
  card: '系统 $r(corner_radius_card)=24vp，kit 无 24 档（md16/xl28）',
  dialog: '系统 24vp，kit 无 24 档',
  button: '系统 20vp，kit 无 20 档',
  textField: '系统 20vp，kit 无 20 档',
  smallButton: '系统 14vp，kit 无 14 档'
};

const ARG_SPEC = {
  flags: { '--dir': 'string', '--only': 'string', '--dry-run': 'boolean', '--write': 'boolean', '--root': 'string' }
};
const parsed = parseArgs(process.argv.slice(2), ARG_SPEC);
if (!parsed.ok) {
  for (const e of parsed.errors) process.stderr.write('错误：' + e + '\n');
  process.exit(EXIT_USAGE);
}
const ROOT = parsed.values['--root'] === undefined ? REPO_ROOT : path.resolve(parsed.values['--root']);
const DIR = parsed.values['--dir'];
if (DIR === undefined) {
  process.stderr.write('错误：必须给 --dir <相对仓根的目录>\n');
  process.exit(EXIT_USAGE);
}
const WRITE = parsed.values['--write'] === true;
const DRY = !WRITE;

const KIT_REV_PROP = "  @StorageProp('md3.revision') kitRevision: number = 0;";
// 本仓旧 view/Theme.ets 也导出 AppTheme，与 kit 的 AppTheme 同名 → 迁移期一律别名 KitTheme（Lead 2026-12-05 裁定）。
const KIT_IMPORT = "import { AppTheme as KitTheme } from '@arkui-kit/md3';";

function walkEts(abs) {
  const out = [];
  const rec = (d) => {
    for (const ent of fs.readdirSync(d, { withFileTypes: true })) {
      const full = path.join(d, ent.name);
      if (ent.isDirectory()) rec(full);
      else if (ent.isFile() && ent.name.endsWith('.ets')) out.push(full);
    }
  };
  rec(abs);
  return out;
}

/** 返回文件里所有 struct 的 [startLine, endLine]（1-based，含首尾）。 */
function structRanges(lines) {
  const ranges = [];
  for (let i = 0; i < lines.length; i++) {
    if (!/^\s*(export\s+)?(struct|@Component\s+struct)\s+\w+/.test(lines[i]) && !/^\s*(export\s+)?struct\s+\w+/.test(lines[i])) continue;
    const open = lines[i].indexOf('{', lines[i].indexOf('struct'));
    if (open < 0) continue;
    let depth = 0;
    for (let j = i; j < lines.length; j++) {
      for (const ch of lines[j]) {
        if (ch === '{') depth++;
        else if (ch === '}') depth--;
      }
      if (j > i && depth === 0) {
        ranges.push([i + 1, j + 1, i, j]);
        break;
      }
    }
  }
  return ranges;
}

const report = { files: [], totals: { colors: 0, spacing: 0, radius: 0, literals: 0, register: 0 }, skipped: [] };

for (const abs of walkEts(path.join(ROOT, DIR))) {
  const rel = path.relative(ROOT, abs).split(path.sep).join('/');
  const src = fs.readFileSync(abs, 'utf8');
  if (parsed.values['--only'] !== undefined && !rel.endsWith(parsed.values['--only'])) continue;
  // 不吃「无令牌即跳过」的早退：清理过期 import 也要走到（否则迁移过的文件会留着无用 import）。
  const lines = src.split('\n');
  const ranges = structRanges(lines);
  const inStruct = (lineNo) => ranges.some(([s, e]) => lineNo >= s && lineNo <= e);
  const counts = { colors: 0, spacing: 0, radius: 0, literals: 0 };
  const register = [];

  // 1) 逐行替换
  let kitNeedsStruct = new Set();
  for (let i = 0; i < lines.length; i++) {
    const lineNo = i + 1;
    let out = lines[i];
    out = out.replace(/\bHosColors\.([A-Za-z0-9_]+)/g, (m, slot) => {
      if (COLOR_MAP[slot] !== undefined) {
        if (!inStruct(lineNo)) {
          report.skipped.push({ file: rel, line: lineNo, reason: 'HosColors 在 struct 外引用，需人工处理' });
          return m;
        }
        const owner = ranges.find(([s, e]) => lineNo >= s && lineNo <= e);
        kitNeedsStruct.add(owner[2]);
        counts.colors++;
        return 'KitTheme.scheme(this.kitRevision).' + COLOR_MAP[slot];
      }
      const why = COLOR_KEEP[slot] === undefined ? 'kit 无对应档（未登记）' : COLOR_KEEP[slot];
      register.push({ line: lineNo, slot: 'HosColors.' + slot, reason: why });
      return m;
    });
    out = out.replace(/\bHosSpacing\.([A-Za-z0-9_]+)/g, (m, slot) => {
      if (SPACING_MAP[slot] !== undefined) {
        counts.spacing++;
        return 'KitTheme.spacing.' + SPACING_MAP[slot];
      }
      register.push({ line: lineNo, slot: 'HosSpacing.' + slot, reason: SPACING_KEEP[slot] || 'kit 无同值档' });
      return m;
    });
    out = out.replace(/\bHosRadius\.([A-Za-z0-9_]+)/g, (m, slot) => {
      if (RADIUS_MAP[slot] !== undefined) {
        counts.radius++;
        return 'KitTheme.radius.' + RADIUS_MAP[slot];
      }
      register.push({ line: lineNo, slot: 'HosRadius.' + slot, reason: RADIUS_KEEP[slot] || 'kit 无同值档' });
      return m;
    });
    // 字面量：只换「kit 有同值档」的写法（值不变才换；没有同值档一律留档）
    for (const [px, slot] of [['4', 'xs'], ['8', 'sm'], ['12', 'md'], ['16', 'lg'], ['24', 'xl'], ['32', 'xxl']]) {
      out = out.replace(new RegExp('\\.(padding|margin)\\(\\s*' + px + '\\s*\\)', 'g'), (m, prop) => {
        counts.literals++;
        return '.' + prop + '(KitTheme.spacing.' + slot + ')';
      });
    }
    for (const [px, slot] of [['0', 'none'], ['4', 'xs'], ['8', 'sm'], ['12', 'md'], ['16', 'lg'], ['28', 'xl']]) {
      out = out.replace(new RegExp('\\.borderRadius\\(\\s*' + px + '\\s*\\)', 'g'), () => {
        counts.literals++;
        return '.borderRadius(KitTheme.radius.' + slot + ')';
      });
    }
    lines[i] = out;
  }

  // 2) 给用到 AppTheme 的 struct 补订阅属性（插在 struct 首行之后）
  const structsNeedingProp = [...kitNeedsStruct].sort((a, b) => b - a);
  for (const startIdx of structsNeedingProp) {
    const body = lines.slice(startIdx, structRanges(lines).find((r) => r[2] === startIdx)[3] + 1).join('\n');
    if (body.includes("@StorageProp('md3.revision')")) continue;
    lines.splice(startIdx + 1, 0, KIT_REV_PROP);
  }

  // 4) 清掉已无引用的旧令牌 import（保留仍在用的符号，如留档的 HosType）
  let text = lines.join('\n');
  const OLD_SYMS = ['HosColors', 'HosType', 'HosRadius', 'HosSpacing', 'HosFontPx', 'HosFontScale', 'WidgetColors'];
  for (const sym of OLD_SYMS) {
    if (text.includes(sym + '.')) continue;                      // 文件里还有该符号的成员引用 → 保留 import
    if (!new RegExp('\\b' + sym + '\\b').test(text)) continue;   // 连名字都不出现 → 不用管
    text = text.replace(/import\s*\{([^}]*)\}\s*from\s*'([^']*\/(?:HosTokens|WidgetTheme))';?/g, (m, names, from) => {
      const kept = names.split(',').map((s) => s.trim()).filter((s) => s.length > 0 && s !== sym);
      if (kept.length === 0) return '/* 旧令牌 import 已随迁移清空：' + from + ' */';
      return 'import { ' + kept.join(', ') + " } from '" + from + "';";
    });
  }
  // 3) 归一成 KitTheme 别名（本仓旧 view/Theme.ets 也导出 AppTheme，与 kit 同名会撞车）
  let kitText = text;
  if (/from '@arkui-kit\/md3'/.test(kitText)) {
    kitText = kitText.replace(/import\s*\{([^}]*)\}\s*from\s*'@arkui-kit\/md3';?/g, (m, names) => {
      const fixed = /AppTheme\s+as\s+KitTheme/.test(names) ? names : names.replace(/\bAppTheme\b/g, 'AppTheme as KitTheme');
      return 'import { ' + fixed.trim() + " } from '@arkui-kit/md3';";
    });
    // 旧类可能从 './Theme'（同目录）或 '<...>/view/Theme' 引入，两种都要认，否则 colorsOf 会被误改到 KitTheme 上
    const importsOldAppTheme = /import\s*\{[^}]*\bAppTheme\b[^}]*\}\s*from\s*'[^']*\/?Theme'/.test(kitText);
    kitText = importsOldAppTheme
      ? kitText.replace(/\bAppTheme\.(scheme|spacing|radius)\b/g, 'KitTheme.$1')
      : kitText.replace(/\bAppTheme\.(?!colorsOf\b|kt\b|md\b)/g, 'KitTheme.');
  }
  if (/\bKitTheme\./.test(kitText) && !/from '@arkui-kit\/md3'/.test(kitText)) {
    const arr = kitText.split('\n');
    const lastImport = arr.reduce((acc, l, idx) => (l.startsWith('import ') ? idx : acc), -1);
    arr.splice(lastImport + 1, 0, KIT_IMPORT);
    kitText = arr.join('\n');
  }
  text = kitText;
  const next = text;
  report.files.push({ file: rel, changed: next !== src, counts: counts, register: register });
  report.totals.colors += counts.colors;
  report.totals.spacing += counts.spacing;
  report.totals.radius += counts.radius;
  report.totals.literals += counts.literals;
  report.totals.register += register.length;
  if (WRITE && next !== src) fs.writeFileSync(abs, next);
}

if (parsed.values['--report'] !== undefined) {
  fs.writeFileSync(path.resolve(parsed.values['--report']), JSON.stringify(report, null, 2) + '\n');
}
process.stdout.write((DRY ? '[dry-run] ' : '[write] ') + '目录 ' + DIR + '\n');
for (const f of report.files) {
  const c = f.counts;
  process.stdout.write('  ' + (f.changed ? '改' : '无变更') + ' ' + f.file.replace('entry/src/main/ets/', '')
    + '  colors ' + c.colors + ' / spacing ' + c.spacing + ' / radius ' + c.radius + ' / literals ' + c.literals
    + ' / 留档 ' + f.register.length + '\n');
}
process.stdout.write('合计：colors ' + report.totals.colors + ' / spacing ' + report.totals.spacing
  + ' / radius ' + report.totals.radius + ' / literals ' + report.totals.literals + ' / 留档 ' + report.totals.register + '\n');
if (report.skipped.length > 0) {
  process.stdout.write('需人工（struct 外引用）' + report.skipped.length + ' 处：\n');
  for (const s of report.skipped.slice(0, 20)) process.stdout.write('  ' + s.file + ':' + s.line + ' ' + s.reason + '\n');
}
process.exit(EXIT_OK);
