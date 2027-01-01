#!/usr/bin/env node
/**
 * cases/color-scheme-presets/run.mjs —— 主题预设数据面 1:1 校验（1128 值）。
 *
 * 被测物：entry/src/main/ets/ui/theme/ColorSchemeData.ets（由 scripts/gen-color-scheme.mjs 生成）
 * golden：cases/color-scheme-presets/golden.json（同一生成器从上游 12 个 .kt 抽出，1128 项）
 *
 * 用法（仓库根）：
 *   node cases/color-scheme-presets/run.mjs [--stage all|g1|g2|g3] [--json] [--update]
 *
 * 阶段：
 *   g1 upstream   从上游 .kt 现场重抽（scripts/gen-color-scheme.mjs），与 golden 逐值比对，并要求 1128 项
 *   g2 data-file  解析 ColorSchemeData.ets，要求 12 套 × 47 角色 × 2 = 1128，名字/角色顺序与 golden 一致
 *   g3 fidelity   goldenvs data-file 的 1128 项逐值相等（判据 totalItems=1128 且 missing=0）
 *
 * --update 用现场重抽结果覆写 cases/color-scheme-presets/golden.json。
 * 退出码：0 = 全 PASS（上游缺失时 SKIP，exit 0）；1 = 有 FAIL；2 = 用法错误。
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { spawnSync } from 'node:child_process';
import { assertProductPins } from "../../scripts/case-product-pin.mjs";

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const CASE = join(REPO, 'cases', 'color-scheme-presets');
const OUT = join(REPO, 'out', 'color-scheme-presets');
const DATA_FILE = join(REPO, 'entry/src/main/ets/ui/theme/ColorSchemeData.ets');
const GOLDEN = join(CASE, 'golden.json');
const UPSTREAM = process.env.LEGADO_UPSTREAM || '/mnt/d/Project/legado-with-MD3';
const GATES = ['g1', 'g2', 'g3'];

// #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是 runner 模式（无 prepare stage），
// 故 pin 断言放在 runner 入口最先执行；产品漂移即本 case 需复跑，直接 fail-closed 退 2。
function failPins(msg) { process.stderr.write("pin(color-scheme-presets): " + msg + "\n"); process.exit(2); }
assertProductPins({
  selfRoot: REPO,
  caseDir: CASE,
  fail: failPins,
  pins: [
    ['entry/src/main/ets/ui/theme/ColorSchemeData.ets',
     'faa3f0017ba7972ffcdf91eab1a045d1e4d6003cf138140a6a3516c9f59012c8'],
  ],
});

const EXPECT_ITEMS = 1128;
const EXPECT_PRESETS = 12;
const EXPECT_ROLES = 47;

const USAGE = [
  '用法：node cases/color-scheme-presets/run.mjs [--stage all|g1|g2|g3] [--json] [--update]',
  '退出码：0 = PASS/SKIP；1 = FAIL；2 = 用法',
].join('\n');

function usageFail(msg) {
  process.stderr.write('run.mjs: ' + msg + '\n' + USAGE + '\n');
  process.exit(2);
}

const argv = process.argv.slice(2);
const args = { stage: 'all', json: false, update: false };
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (a === '--stage') { const v = argv[++i]; if (v !== 'all' && !GATES.includes(v)) usageFail('未知阶段：' + v); args.stage = v; }
  else if (a === '--json') args.json = true;
  else if (a === '--update') args.update = true;
  else if (a === '-h' || a === '--help') { process.stdout.write(USAGE + '\n'); process.exit(0); }
  else usageFail('未知参数：' + a);
}
const wanted = args.stage === 'all' ? GATES : [args.stage];

function parseEts(text) {
  const namesBlock = /export const COLOR_SCHEME_NAMES: string\[\] = \[([\s\S]*?)\];/.exec(text);
  const roleBlock = /export const COLOR_SCHEME_ROLE_ORDER: string\[\] = \[([\s\S]*?)\];/.exec(text);
  if (namesBlock === null || roleBlock === null) return { error: '找不到 COLOR_SCHEME_NAMES / COLOR_SCHEME_ROLE_ORDER' };
  const strings = (s) => (s.match(/'[^']*'/g) || []).map((x) => x.slice(1, -1));
  const names = strings(namesBlock[1]);
  const roleOrder = strings(roleBlock[1]);
  const presets = [];
  const parts = text.split('new ColorSchemePreset(');
  for (let i = 1; i < parts.length; i++) {
    const body = parts[i];
    const nameM = /^\s*'([^']+)'/.exec(body);
    const arrs = body.match(/\[([\s\S]*?)\]/g) || [];
    if (nameM === null || arrs.length < 2) return { error: '解析 ColorSchemePreset 失败（第 ' + i + ' 项）' };
    presets.push({ name: nameM[1], light: strings(arrs[0]), dark: strings(arrs[1]) });
  }
  return { names, roleOrder, presets };
}

function runGen(jsonOut, etsOut) {
  const res = spawnSync(process.execPath, ['scripts/gen-color-scheme.mjs', '--json', '--out', etsOut, '--json-out', jsonOut], { cwd: REPO, encoding: 'utf8', maxBuffer: 32 * 1024 * 1024 });
  return { code: res.status, stdout: res.stdout || '', stderr: res.stderr || '' };
}

mkdirSync(OUT, { recursive: true });
const results = {};
let skipped = false;

// g1: 现场重抽 vs golden
if (wanted.includes('g1')) {
  const freshJson = join(OUT, 'upstream-fresh.json');
  const freshEts = join(OUT, 'ColorSchemeData.fresh.ets');
  const gen = runGen(freshJson, freshEts);
  if (gen.code !== 0) {
    const missingUpstream = !existsSync(UPSTREAM);
    results.g1 = { pass: missingUpstream, skipped: missingUpstream, detail: (missingUpstream ? 'SKIP 上游缺失：' : 'FAIL 生成器失败：') + (gen.stderr.split('\n')[0] || '') };
    if (missingUpstream) skipped = true;
  } else {
    const fresh = JSON.parse(readFileSync(freshJson, 'utf8'));
    const golden = JSON.parse(readFileSync(GOLDEN, 'utf8'));
    const same = JSON.stringify(fresh) === JSON.stringify(golden);
    if (!same && args.update) writeFileSync(GOLDEN, JSON.stringify(fresh, null, 2) + '\n');
    results.g1 = {
      pass: same || args.update,
      items: fresh.total,
      presets: fresh.presets.length,
      roles: fresh.roleOrder.length,
      detail: (same ? '与 golden 一致' : (args.update ? 'golden 已更新' : 'golden 过期，跑 --update')) + '（' + fresh.total + ' 值）',
    };
  }
}

// g2: data 文件形状
if (wanted.includes('g2')) {
  if (!existsSync(DATA_FILE)) {
    results.g2 = { pass: false, detail: 'FAIL 数据文件不存在：' + DATA_FILE };
  } else {
    const parsed = parseEts(readFileSync(DATA_FILE, 'utf8'));
    if (parsed.error !== undefined) {
      results.g2 = { pass: false, detail: 'FAIL ' + parsed.error };
    } else {
      const items = parsed.presets.reduce((n, p) => n + p.light.length + p.dark.length, 0);
      const ok = parsed.presets.length === EXPECT_PRESETS && parsed.roleOrder.length === EXPECT_ROLES && items === EXPECT_ITEMS
        && parsed.presets.every((p) => p.light.length === EXPECT_ROLES && p.dark.length === EXPECT_ROLES);
      results.g2 = { pass: ok, items, presets: parsed.presets.length, roles: parsed.roleOrder.length, detail: ok ? '形状正确（12 × 47 × 2 = 1128）' : 'FAIL 形状不符' };
    }
  }
}

// g3: 逐值保真
if (wanted.includes('g3')) {
  const golden = existsSync(GOLDEN) ? JSON.parse(readFileSync(GOLDEN, 'utf8')) : null;
  const parsed = existsSync(DATA_FILE) ? parseEts(readFileSync(DATA_FILE, 'utf8')) : { error: '数据文件不存在' };
  if (golden === null || parsed.error !== undefined) {
    results.g3 = { pass: false, totalItems: 0, missing: 1, detail: 'FAIL ' + (parsed.error || 'golden 不存在') };
  } else {
    let items = 0;
    const diffs = [];
    if (parsed.roleOrder.join(',') !== golden.roleOrder.join(',')) diffs.push('角色顺序不一致');
    for (let p = 0; p < golden.presets.length; p++) {
      const g = golden.presets[p];
      const a = parsed.presets[p];
      if (a === undefined || a.name !== g.name) { diffs.push('第 ' + p + ' 套名字不一致'); continue; }
      for (let i = 0; i < golden.roleOrder.length; i++) {
        for (const mode of ['light', 'dark']) {
          items++;
          if (a[mode][i] !== g[mode][i]) diffs.push(g.name + '.' + mode + '.' + golden.roleOrder[i] + ' 期望 ' + g[mode][i] + ' 实际 ' + a[mode][i]);
        }
      }
    }
    results.g3 = { pass: diffs.length === 0 && items === EXPECT_ITEMS, totalItems: items, missing: diffs.length, detail: diffs.length === 0 ? '1128 项逐值相等' : ('FAIL ' + diffs.length + ' 处不一致：' + diffs.slice(0, 3).join(' | ')) };
  }
}

// 汇总
const keys = Object.keys(results);
const pass = keys.every((k) => results[k].pass === true);
const evidence = { case: 'color-scheme-presets', pass, skipped, items: results.g3 ? results.g3.totalItems : 0, stages: results };
writeFileSync(join(OUT, 'evidence.json'), JSON.stringify(evidence, null, 2) + '\n');
if (args.json) {
  process.stdout.write(JSON.stringify(evidence) + '\n');
} else {
  for (const k of keys) process.stdout.write(k + ': ' + (results[k].pass ? 'PASS' : 'FAIL') + ' —— ' + results[k].detail + '\n');
  process.stdout.write('结果：' + (pass ? 'PASS' : 'FAIL') + '（items=' + evidence.items + '）\n');
}
process.exit(pass ? 0 : 1);
