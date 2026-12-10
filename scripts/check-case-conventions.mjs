#!/usr/bin/env node
/**
 * check-case-conventions.mjs — 只读检查 cases/ 下切片 case 的产物口径。
 *
 * 背景：cases/ 下 28 个切片的 case.json / README 口径不统一，门禁无法批量跑。
 * docs/facts/gate-matrix.md「发现的 5 条口径/措辞差异」记了 5 类差异
 * （README 里 --actual 的 4 种写法含 1 例 /tmp、missing 的 4 种写法、fidelity 括号省略项/场景、
 * golden 与 actual 10 例字节相同 / 17 例仅格式不同）。本脚本只判定、不修复。
 *
 * 用法：
 *   node scripts/check-case-conventions.mjs [--case <id>] [--refs <dir>] [--json]
 * 退出码：0 = 全合规；1 = 有违规；2 = 参数/环境错误。
 *
 * --json（warnings / summary.rules 为附加字段，必需字段不增删）：
 *   {"ok":bool,
 *    "cases":[{"id","dir","violations":[{"rule","detail","path"}],"warnings":[{"rule","detail","path"}]}],
 *    "summary":{"cases":n,"violations":m,"warnings":w,"rules":{"<rule>":命中数}}}
 *
 * ## 路径基准（判据出处）
 * - 复现命令的工作目录是 harmony 仓根（工具已改为全局 CLI apk2hap，cases/README.md「逐条实测命令」以
 *   cd harmony 为前提），因此 case.json 的 argv 与 README 命令块里的相对路径一律相对
 *   PORT_ROOT 解析；refs 占位符（美元符号 + 花括号 refs）展开为 --refs（默认 <repo>/.refs，
 *   PIPELINE.md 硬性规则 4 约定的可写证据位置）。
 * - 允许根 = case 目录 ∪ refs 根 ∪ PORT_ROOT ∪ PORT_ROOT/out ∪ 仓库根。PORT_ROOT 计入允许根，是因为 cli/*.ts、
 *   cases/<id>/*、out/ 三类路径都以它为准（out/ 是不入库的产出目录）。
 * - 在此之上另加「产物必须 case 隔离」：--out/--actual/--report/stdoutFile 落点必须含本 case id 路径段，
 *   否则两个切片并行跑门禁会互相覆盖（28/28 切片当前都是 out/case/<id>/... 或 cases/<id>/...）。
 *
 * ## 规则 id
 *   1 case-json-missing / case-json-parse / case-schema-version / case-id-mismatch
 *   2 path-tmp-absolute / path-outside-roots / path-not-case-scoped
 *   3 readme-missing / readme-evidence-boundary / readme-repro-block / readme-sha256
 *   4 readme-equivalence-claim（诚实性红线）
 *   5 fidelity-count-labels
 *   6 artifact-missing（只 warn，不计 violation）
 *
 * ## 非切片判定（依 cases/README.md §收录范围 + case.json 结构）
 *   a) 目录内没有 case.json（README.md 是文件不是目录；_shared-stubs 无 case.json）→ 跳过
 *   b) case.json 的 mode !== "stages"（js-ts / js-ts-yoga 是 mode=runner 的 js-ts 机制案例）
 *   c) id 命中 cases/README.md §收录范围 明确列出的既有非切片案例（legado）
 *   三条在「全量扫描」与「--case <id>」下一致生效：--case 指向非切片时按跳过处理（exit 0，
 *   记入 summary.skipped），否则 gate-harmony-slice 在 --case / HARMONY_SLICE_ALL=1 下会被假红。
 *
 * 证据真身：切片语料入库在 cases/（工具为全局 CLI，仓内已无 cases 兼容链接，
 * 由 scripts/link-cases.sh 重建）。本脚本扫/读一律以真身为准。
 * 环境逃生门：HARMONY_CASES_DIR 覆盖 cases 根（相对仓根），默认 cases/；
 * ARKTS_PORT_CASES_ROOT 保留给变异自测（在 /tmp 造假 case 目录），优先级低于 HARMONY_CASES_DIR。
 */
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';
import { dirname, isAbsolute, join, normalize, relative, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parseArgs as parseArgsBase } from './_args.mjs';

const SCRIPT_DIR = dirname(fileURLToPath(import.meta.url));
// 独立仓（2026-11-29 起）：脚本在 <repo>/scripts 下，仓根 = SCRIPT_DIR/..
const REPO_ROOT = resolve(SCRIPT_DIR, '..');
// 工具已改为全局 CLI（apk2hap）：不再有仓内 PORT_ROOT，工作目录口径改为本仓根。
const PORT_ROOT = REPO_ROOT;
const CASES_ROOT = resolve(
  process.env.HARMONY_CASES_DIR
    ? (isAbsolute(process.env.HARMONY_CASES_DIR) ? process.env.HARMONY_CASES_DIR : join(REPO_ROOT, process.env.HARMONY_CASES_DIR))
    : process.env.ARKTS_PORT_CASES_ROOT || join(REPO_ROOT, 'cases'),
);
// 冷 refs 自 2026-11-29 起入仓（refs/），默认就指这里。
const DEFAULT_REFS = resolve(join(REPO_ROOT, 'refs'));
const OUT_ROOT = join(PORT_ROOT, 'out');

/** cases/README.md §收录范围 明确排除的既有非切片案例（其余非切片靠 case.json 结构判定）。 */
const NON_SLICE_IDS = new Set(['js-ts', 'js-ts-yoga', 'legado']);

/** argv / README 里的 refs 占位符：美元符号 + 花括号 refs。 */
const REFS_PH = '$' + '{refs}';
const REFS_PH_RE = /\$\{refs\}/g;
const FENCE = String.fromCharCode(96, 96, 96);
const FENCE_RE = new RegExp('^\\s*' + FENCE);
const TMP_TOKEN_RE = /(?:\/var)?\/tmp\/[^\s"')]+/g;
const TMP_PREFIX_OK = /[\s(=,'"]/;

import { EXIT_OK, EXIT_VIOLATION, EXIT_USAGE } from './_cli.mjs';

function die(msg) {
  process.stderr.write('check-case-conventions: ' + msg + '\n');
  process.exit(EXIT_USAGE);
}

// 参数解析统一走 scripts/_args.mjs#parseArgs（reuse-index gateArgParse 唯一出口，2026-12-04 迁入）。
// 本文件原来那份 parseArgs 已删——族计数只许降（AGENTS.md §5.1）。
const ARG_SPEC = {
  flags: {
    '--json': 'boolean',
    '--self-test': 'boolean',
    '--help': 'boolean',
    '-h': 'boolean',
    '--case': 'string',
    '--refs': 'string'
  }
};

function readArgs(argv) {
  const parsed = parseArgsBase(argv, ARG_SPEC);
  if (parsed.values['--help'] || parsed.values['-h']) {
    process.stdout.write('用法: node scripts/check-case-conventions.mjs [--case <id>] [--refs <dir>] [--json] [--self-test]\n');
    process.exit(EXIT_OK);
  }
  if (!parsed.ok) die(parsed.errors.join('；'));
  if (parsed.positional.length > 0) die('多余参数: ' + parsed.positional.join(' '));
  return {
    caseId: parsed.values['--case'] === undefined ? null : parsed.values['--case'],
    refs: parsed.values['--refs'] === undefined ? null : parsed.values['--refs'],
    json: parsed.values['--json'] === true,
    selfTest: parsed.values['--self-test'] === true
  };
}

function relFromRepo(abs) {
  const r = relative(REPO_ROOT, abs);
  if (!r) return '.';
  if (r === '..' || r.startsWith('..' + sep) || isAbsolute(r)) return abs;
  return r.split(sep).join('/');
}

function readText(abs) {
  try { return readFileSync(abs, 'utf8'); } catch { return null; }
}

function isDir(abs) {
  try { return statSync(abs).isDirectory(); } catch { return false; }
}

// ---------------------------------------------------------------- 路径判定

function classifyPath(token, caseDir, caseId, isOutput, refsRoot) {
  const expanded = String(token).replace(REFS_PH_RE, refsRoot || REFS_PH);
  const abs = isAbsolute(expanded) ? normalize(expanded) : normalize(join(PORT_ROOT, expanded));
  const out = [];

  // 规则 2a：临时目录绝对路径一律违规（gate-matrix 差异 2：实测 1 例按原文不可复现）。
  if (/^(?:\/var)?\/tmp\//.test(abs)) {
    out.push({ rule: 'path-tmp-absolute', detail: '临时目录绝对路径不可复现: ' + token });
    return out;
  }
  // 规则 2b：展开后必须落在 case 目录 / refs / 工具根 / 仓库根之内。
  // REPO_ROOT 计入允许根：s-tier-slice-loop.md 步 3 要求跨模块符号缺失时回退 --root <repo>，
  // 因此 --src/--root 指向仓库根、--entry 用 app 内相对路径是标准用法，不是越界。
  const roots = [caseDir, refsRoot, PORT_ROOT, OUT_ROOT, REPO_ROOT].filter(Boolean);
  const inside = roots.some((r) => abs === r || abs.startsWith(r + sep));
  if (!inside) {
    out.push({ rule: 'path-outside-roots', detail: '落到 ' + relFromRepo(abs) + '，不在 case 目录 / refs / 工具根之下: ' + token });
    return out;
  }
  // 规则 2c：产物必须带本 case id 路径段。
  if (isOutput && caseId && !abs.split(sep).includes(caseId)) {
    out.push({ rule: 'path-not-case-scoped', detail: '产物路径未含 case id 段 ' + caseId + ': ' + token });
  }
  return out;
}

/** case.json argv 里需要当路径看待的 token。 */
function looksLikePath(tok) {
  if (typeof tok !== 'string' || !tok || tok.startsWith('-')) return false;
  if (tok.startsWith(REFS_PH) || isAbsolute(tok)) return true;
  if (tok.includes('/')) return true;
  return /\.(json|mjs|ts|md|ets|kt|js)$/.test(tok);
}

/** 输出型 flag：落点必须 case 隔离。 */
const OUTPUT_FLAGS = new Set(['--out', '--actual', '--report', '--logs']);
const PATH_FLAGS = new Set(['--out', '--golden', '--src', '--actual', '--main', '--report', '--logs', '--manual-extractions']);

function scanCaseJsonPaths(caseDef, caseDir, caseId, refsRoot, add) {
  const seen = new Set();
  const push = (tok, where, isOutput) => {
    const key = where + '|' + tok;
    if (seen.has(key)) return;
    seen.add(key);
    for (const v of classifyPath(tok, caseDir, caseId, isOutput, refsRoot)) {
      add(v.rule, where + ': ' + v.detail, join(caseDir, 'case.json'));
    }
  };
  const stages = Array.isArray(caseDef.stages) ? caseDef.stages : [];
  for (const st of stages) {
    const name = (st && st.name) || 'stage';
    const argv = Array.isArray(st && st.argv) ? st.argv : [];
    for (let i = 0; i < argv.length; i++) {
      const tok = argv[i];
      if (typeof tok === 'string' && PATH_FLAGS.has(tok)) {
        const val = argv[i + 1];
        if (typeof val === 'string' && looksLikePath(val)) {
          push(val, 'stages[' + name + '].argv(' + tok + ')', OUTPUT_FLAGS.has(tok));
        }
      } else if (looksLikePath(tok) && tok.startsWith(REFS_PH)) {
        push(tok, 'stages[' + name + '].argv', false);
      }
    }
    if (st && typeof st.stdoutFile === 'string') push(st.stdoutFile, 'stages[' + name + '].stdoutFile', true);
  }
}

// ---------------------------------------------------------------- README 判定

function fencedBlocks(lines) {
  const blocks = [];
  let open = -1;
  for (let i = 0; i < lines.length; i++) {
    if (FENCE_RE.test(lines[i])) {
      if (open < 0) open = i;
      else { blocks.push({ start: open, end: i, body: lines.slice(open + 1, i).join('\n') }); open = -1; }
    }
  }
  return blocks;
}

const NEGATORS = /不等于|不等同|并非|不代表|不是|不能|未|无|不证明|不算|不保证|非等价/;
const CONDITIONALS = /要拿到|才能|需要|需用|若|如果|假设|另立|假定/;
const EQUIV_ASSERT = /(?:与|跟|和)\s*(?:原\s*Android\s*实现|原实现|上游实现|上游\s*Kotlin\s*实现|真实实现)[^。；;，,]{0,10}(?:完全|100%\s*)?(?:等价|一致)/;

/**
 * 规则 4：诚实性红线。README 只能声明「与本案 stub/替身语义一致」，不得声明「与原 Android 实现等价」。
 * 按行判定；含否定词或条件句的行豁免（28/28 现有 README 属于「**不等于**与原 Android 实现等价」这类否定句）。
 */
function equivalenceClaimLines(lines) {
  const hits = [];
  lines.forEach((line, i) => {
    if (!/等价|等同/.test(line)) return;
    if (!EQUIV_ASSERT.test(line)) return;
    if (NEGATORS.test(line)) return;
    if (CONDITIONALS.test(line)) return;
    hits.push(i + 1);
  });
  return hits;
}

/**
 * 规则 5：出现 fidelity 百分比时必须同时标注「项」与「场景」两个数。
 * 只判带括号数字分解的声明行（「fidelity 100%（13/13 项、11/11 场景）」这类）；
 * 不带括号数字的散文引用（如「fidelity 一列才是等价证据」）不作数字声明，豁免。
 */
function fidelityLabelProblems(lines) {
  const problems = [];
  lines.forEach((line, i) => {
    if (!/fidelity/i.test(line) || !/%/.test(line)) return;
    for (const g of line.matchAll(/[（(]([^（()）]{0,240})[）)]/g)) {
      const body = g[1];
      const pairs = [...body.matchAll(/(\d+)\s*\/\s*(\d+)/g)];
      if (pairs.length < 2) continue;
      const labelAfter = (p) => body.slice(p.index + p[0].length, p.index + p[0].length + 10);
      const itemOk = /^\s*(项|items?)/i.test(labelAfter(pairs[0]));
      const scenOk = /^\s*(场景|scenarios?)/i.test(labelAfter(pairs[1]));
      if (!itemOk || !scenOk) problems.push({ line: i + 1, group: body.trim().slice(0, 80) });
    }
  });
  return problems;
}

// ---------------------------------------------------------------- 复现块命令识别（2026-11-28 修）
/**
 * 「复现块里有没有命令」必须命中**命令位置**，不是看见关键字就算。
 * 命令位置的边界：
 *   1) 行首（允许前导缩进、shell 提示符 `$ ` / `> `、`sudo`/`env`/`timeout N` 前缀、若干 `VAR=value` 赋值前缀）；
 *   2) 同一行内 `;` / `&&` / `||` / `|` 之后的**段首**；
 *   3) 命令 token 之后必须跟空白+参数（裸 token 不算，散文里出现 `node` 不算命令）。
 * 认的命令：node/npm/npx/pnpm/bash/sh/apk2hap，以及变量形态
 *   "$APK2HAP_BIN" / '$APK2HAP_BIN' / $APK2HAP_BIN / ${APK2HAP_BIN} / "${APK2HAP_BIN}"。
 * 反例（不命中）：「用 node 跑一下」（段首是汉字）、`node_modules/...`（token 后接 `_` 而非空白）。
 */
const REPRO_LEAD = '^(?:(?:sudo|env|timeout\\s+\\d+\\S*)\\s+)?(?:[A-Za-z_][A-Za-z0-9_]*=(?:"[^"]*"|\'[^\']*\'|\\$\\{[^}]*\\}|\\S+)\\s+)*(?:';
const REPRO_VAR = '"\\$\\{?APK2HAP_BIN\\}?"|\'\\$\\{?APK2HAP_BIN\\}\'|\\$\\{?APK2HAP_BIN\\}?';
const REPRO_BIN = 'apk2hap|node|npm|npx|pnpm|bash|sh';
const REPRO_SEGMENT_RE = new RegExp(REPRO_LEAD + '(?:' + REPRO_VAR + '|' + REPRO_BIN + '))(?=\\s|$)');

function hasReproCommand(body) {
  for (const rawLine of body.split(/\r?\n/)) {
    const line = rawLine.replace(/^[ \t]*(?:\$|>)[ \t]+/, '');
    for (const segment of line.split(/&&|\|\||;|\|/)) {
      if (REPRO_SEGMENT_RE.test(segment.trim())) return true;
    }
  }
  return false;
}

/** 规则 3 的复现块判定（纯函数，自测直接调）：null = 通过，否则返回违规原因。 */
function reproBlockProblem(text) {
  const lines = text.split(/\r?\n/);
  const blocks = fencedBlocks(lines);
  if (!/^#{1,6}[^\n]*复现/m.test(text)) return '缺含「复现」的小节标题';
  if (!blocks.some((b) => hasReproCommand(b.body))) {
    return '「复现」小节下没有命令代码块（行首/段首须是 node/npm/npx/pnpm/bash/sh/apk2hap 或 "$APK2HAP_BIN" 形态的命令）';
  }
  return null;
}

const REPRO_SELF_TESTS = [
  {
    name: 'apk2hap 直调块应过',
    text: '# 复现\n\n## 复现\n\n```bash\napk2hap case --case cases/x --refs .refs --json\n```\n',
    expect: null,
  },
  {
    name: '只有 prose 没命令应红',
    text: '# 复现\n\n## 复现\n\n```text\n先跑一次门禁，看看结果。\n```\n',
    expect: 'red',
  },
  {
    name: 'node 旧块应过',
    text: '# 复现\n\n## 复现\n\n```bash\nnode scripts/gate-harmony-slice.mjs --case x --json\n```\n',
    expect: null,
  },
  {
    name: '"$APK2HAP_BIN" 变量形态应过',
    text: '# 复现\n\n## 复现\n\n```bash\nAPK2HAP_BIN=apk2hap\n"$APK2HAP_BIN" gen-golden --lang jvm --src a --main b/Main.kt --out c\n```\n',
    expect: null,
  },
  {
    name: '散文里出现 node 不应过',
    text: '# 复现\n\n## 复现\n\n```text\n用 node 跑一下即可，不用改代码。\n```\n',
    expect: 'red',
  },
  {
    name: '段首 ${APK2HAP_BIN} 展开应过',
    text: '# 复现\n\n## 复现\n\n```bash\n${APK2HAP_BIN} adapt-arkts --src a --out b --ets\n```\n',
    expect: null,
  },
];

function runSelfTest() {
  let failed = 0;
  for (const item of REPRO_SELF_TESTS) {
    const problem = reproBlockProblem(item.text);
    const wantRed = item.expect === 'red';
    const gotRed = problem !== null;
    const ok = wantRed === gotRed;
    if (!ok) failed++;
    console.log((ok ? '  ok   ' : '  FAIL ') + item.name + ' => ' + (gotRed ? 'RED' : 'PASS') + (ok ? '' : '（期望 ' + (wantRed ? 'RED' : 'PASS') + '）'));
  }
  const total = REPRO_SELF_TESTS.length;
  console.log('[self-test] readme-repro-block fixtures: ' + (total - failed) + '/' + total + ' ok');
  return failed === 0 ? 0 : 1;
}
function checkReadme(caseDir, caseId, refsRoot, add) {
  const readme = join(caseDir, 'README.md');
  if (!existsSync(readme)) {
    add('readme-missing', '缺 README.md（切片落盘要求见 s-tier-slice-loop.md 步 12）', caseDir);
    return;
  }
  const text = readText(readme) || '';
  const lines = text.split(/\r?\n/);
  const blocks = fencedBlocks(lines);

  // 规则 3：骨架三件套。
  if (!/证据边界/.test(text)) {
    add('readme-evidence-boundary', '缺「证据边界」声明（s-tier-slice-loop.md 步 12：README 必须写明 golden 基于 stub）', readme);
  }
  const reproProblem = reproBlockProblem(text);

  if (reproProblem !== null) add('readme-repro-block', reproProblem, readme);

  if (!/sha256/i.test(text)) add('readme-sha256', '缺 sha256 段（固定产物哈希）', readme);

  // 规则 4：诚实性红线。
  for (const line of equivalenceClaimLines(lines)) {
    add('readme-equivalence-claim', 'L' + line + ' 声明了与原 Android 实现等价；只能声明「与本案 stub/替身语义一致」', readme);
  }

  // 规则 5：fidelity 双数标签。
  for (const p of fidelityLabelProblems(lines)) {
    add('fidelity-count-labels', 'L' + p.line + ' 的 fidelity 数字缺「项/场景」标签（括号内容: ' + p.group + '）', readme);
  }

  // 规则 2：README 里的 /tmp 与命令块里的路径参数。
  lines.forEach((line, i) => {
    for (const m of line.matchAll(TMP_TOKEN_RE)) {
      const before = m.index > 0 ? line[m.index - 1] : '';
      if (before && !TMP_PREFIX_OK.test(before)) continue;
      add('path-tmp-absolute', 'L' + (i + 1) + ' 出现临时目录绝对路径: ' + m[0], readme);
    }
  });
  for (const b of blocks) {
    for (const m of b.body.matchAll(/--(out|golden|actual|src|report|logs|main|manual-extractions)[ \t]+([^\s\\|]+)/g)) {
      const flag = '--' + m[1];
      const val = m[2];
      if (!looksLikePath(val)) continue;
      // /tmp 已在上面按行报过一次，这里不重复计。
      if (/^(?:\/var)?\/tmp\//.test(val)) continue;
      for (const v of classifyPath(val, caseDir, caseId, OUTPUT_FLAGS.has(flag), refsRoot)) {
        add(v.rule, '复现命令块 ' + flag + ' 的 ' + v.detail, readme);
      }
    }
  }
}

// ---------------------------------------------------------------- 主流程

const opts = readArgs(process.argv.slice(2));
if (opts.selfTest) process.exit(runSelfTest());
if (!isDir(CASES_ROOT)) die('cases 根不存在或不是目录: ' + CASES_ROOT);

const refsRoot = opts.refs ? resolve(opts.refs) : DEFAULT_REFS;
const refsWarn = [];
if (!isDir(refsRoot)) {
  if (opts.refs) die('--refs 不是目录: ' + refsRoot);
  refsWarn.push('refs 根不存在，refs 下路径只做字面判定: ' + relFromRepo(refsRoot));
}

const RESERVED = new Set(['README.md', '_shared-stubs']);

function collectCaseIds() {
  if (opts.caseId) {
    const dir = join(CASES_ROOT, opts.caseId);
    if (!isDir(dir)) die('未知 case: ' + opts.caseId + '（' + relFromRepo(dir) + ' 不存在）');
    return [opts.caseId];
  }
  return readdirSync(CASES_ROOT)
    .filter((name) => !RESERVED.has(name) && !name.startsWith('.'))
    .filter((name) => isDir(join(CASES_ROOT, name)))
    .sort();
}

const results = [];
const skipped = [];

for (const dirName of collectCaseIds()) {
  const caseDir = join(CASES_ROOT, dirName);
  const caseJsonPath = join(caseDir, 'case.json');
  const violations = [];
  const warnings = [];
  const add = (rule, detail, at) => violations.push({ rule, detail, path: relFromRepo(at) });
  const warn = (rule, detail, at) => warnings.push({ rule, detail, path: relFromRepo(at) });
  const hasJson = existsSync(caseJsonPath);

  // 非切片 a)：目录内无 case.json。
  if (!hasJson) {
    if (!opts.caseId) { skipped.push({ id: dirName, reason: 'no case.json' }); continue; }
    add('case-json-missing', '目录内无 case.json，不是切片 case', caseDir);
  }

  // 规则 1：case.json 可解析 + schemaVersion + id 与目录名一致。
  let caseDef = null;
  if (hasJson) {
    try {
      caseDef = JSON.parse(readText(caseJsonPath));
      if (!caseDef || typeof caseDef !== 'object') throw new Error('顶层不是对象');
    } catch (e) {
      caseDef = null;
      add('case-json-parse', 'case.json 不是合法 JSON: ' + String((e && e.message) || e).slice(0, 120), caseJsonPath);
    }
  }
  if (caseDef) {
    // 非切片 b)/c)：--case 指定的同样跳过。理由：这些目录是 runner / 基线案例（js-ts、js-ts-yoga、
    // legado），不适用切片 README 骨架与 fidelity 双数口径，用切片规则判它们只会产生假红；
    // gate-harmony-slice 在 --case 与 HARMONY_SLICE_ALL=1 下会把它们传进来，因此过滤必须一致。
    if (NON_SLICE_IDS.has(dirName) || NON_SLICE_IDS.has(caseDef.id)) { skipped.push({ id: dirName, reason: 'documented non-slice case' }); continue; }
    if (caseDef.mode !== 'stages') { skipped.push({ id: dirName, reason: 'mode=' + String(caseDef.mode) }); continue; }
    if (!Object.prototype.hasOwnProperty.call(caseDef, 'schemaVersion')) add('case-schema-version', '缺 schemaVersion 字段', caseJsonPath);
    else if (!Number.isInteger(caseDef.schemaVersion) || caseDef.schemaVersion < 1) add('case-schema-version', 'schemaVersion 不是正整数: ' + JSON.stringify(caseDef.schemaVersion), caseJsonPath);
    if (caseDef.id !== dirName) add('case-id-mismatch', 'case.json id=' + JSON.stringify(caseDef.id) + ' 与目录名 ' + JSON.stringify(dirName) + ' 不一致', caseJsonPath);
    scanCaseJsonPaths(caseDef, caseDir, dirName, refsRoot, add);
    // 规则 6（只 warn）：声明的产物缺失。
    for (const name of ['golden.json', 'actual.json']) {
      if (!existsSync(join(caseDir, name))) warn('artifact-missing', name + ' 缺失（只 warn，不计违规）', join(caseDir, name));
    }
  }

  checkReadme(caseDir, dirName, refsRoot, add);
  results.push({ id: dirName, dir: relFromRepo(caseDir), violations, warnings });
}

const summary = {
  cases: results.length,
  violations: 0,
  warnings: refsWarn.length,
  rules: {},
  skipped: skipped.map((s) => s.id + ': ' + s.reason),
};
for (const c of results) {
  summary.violations += c.violations.length;
  summary.warnings += c.warnings.length;
  for (const v of c.violations) summary.rules[v.rule] = (summary.rules[v.rule] || 0) + 1;
}
const sortedRules = {};
for (const k of Object.keys(summary.rules).sort()) sortedRules[k] = summary.rules[k];
summary.rules = sortedRules;
const ok = summary.violations === 0;

if (opts.json) {
  process.stdout.write(JSON.stringify({ ok, cases: results, summary }, null, 2) + '\n');
} else {
  process.stdout.write('check-case-conventions: cases=' + summary.cases + ' violations=' + summary.violations +
    ' warnings=' + summary.warnings + ' refs=' + relFromRepo(refsRoot) + '\n');
  for (const c of results) {
    if (!c.violations.length && !c.warnings.length) continue;
    process.stdout.write((c.violations.length ? '[FAIL] ' : '[WARN] ') + c.id + '\n');
    for (const v of c.violations) process.stdout.write('  - ' + v.rule + '  ' + v.path + '  ' + v.detail + '\n');
    for (const w of c.warnings) process.stdout.write('  ~ ' + w.rule + '  ' + w.path + '  ' + w.detail + '\n');
  }
  if (skipped.length) process.stdout.write('skipped=' + skipped.length + ' [' + skipped.map((s) => s.id + ': ' + s.reason).join(' | ') + ']\n');
  for (const r of refsWarn) process.stdout.write('~ env  ' + r + '\n');
  if (Object.keys(sortedRules).length) process.stdout.write('by rule: ' + Object.entries(sortedRules).map(([k, v]) => k + '=' + v).join(' ') + '\n');
}

process.exit(ok ? EXIT_OK : EXIT_VIOLATION);
