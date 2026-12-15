#!/usr/bin/env node
/**
 * check-case-pin-drift.mjs —— case 产品依赖漂移检测（切片等价门禁的前置，fail-closed）
 *
 * 背景（#398 收口发现）：case 定稿后产品文件被改会静默漂移 —— ① case 里钉的产品 sha 过期，
 * ② 重放清单缺新 import（Node 报 ERR_INVALID_MODULE_SPECIFIER）；两种都只能靠别的卡偶然撞出来。
 *
 * 判据对象 = case 的「产品依赖」：case 机器面（prepare/run/verify/check 等 *.mjs/*.ts 与 replay-plan.json）
 * 里出现的产品树路径（entry/ cmp/ kmp/ AppScope 下、带 .ets/.ts 扩展、不含占位符）。
 *
 * 判定：
 *   pin-stale     显式钉 sha 的产品依赖，当前 sha 与钉值不符                          → FAIL
 *   dep-missing   结构化声明（钉值 / replay-plan.json 的 src、extraCopies.src）的产品文件不存在 → FAIL
 *   manifest-gap  replay-plan 产品 src 的 import 说明符既不在 replaces、也不在清单 out 集 → FAIL
 *   dep-unpinned  有产品依赖但没有任何显式钉：全量下只 warn；--changed 下对本次改动触及的依赖判红
 *
 * 钉的两形（都在判据内）：① 成对 ['<产品路径>', '<64 位 sha>']（pdf-pixel-chain 起的口径）；
 * ② 命名常量 <K>_SHA = '<64 位 sha>'，K 与该文件里 FILES 映射的键同名（如 loader → LOADER_SHA）。
 *
 * 行为两档（--json 字段 staticExecBreach / requiresCaseRerun）—— 脚本只说它能证的：
 *   静态可证执行面已断的只有 dep-missing / manifest-gap（staticExecBreach=true）；
 *   单凭 sha 漂移不能断言行为变了（#388 那类等价重构正是「过期但行为未变」），所以
 *   staticExecBreach=false 时一律给 requiresCaseRerun=true，必须复跑该 case：
 *   绿 = 刷新 sha 钉（golden 不用重产），红 = 按「行为已变」重产 golden。脚本不替人下这个结论。
 *
 * --changed 语义：只看本次改动触及的产品文件（--files 显式给，或 git diff origin/main...HEAD + 工作区未提交），
 * 只对消费这些文件的 case 下结论：钉过期 / 清单缺 import / 依赖未钉 任一命中 exit 1，并列出受影响 case。
 *
 * 语义边界（判据主源即本段，别处只许给指针）：
 *   - check-no-dup.mjs：管「同一能力不许两份实现」的债务棘轮（只许降），判据对象是代码文本里的重复族。
 *     本脚本判「case 依赖的产品文件 sha 是否仍是钉值」，与重复族无关，也不写任何只许降的基线 ——
 *     棘轮机制全仓仍只有 check-no-dup 那一套（判据见其头部注释）。
 *   - gate-harmony-slice.mjs：管 case 的行为等价（apk2hap case / fidelity / conventions）；本脚本是它的前置：
 *     依赖漂移未清时，case 的绿可能是拿旧代码比出来的假绿。
 *     testdata/reader-pagination/check-drift.mjs（#360 修过 fail-open）是同一道理的单 case 版，
 *     只覆盖 reader-pagination 的 ts 镜像面；本脚本覆盖 cases/ 全量的产品依赖面，两者不互相替代。
 *
 * 机读输出 = {pass, result, scope, summary, casesAffected, findings}：本脚本不新增一份「pass + 结论字段」的 JSON 信封实现
 *   （该信封族的 canonical 是 scripts/_report.mjs，尚未落地；族定义与探测见 scripts/check-no-dup.mjs 的 gateJsonEnvelope）。
 *
 * 用法：
 *   node scripts/check-case-pin-drift.mjs [--changed] [--files <a,b>] [--json] [--help]
 * 退出码：0 = 通过；1 = 有漂移；2 = 用法 / 前置错误。
 */
import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { dirname, join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { EXIT_FAIL, EXIT_OK, EXIT_USAGE, helpText } from './_cli.mjs';
import { parseArgs } from './_args.mjs';

const SELF = fileURLToPath(import.meta.url);
const ROOT = resolve(dirname(SELF), '..');
const CASES = join(ROOT, 'cases');
const PRODUCT_PREFIXES = ['entry/', 'cmp/', 'kmp/', 'AppScope/'];
const PRODUCT_EXT_RE = 'ets|ts';

const sha256 = (buf) => createHash('sha256').update(buf).digest('hex');
const p8 = (s) => (s ? String(s).slice(0, 8) + '…' : '∅');
const norm = (s) => String(s).toLowerCase().replace(/[^a-z0-9]/g, '');
const relOf = (abs) => relative(ROOT, abs).split('\\').join('/');
function fail(msg) { process.stderr.write('check-case-pin-drift: ' + msg + '\n'); process.exit(EXIT_USAGE); }
function isProduct(rel) { return PRODUCT_PREFIXES.some((p) => String(rel).startsWith(p)); }

const args = { changed: false, files: null, json: false, help: false };
{
  const parsed = parseArgs(process.argv.slice(2), {
    flags: { '--changed': 'boolean', '--files': 'string', '--json': 'boolean', '--help': 'boolean' },
    unknown: 'error',
    positional: 'error',
  });
  if (!parsed.ok) fail('参数错误：' + parsed.errors.join('；'));
  args.changed = parsed.values['--changed'] === true;
  args.files = parsed.values['--files'] === undefined ? null : String(parsed.values['--files']);
  args.json = parsed.values['--json'] === true;
  args.help = parsed.values['--help'] === true;
}
if (args.help) { process.stdout.write(helpText(import.meta.url) + '\n'); process.exit(EXIT_OK); }

// ---- 判据实现（单源） ------------------------------------------------------

/** 产品路径字面量（只取带 .ets/.ts 扩展、不含占位符的完整路径）。 */
function productPaths(src) {
  const hits = [];
  const re = new RegExp('((?:entry|cmp|kmp|AppScope)/[A-Za-z0-9_./-]*\\.(?:' + PRODUCT_EXT_RE + '))', 'g');
  for (const m of src.matchAll(re)) {
    const t = m[1];
    if (/[<>*{}$%\s]/.test(t)) continue;
    if (hits.indexOf(t) < 0) hits.push(t);
  }
  return hits;
}

/** 钉形①：成对 ['<产品路径>', '<64 位 sha256>']。 */
function pairPins(src) {
  const hits = [];
  const re = /\[\s*(['"])([^'"]*(?:entry|cmp|kmp|AppScope)\/[^'"]*\.(?:ets|ts))\1\s*,\s*(['"])([0-9a-f]{64})\3\s*\]/g;
  for (const m of src.matchAll(re)) hits.push({ path: m[2], sha: m[4], shape: 'pair', key: null });
  return hits;
}

/** 钉形②：<K>_SHA = '<sha>'，K 与该文件 FILES 映射里的键同名（如 loader → LOADER_SHA）。 */
function namedPins(src) {
  const paths = productPaths(src);
  const mapKeys = [];
  const mapRe = /([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(['"])([^'"]*(?:entry|cmp|kmp|AppScope)\/[^'"]*\.(?:ets|ts))\2/g;
  for (const m of src.matchAll(mapRe)) mapKeys.push({ key: m[1], path: m[3] });
  const hits = [];
  const constRe = /\b([A-Za-z_][A-Za-z0-9_]*)_SHA(?:256)?\s*=\s*(['"])([0-9a-f]{64})\2/g;
  for (const m of src.matchAll(constRe)) {
    const k = norm(m[1]);
    const hit = mapKeys.find((x) => norm(x.key) === k) ||
      (paths.length === 1 ? { key: m[1], path: paths[0] } : null);
    if (hit) hits.push({ path: hit.path, sha: m[3], shape: 'named:' + m[1], key: hit.key });
  }
  return hits;
}

/** .ets/.ts 里的 import / export-from / 副作用 import 说明符。 */
function specifiers(src) {
  const hits = [];
  for (const re of [/from\s*(['"])([^'"]+)\1/g, /import\s*(['"])([^'"]+)\1/g]) {
    for (const m of src.matchAll(re)) if (hits.indexOf(m[2]) < 0) hits.push(m[2]);
  }
  return hits;
}

/** replaces 的键有两种写法：纯说明符，或整句 "from '<说明符>'"。统一取说明符。 */
function replaceSpec(key) {
  const raw = String(key);
  const quoted = /^(['"])(.*)\1$/.exec(raw);      // 形如 '"'../../data/entities/HttpTTS"'
  if (quoted) return quoted[2];
  const m = /from\s*(['"])([^'"]+)\1/.exec(raw);   // 形如 "'"from '@kit.CoreFileKit"'"
  return m ? m[2] : raw;
}

function walkCase(dir, acc) {
  let entries;
  try { entries = readdirSync(dir, { withFileTypes: true }); } catch (e) { return acc; }
  for (const e of entries) {
    if (e.name.startsWith('.') || e.name === 'node_modules') continue;
    const p = join(dir, e.name);
    if (e.isDirectory()) { walkCase(p, acc); continue; }
    if (e.name === 'replay-plan.json') acc.push(p);
    else if (e.name.endsWith('.mjs')) acc.push(p);
    else if (e.name.endsWith('.ts') && !e.name.endsWith('.d.ts')) acc.push(p);
  }
  return acc;
}

/** 一个 case 的产品依赖、钉与判定。 */
function analyzeCase(id) {
  const dir = join(CASES, id);
  const machinery = walkCase(dir, []);
  const deps = new Map();   // rel -> { structured }
  const pins = [];          // { path, sha, shape, from, line }
  const findings = [];
  const addDep = (rel, structured) => {
    const cur = deps.get(rel) || { structured: false };
    cur.structured = cur.structured || structured;
    deps.set(rel, cur);
  };
  const lineOf = (src, idx) => src.slice(0, idx).split('\n').length;

  for (const abs of machinery) {
    const rel = relOf(abs);
    let src;
    try { src = readFileSync(abs, 'utf8'); } catch (e) { continue; }

    if (abs.endsWith('replay-plan.json')) {
      let plan;
      try { plan = JSON.parse(src); } catch (e) {
        findings.push({ class: 'manifest-bad', path: rel, detail: 'replay-plan.json 解析失败' });
        continue;
      }
      const copies = (Array.isArray(plan.files) ? plan.files : []).concat(Array.isArray(plan.extraCopies) ? plan.extraCopies : []);
      const outs = copies.map((f) => (typeof f.out === 'string' ? f.out : null)).filter(Boolean);
      for (const f of copies) {
        if (typeof f.src !== 'string' || !isProduct(f.src)) continue;
        addDep(f.src, true);
        const abs2 = join(ROOT, f.src);
        if (!existsSync(abs2)) continue;   // dep-missing 在统一出口判
        const body = readFileSync(abs2, 'utf8');
        const replaced = (Array.isArray(f.replaces) ? f.replaces : [])
          .map((x) => (Array.isArray(x) ? replaceSpec(x[0]) : null)).filter(Boolean);
        for (const spec of specifiers(body)) {
          if (spec.startsWith('node:')) continue;
          if (replaced.indexOf(spec) >= 0) continue;
          const base = dirname(String(f.out || f.src));
          const target = resolve('/', base, spec).slice(1);
          const hasExt = /\.(?:ets|ts|js|mjs|cjs|json)$/.test(spec);
          const hit = hasExt && outs.some((o) => o === target || o === target + '.ts' || o.replace(/\.ets$/, '.ts') === target);
          if (hit) continue;
          findings.push({
            class: 'manifest-gap', path: f.src, spec: spec, manifest: rel, out: f.out,
            detail: '说明符 ' + spec + ' 既不在 replaces 也不在清单 out 集（重放会 ERR_INVALID_MODULE_SPECIFIER / MODULE_NOT_FOUND）',
          });
        }
      }
      continue;
    }

    for (const pin of pairPins(src).concat(namedPins(src))) {
      const at = src.indexOf(pin.sha);
      pins.push(Object.assign({ from: rel, line: lineOf(src, at < 0 ? 0 : at) }, pin));
      addDep(pin.path, true);
    }
    for (const p of productPaths(src)) addDep(p, false);
  }

  let depsExisting = 0;
  let depsPinned = 0;
  const depRels = [];
  for (const [rel, info] of deps) {
    const abs = join(ROOT, rel);
    if (!existsSync(abs)) {
      if (info.structured) findings.push({ class: 'dep-missing', path: rel, detail: '结构化声明的产品文件不存在（改名/移动/删除）' });
      continue;   // 字面量里的模板/生成路径（如 b3-* 往 out 树写 stub）不算依赖
    }
    depsExisting++;
    depRels.push(rel);
    const actual = sha256(readFileSync(abs));
    const pin = pins.find((x) => x.path === rel);
    if (pin) depsPinned++;
    if (pin && pin.sha !== actual) {
      findings.push({
        class: 'pin-stale', path: rel, expected: pin.sha, actual: actual, from: pin.from, line: pin.line,
        detail: '钉值过期（' + pin.shape + '）：' + pin.from + ':' + pin.line + ' 钉 ' + p8(pin.sha) + '，当前产品 ' + p8(actual),
      });
    } else if (!pin) {
      findings.push({ class: 'dep-unpinned', path: rel, actual: actual, detail: '该 case 使用此产品文件但没有 sha 钉（以后改了不会有机器判据）' });
    }
  }

  return { id: id, deps: deps.size, depsExisting: depsExisting, depsPinned: depsPinned, depRels: depRels, pins: pins, findings: findings };
}

/** --changed 的改动集：显式 --files，或 git（origin/main...HEAD + 工作区未提交）。 */
function changedProducts() {
  if (args.files) return { source: '--files', files: args.files.split(',').map((s) => s.trim()).filter(Boolean) };
  let raw = '';
  try {
    raw += execFileSync('git', ['-C', ROOT, 'diff', '--name-only', '--diff-filter=ACMRT', 'origin/main...HEAD'], { encoding: 'utf8' });
    raw += execFileSync('git', ['-C', ROOT, 'status', '--porcelain'], { encoding: 'utf8' });
  } catch (e) {
    fail('--changed 需要 git 与可解析的 origin/main（git diff 失败：' + String(e.message).split('\n')[0] + '）');
  }
  const files = [];
  for (const line of raw.split('\n')) {
    const t = line.trim();
    if (!t) continue;
    const seg = t.split(' ').filter(Boolean).slice(-1)[0];
    if (files.indexOf(seg) < 0) files.push(seg);
  }
  return { source: 'git origin/main...HEAD + worktree', files: files };
}

const changed = args.changed ? changedProducts() : null;
const changedProduct = changed ? changed.files.filter(isProduct) : null;

const ids = readdirSync(CASES, { withFileTypes: true })
  .filter((d) => d.isDirectory() && !d.name.startsWith('_'))
  .map((d) => d.name);
const analyzed = ids.map(analyzeCase);

const HARD = { 'pin-stale': true, 'dep-missing': true, 'manifest-gap': true, 'manifest-bad': true };
const EXEC_BREACH = { 'dep-missing': true, 'manifest-gap': true, 'manifest-bad': true };
const findings = [];
const affected = [];
for (const c of analyzed) {
  const onChanged = c.findings.filter((f) => !changedProduct || (f.path && changedProduct.indexOf(f.path) >= 0));
  const reportable = onChanged.filter((f) => HARD[f.class] || (f.class === 'dep-unpinned' && changedProduct != null));
  if (changedProduct) {
    const touched = c.depRels.filter((p) => changedProduct.indexOf(p) >= 0);
    if (touched.length > 0) {
      affected.push({ case: c.id, files: touched, status: touched.map((p) => {
        const f = c.findings.find((x) => x.path === p);
        return p + ' → ' + (f ? f.class : 'pin-current');
      }) });
    }
    if (reportable.length === 0) continue;
  }
  for (const f of reportable) {
    findings.push(Object.assign({ case: c.id }, f, {
      staticExecBreach: EXEC_BREACH[f.class] === true,
      requiresCaseRerun: EXEC_BREACH[f.class] !== true,
    }));
  }
}

const pass = findings.length === 0;
const summary = {
  cases: analyzed.length,
  casesWithProductDeps: analyzed.filter((c) => c.depsExisting > 0).length,
  deps: analyzed.reduce((n, c) => n + c.deps, 0),
  depsExisting: analyzed.reduce((n, c) => n + c.depsExisting, 0),
  depsPinned: analyzed.reduce((n, c) => n + c.depsPinned, 0),
  depsUnpinned: analyzed.reduce((n, c) => n + (c.depsExisting - c.depsPinned), 0),
  explicitPins: analyzed.reduce((n, c) => n + c.pins.length, 0),
  findingClasses: findings.reduce((m, f) => { m[f.class] = (m[f.class] || 0) + 1; return m; }, {}),
};
const report = {
  pass: pass,
  result: pass ? 'PASS' : 'DRIFT',
  scope: changedProduct
    ? { mode: 'changed', source: changed.source, productFiles: changedProduct.length, casesAffected: affected.length }
    : { mode: 'all', cases: analyzed.length },
  summary: summary,
  casesAffected: affected,
  findings: findings,
  boundary: '判据边界单源在 scripts/check-case-pin-drift.mjs 头部注释：check-no-dup=重复族债务棘轮；gate-harmony-slice=case 行为等价；本脚本=两者的前置依赖漂移',
};

if (args.json) {
  process.stdout.write(JSON.stringify(report, null, 2) + '\n');
  process.exit(pass ? EXIT_OK : EXIT_FAIL);
}
process.stdout.write('case 产品依赖漂移检测（' + (changedProduct ? '--changed' : '全量') + '）\n');
process.stdout.write('  范围：case ' + summary.cases + ' 个，有产品依赖 ' + summary.casesWithProductDeps + ' 个；依赖 ' + summary.deps +
  ' 项（已钉 ' + summary.depsPinned + '，未钉 ' + summary.depsUnpinned + '），显式钉 ' + summary.explicitPins + ' 处\n');
if (changedProduct) {
  process.stdout.write('  改动源：' + changed.source + ' → 产品文件 ' + changedProduct.length + ' 个，受影响 case ' + affected.length + ' 个\n');
  for (const a of affected) process.stdout.write('    cases/' + a.case + '\n      ' + a.status.join('\n      ') + '\n');
}
if (pass) {
  process.stdout.write('  判定：PASS（无漂移）\n');
} else {
  for (const f of findings) {
    process.stdout.write('  DRIFT ' + f.class + '  cases/' + f.case + '  ' + (f.path || f.manifest || '') + '\n        ' + (f.detail || ''));
    if (f.expected || f.actual) process.stdout.write('（期望 ' + p8(f.expected) + ' 实际 ' + p8(f.actual) + '）');
    process.stdout.write('\n');
  }
  const exec = findings.filter((f) => f.staticExecBreach).length;
  process.stdout.write('  判定：DRIFT（判红 ' + findings.length + ' 处）\n');
  process.stdout.write('  处置：静态可证执行面已断 ' + exec + ' 处（先修重放清单 / 路径）；其余 ' + (findings.length - exec) +
    ' 处只有 sha 漂移 → 复跑该 case：绿＝刷新 sha 钉，红＝按「行为已变」重产 golden\n');
}
process.exit(pass ? EXIT_OK : EXIT_FAIL);
