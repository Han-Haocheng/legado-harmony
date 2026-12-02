#!/usr/bin/env node
/**
 * scripts/gen-color-scheme.mjs —— 生成 entry/src/main/ets/ui/theme/ColorSchemeData.ets
 *
 * 真源：上游 legado app/src/main/java/io/legado/app/ui/theme/colorScheme/*.kt（12 文件）
 *   每个文件两个构造：lightColorScheme(...) / darkColorScheme(...)，各 47 个「角色 = Color(0xAARRGGBB)」。
 * 数据量：12 套 × 47 角色 × 2 明暗 = 1128 值。
 *
 * 用法（仓库根）：
 *   node scripts/gen-color-scheme.mjs                      # 写 ColorSchemeData.ets + cases/color-scheme-presets/upstream.json
 *   node scripts/gen-color-scheme.mjs --check              # 只校验现有文件与上游一致（不写）
 *   node scripts/gen-color-scheme.mjs --json               # stdout 只输出 JSON 摘要
 *   node scripts/gen-color-scheme.mjs --upstream <dir> --pin <sha> --out <file> --json-out <file>
 *
 * 复算命令（上游 pin 固定，见 UPSTREAM.lock）：
 *   git -C /mnt/d/Project/legado-with-MD3 ls-tree -r --name-only 2e2c63c3a7d2786719919fd0b11a197af9cf29bd \
 *     app/src/main/java/io/legado/app/ui/theme/colorScheme
 *
 * 退出码：0 = 成功/一致；1 = --check 不一致；2 = 用法或上游不可读。
 */
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, writeFileSync, readFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = fileURLToPath(new URL('../', import.meta.url));
const PIN_DEFAULT = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';
const UPSTREAM_DEFAULT = '/mnt/d/Project/legado-with-MD3';
const SCHEME_DIR = 'app/src/main/java/io/legado/app/ui/theme/colorScheme';
const OUT_DEFAULT = join(REPO, 'entry/src/main/ets/ui/theme/ColorSchemeData.ets');
const JSON_DEFAULT = join(REPO, 'cases/color-scheme-presets/upstream.json');

function fail(msg, code) {
  process.stderr.write('gen-color-scheme: ' + msg + '\n');
  process.exit(code === undefined ? 2 : code);
}

function parseArgs(argv) {
  const out = { pin: PIN_DEFAULT, upstream: UPSTREAM_DEFAULT, out: OUT_DEFAULT, jsonOut: JSON_DEFAULT, check: false, json: false };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--pin') out.pin = argv[++i];
    else if (a === '--upstream') out.upstream = argv[++i];
    else if (a === '--out') out.out = resolve(argv[++i]);
    else if (a === '--json-out') out.jsonOut = resolve(argv[++i]);
    else if (a === '--check') out.check = true;
    else if (a === '--json') out.json = true;
    else if (a === '-h' || a === '--help') { process.stdout.write(readFileSync(fileURLToPath(import.meta.url), 'utf8').split('*/')[0] + '*/\n'); process.exit(0); }
    else fail('未知参数：' + a);
  }
  return out;
}

function gitShow(upstream, pin, path) {
  try {
    return execFileSync('git', ['-C', upstream, 'show', pin + ':' + path], { encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 });
  } catch (e) {
    fail('读不到上游文件 ' + path + '（upstream=' + upstream + ', pin=' + pin + '）：' + String(e.message).split('\n')[0]);
  }
}

function parseSchemeBlock(source, ctorName) {
  const lines = source.split('\n');
  const startIdx = lines.findIndex((l) => l.indexOf(ctorName + '(') >= 0);
  if (startIdx < 0) fail('上游文件缺少 ' + ctorName + '(...)');
  const roles = [];
  const re = /^\s+([A-Za-z][A-Za-z0-9]*) = Color\((0x[0-9A-Fa-f]{8})\)/;
  for (let i = startIdx + 1; i < lines.length; i++) {
    const line = lines[i];
    if (/^\s{4}\)\s*$/.test(line)) break;
    const m = re.exec(line);
    if (m !== null) roles.push({ name: m[1], argb: m[2].toUpperCase().replace('0X', '#') });
  }
  return roles;
}

function build() {
  const args = parseArgs(process.argv.slice(2));
  if (!existsSync(args.upstream)) fail('上游目录不存在：' + args.upstream);
  const listing = execFileSync('git', ['-C', args.upstream, 'ls-tree', '-r', '--name-only', args.pin, SCHEME_DIR], { encoding: 'utf8' })
    .split('\n').map((s) => s.trim()).filter((s) => s.endsWith('.kt')).sort();
  if (listing.length !== 12) fail('期望 12 个色板文件，实际 ' + listing.length);
  const presets = [];
  let roleOrder = null;
  let total = 0;
  for (const path of listing) {
    const file = path.split('/').pop();
    const name = file.replace(/ColorScheme\.kt$/, '');
    const src = gitShow(args.upstream, args.pin, path);
    const light = parseSchemeBlock(src, 'lightColorScheme');
    const darkSrc = src.slice(src.indexOf('lightColorScheme('));
    const dark = parseSchemeBlock(darkSrc, 'darkColorScheme');
    if (light.length !== 47 || dark.length !== 47) fail(name + ' 角色数不是 47：light=' + light.length + ' dark=' + dark.length);
    const lightNames = light.map((r) => r.name).join(',');
    const darkNames = dark.map((r) => r.name).join(',');
    if (lightNames !== darkNames) fail(name + ' 明暗角色名或顺序不一致');
    if (roleOrder === null) roleOrder = light.map((r) => r.name);
    else if (roleOrder.join(',') !== lightNames) fail(name + ' 与首套色板的角色顺序不一致');
    presets.push({ name, light: light.map((r) => r.argb), dark: dark.map((r) => r.argb) });
    total += light.length + dark.length;
  }
  return { args, presets, roleOrder, total };
}

function renderEts(data) {
  const L = [];
  L.push('/**');
  L.push(' * ColorSchemeData —— 上游 12 套 Material3 静态预设色板（纯数据面，逐值 1:1）。');
  L.push(' *');
  L.push(' * 由 scripts/gen-color-scheme.mjs 生成，**不要手改**；改真源请改上游并重跑生成器。');
  L.push(' * 上游：app/src/main/java/io/legado/app/ui/theme/colorScheme/*.kt（12 文件 / 1297 行 / pin ' + data.args.pin + '）');
  L.push(' * 复算：git -C /mnt/d/Project/legado-with-MD3 ls-tree -r --name-only <pin> app/src/main/java/io/legado/app/ui/theme/colorScheme');
  L.push(' * 数据量：12 套 × 47 角色 × 2 明暗 = ' + data.total + ' 值；golden 见 cases/color-scheme-presets。');
  L.push(' *');
  L.push(' * 与上游的对应关系：');
  L.push(' *   light/dark 数组下标 = 上游 lightColorScheme(...) / darkColorScheme(...) 的**参数书写顺序**');
  L.push(' *   （即 COLOR_SCHEME_ROLE_ORDER，47 项），不是 Material3 ColorScheme 的声明顺序；');
  L.push(' *   值 = 上游 Color(0xAARRGGBB) 的 ARGB，写成 \'#AARRGGBB\' 字符串（ArkUI 直接吃）。');
  L.push(' * 本文件只落数据，不含引擎：AppThemeMode → 预设的选表、以及 47 角色 → 组件取色的分发另卡。');
  L.push(' */');
  L.push('');
  L.push('/** 上游 pin（重跑生成器时对齐它） */');
  L.push("export const COLOR_SCHEME_UPSTREAM_PIN: string = '" + data.args.pin + "';");
  L.push('');
  L.push('/** 47 个角色名，顺序 = 上游构造参数顺序（12 套全部一致，生成器逐套校验过） */');
  L.push('export const COLOR_SCHEME_ROLE_ORDER: string[] = [');
  for (let i = 0; i < data.roleOrder.length; i++) {
    L.push("  '" + data.roleOrder[i] + "'" + (i === data.roleOrder.length - 1 ? '' : ','));
  }
  L.push('];');
  L.push('');
  L.push('/** 12 套预设名，顺序 = 上游 colorScheme/ 目录 ls-tree 顺序（August…Yuuka） */');
  L.push('export const COLOR_SCHEME_NAMES: string[] = [');
  for (let i = 0; i < data.presets.length; i++) {
    L.push("  '" + data.presets[i].name + "'" + (i === data.presets.length - 1 ? '' : ','));
  }
  L.push('];');
  L.push('');
  L.push('/** 一套预设：亮色/暗色各 47 个 ARGB 色串，下标与 COLOR_SCHEME_ROLE_ORDER 对齐 */');
  L.push('export class ColorSchemePreset {');
  L.push('  readonly name: string;');
  L.push('  readonly light: string[];');
  L.push('  readonly dark: string[];');
  L.push('');
  L.push('  constructor(name: string, light: string[], dark: string[]) {');
  L.push('    this.name = name;');
  L.push('    this.light = light;');
  L.push('    this.dark = dark;');
  L.push('  }');
  L.push('}');
  L.push('');
  L.push('/** 12 套预设数据（生成产物，逐值对应上游） */');
  L.push('export const COLOR_SCHEME_PRESETS: ColorSchemePreset[] = [');
  for (const p of data.presets) {
    L.push("  new ColorSchemePreset('" + p.name + "', [");
    for (let i = 0; i < p.light.length; i++) L.push("    '" + p.light[i] + "'" + (i === p.light.length - 1 ? '' : ','));
    L.push('  ], [');
    for (let i = 0; i < p.dark.length; i++) L.push("    '" + p.dark[i] + "'" + (i === p.dark.length - 1 ? '' : ','));
    L.push('  ])' + (p === data.presets[data.presets.length - 1] ? '' : ','));
  }
  L.push('];');
  L.push('');
  return L.join('\n');
}

function renderJson(data) {
  return JSON.stringify({ pin: data.args.pin, roleOrder: data.roleOrder, total: data.total, presets: data.presets }, null, 2) + '\n';
}

const data = build();
const ets = renderEts(data);
const json = renderJson(data);
if (data.args.check) {
  const cur = existsSync(data.args.out) ? readFileSync(data.args.out, 'utf8') : '';
  const same = cur === ets;
  if (data.args.json) process.stdout.write(JSON.stringify({ pass: same, total: data.total, presets: data.presets.length, roles: data.roleOrder.length }) + '\n');
  else process.stdout.write((same ? '一致：' : '不一致（重跑生成器）：') + data.args.out + '（' + data.total + ' 值）\n');
  process.exit(same ? 0 : 1);
}
for (const [file, body] of [[data.args.out, ets], [data.args.jsonOut, json]]) {
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, body);
}
if (data.args.json) process.stdout.write(JSON.stringify({ pass: true, total: data.total, presets: data.presets.length, roles: data.roleOrder.length, out: data.args.out, jsonOut: data.args.jsonOut }) + '\n');
else process.stdout.write('已生成 ' + data.args.out + '（' + data.total + ' 值 / ' + data.presets.length + ' 套 / ' + data.roleOrder.length + ' 角色）\n已生成 ' + data.args.jsonOut + '\n');
