#!/usr/bin/env node
'use strict';
/**
 * check-no-dup.mjs -- 「替换即删除」重复实现门禁（基线棘轮，默认不接 CI）
 *
 * 用户令（2026-12-03）：「新实现的功能必须把旧功能删除，禁止重复实现相似功能」；
 * 「包括测试和门禁实现」；允许重复的只有「为了与上游逐字对齐而存在」的数据层 / 逻辑层 /
 * 控制层模型部分，且必须能给出上游文件:行 作依据（AGENTS.md §5.1）。
 *
 * 族分五类：
 *   product  实现族（entry/src/main/ets/**）     每族只允许 1 份 canonical
 *   ui       前端结构族（ui/**）                  手拼/同名 struct/孤儿组件
 *   test     case 入口族（cases/**）
 *   gate     门禁实现族（scripts/**、agents/gates/**）
 *   prose    文档与事实记录族（docs/** 与其余说明文本）  同一事实/数字/清单/口径只许一处
 *
 * 判据两层（都写进基线）：
 *   1) 棘轮（默认、硬）：任一族 count 比基线多一个就 exit 1，打印「哪族多了几个、在哪个文件」。
 *      只许降不许升；收紧用 --write-baseline，放宽必须显式 --allow-increase。
 *   2) 目标（--enforce-target 才判红）：redundant = max(0, count - allowedTotal)。
 *      allowedTotal 由「白名单依据」（上游文件:行）决定；写不出依据的实现族 allowedTotal = 1（仅 canonical），
 *      prose 族 allowedTotal = 0。没修完之前这条只报黄。
 *
 * 登记联动：product / ui / test / gate 族 count > 0 时必须在 docs/facts/reuse-index.json 有且只有一条同 id
 * 登记（canonical 指向真实文件），否则 exit 1 ——「检测到同能力第二份却没登记」。
 * 不该合的族不进门禁，放 reuse-index 的 exempt 段并给判据。
 *
 * 组件新增纪律：orphanUiFiles（ui/** 下 0 import 的 .ets）不许单纯新增——新增组件文件而该计数不降，
 * 判 fail。验收看「旧文件消失数」，不看「新增文件数」。
 *
 * 用法：
 *   node scripts/check-no-dup.mjs                 # 人读摘要（棘轮）
 *   node scripts/check-no-dup.mjs --json          # 机读（stdout 只有 JSON）
 *   node scripts/check-no-dup.mjs --details       # 附带每族定义点
 *   node scripts/check-no-dup.mjs --top 10        # prose 重复组显示条数（默认 5）
 *   node scripts/check-no-dup.mjs --enforce-target  # 同时按 allowedTotal 判红（未修完会红，慎用）
 *   node scripts/check-no-dup.mjs --write-baseline  # 收紧基线（只许降；--allow-increase 才允许变松）
 *   node scripts/check-no-dup.mjs --check-cmd-drift  # 自查：真跑每个 grep 族的 cmd，与检测器 count 对比（不一致即 FAIL；
 *                                                    # 豁免要 --allow-drift <族> 且在 reuse-index 写 cmdDriftAllow 理由）
 *   node scripts/check-no-dup.mjs --root <repo> --baseline <file> --index <file>
 *
 * 退出码：0 = 未超基线；1 = 有族上涨 / 未登记 / 新增组件未减孤儿 /（--enforce-target 时）目标未达标；2 = 用法或前置错误。
 */
import fs from 'node:fs';
import { execSync } from 'node:child_process';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, '..');
const BASELINE_DEFAULT = path.join(HERE, 'no-dup-baseline.json');
const INDEX_DEFAULT = 'docs/facts/reuse-index.json';
const PRODUCT_DIR = 'entry/src/main/ets';
const SKIP_DIRS = new Set(['node_modules', '.git', 'build', 'oh_modules', 'out', '.tmp-work', '.refs', 'dist', 'third_party']);
const KEYWORDS = new Set(['if', 'for', 'while', 'switch', 'catch', 'else', 'return', 'function', 'struct', 'class', 'interface', 'enum', 'builder', 'namespace', 'do', 'try', 'new', 'await', 'typeof']);
const FENCE = String.fromCharCode(96, 96, 96);

const RE_DEF_FN = /^\s*(?:export\s+)?(?:default\s+)?(?:async\s+)?function\s+([A-Za-z_$][\w$]*)\s*(?:<[^>]*>)?\s*\([^)]*\)\s*(?::\s*[^;{]+)?\{/;
const RE_DEF_BLOCK = /^\s*(?:@[A-Za-z_$][\w$.]*(?:\([^)]*\))?\s*)*(?:(?:export|default|private|public|protected|static|async|readonly|override|get|set)\s+)*([A-Za-z_$][\w$]*)\s*(?:<[^>]*>)?\s*\([^)]*\)\s*(?::\s*[^=;{]+)?\{\s*$/;
const RE_DEF_ARROW = /^\s*(?:export\s+)?(?:const|let)\s+([A-Za-z_$][\w$]*)\s*(?::\s*[^=]+)?=\s*(?:async\s*)?(?:\([^)]*\)|[A-Za-z_$][\w$]*)\s*(?::\s*[^=]+)?=>/;
const RE_CLASS = /^\s*(?:export\s+)?(?:default\s+)?(?:abstract\s+)?class\s+([A-Za-z_$][\w$]*)/;
const RE_FILE_URL = /'file:\/\/'\s*\+/;
const QUOTES = new Set(["'", '"', String.fromCharCode(96)]);

const PRODUCT_FAMILIES = [
  { id: 'toast', label: 'Toast 私有包装', capability: '弹一条短提示（Toast）', mergeTarget: 'entry/src/main/ets/utils/Toast.ets#toast（唯一出口）', upstream: null, needBody: /showToast/ },
  { id: 'formatSize', label: '字节数格式化', capability: '字节数转人类可读体积（B/KB/MB/GB）', mergeTarget: 'entry/src/main/ets/utils/Format.ets#formatSize', upstream: null },
  { id: 'hexToArgb', label: 'HEX 转 ARGB 解析', capability: '#RGB/#AARRGGBB 转 ARGB 整数', mergeTarget: 'entry/src/main/ets/utils/Color.ets#parseHexColor', upstream: null },
  { id: 'argbToHex', label: 'ARGB 转 HEX/CSS 序列化', capability: 'ARGB 整数转 #AARRGGBB / rgba 串', mergeTarget: 'entry/src/main/ets/utils/Color.ets#argbToHex', upstream: null },
  { id: 'withAlpha', label: '透明合成', capability: '给颜色叠加 alpha', mergeTarget: 'entry/src/main/ets/utils/Color.ets#withAlpha', upstream: null },
  { id: 'fileUrl', label: 'file URI 拼装', capability: '本地路径转 Image 可用的 file URI', mergeTarget: 'entry/src/main/ets/utils/FileUtils.ets#fileUrl', upstream: null },
  { id: 'parentOf', label: '取父目录', capability: '路径转父目录串', mergeTarget: 'entry/src/main/ets/utils/FileUtils.ets#parentOf', upstream: null },
  { id: 'readSettingsRepo', label: 'ReadSettingsRepository 同名双类', capability: '阅读设置读写仓储', mergeTarget: 'entry/src/main/ets/data/repository/ReadSettingsRepository.ets', upstream: 'app/src/main/java/io/legado/app/data/repository/ReadSettingsRepository.kt（上游仅 1 份）', fixedAllowed: 1 }
];

const PRODUCT_NAME_TESTS = {
  toast: function (n) { return /toast/i.test(n); },
  formatSize: function (n) { return /(?:formatSize|formatBytes|formatFileSize|humanSize)/i.test(n); },
  hexToArgb: function (n) { return /^(?:parseHex\w*|hexToArgb|hexToColor|hexToInt|parseColor\w*)$/i.test(n); },
  argbToHex: function (n) { return /^argbTo(?:Hex|Rgba|Css|Str|ColorStr|CssColor)$/i.test(n); },
  withAlpha: function (n) { return /^withAlpha\w*$/i.test(n); },
  parentOf: function (n) { return /^(?:parentOf|dirname|getParentPath|parentPath)$/i.test(n); },
  fileUrl: function (n) { return /^(?:fileUrl|toFileUrl|pathToFileUrl)$/i.test(n); },
  readSettingsRepo: function (n) { return n === 'ReadSettingsRepository'; }
};

// 每个族的可复跑命令（--json --family <id> 打印同样数字）。
// cmdKind=grep：真实 grep，能独立复现 count；cmdKind=script：命名/结构族用 grep 复现不出整数量
// （装饰器、箭头 const、多行签名、注释剔除），以脚本单族输出为准（确定性、与基线同源）。
function cmdTable(id) {
  const G = function (c) { return { cmd: c, kind: 'grep' }; };
  const S = { cmd: 'node scripts/check-no-dup.mjs --json --family ' + id, kind: 'script' };
  const table = {
    caseRunEntry: G('ls cases/*/run.mjs 2>/dev/null | wc -l'),
    caseReplayEntry: G('ls cases/*/replay.ts cases/*/golden-replay.ts 2>/dev/null | wc -l'),
    gateArgParse: G("rg -n '^(export )?(function|const) parseArgs' scripts -g '*.mjs' | wc -l"),
    gateExitCodes: G("rg -l 'const EXIT_[A-Z_]+ =' scripts -g '*.mjs' | wc -l"),
    gateApk2hapResolve: G("rg -l 'APK2HAP_BIN' scripts -g '*.mjs' | wc -l"),
    gateHelpText: G("rg -l -- '--help' scripts -g '*.mjs' | wc -l"),
    gateAnsiStrip: G("rg -l 'u001[bB]|x1[bB]|0x1[bB]' scripts -g '*.mjs' | wc -l"),
    gateRegistryInline: G("rg -c 'grep -c|node -e|awk |sed -n' agents/gates -g '*.json' | awk -F: '{s+=\$2} END{print s+0}'"),
    readSettingsRepo: G("rg -c 'class ReadSettingsRepository' entry/src/main/ets -g '*.ets' | awk -F: '{s+=\$2} END{print s+0}'"),
    uiBackKey: G("rg -l 'Text\\(.\u2039' entry/src/main/ets/ui -g '*.ets' | wc -l"),
    fileUrl: G("rg -n \"'file://' *\\\\+\" entry/src/main/ets -g '*.ets' | wc -l"),
    toast: G("rg -c 'private (showToast|toast)\\(' entry/src/main/ets -g '*.ets' | awk -F: '{s+=\$2} END{print s+0}'")
  };
  const FORCE_SCRIPT = { fileUrl: 1, gateHelpText: 1, gateAnsiStrip: 1 };
  // 2026-12-03 修漂移：uiBackKey 的旧 cmd 会把注释里的 Text('‹') 数进来（人照着数出 3、检测器 0）；
  // toast 的旧 cmd 只认 'private (showToast|toast)'，漏掉 dismissToast 这类改名包装（人 0、检测器 1）。
  // 这里是「cmd 必须能独立复现 count」的修正版，由 --check-cmd-drift 持续守。
  const FIX = {
    uiBackKey: G("rg -n \"Text\\('‹'\\)\" entry/src/main/ets/ui -g '*.ets' | grep -vE ':[0-9]+: *(\\*|//|/\\*)' | wc -l"),
    toast: G("rg -c 'private \\w*[Tt]oast\\w*\\s*\\(' entry/src/main/ets -g '*.ets' | awk -F: '{s+=$2} END{print s+0}'")
  };
  if (FIX[id]) return FIX[id];
  if (FORCE_SCRIPT[id]) return S;
  return table[id] || S;
}

function walk(base, rel, exts, skipDirs, out) {
  let names;
  try { names = fs.readdirSync(rel ? path.join(base, rel) : base); } catch (e) { return out; }
  for (const name of names) {
    const r = rel ? rel + '/' + name : name;
    let st;
    try { st = fs.statSync(path.join(base, r)); } catch (e) { continue; }
    if (st.isDirectory()) { if (!skipDirs.has(name)) walk(base, r, exts, skipDirs, out); continue; }
    for (const ext of exts) { if (name.endsWith(ext)) { out.push(r); break; } }
  }
  return out;
}

function stripComments(src) {
  let code = '';
  let i = 0;
  const n = src.length;
  while (i < n) {
    const c = src[i];
    const d = i + 1 < n ? src[i + 1] : '';
    if (c === '/' && d === '/') { while (i < n && src[i] !== '\n') { code += ' '; i++; } continue; }
    if (c === '/' && d === '*') {
      code += '  '; i += 2;
      while (i < n && !(src[i] === '*' && i + 1 < n && src[i + 1] === '/')) { code += src[i] === '\n' ? '\n' : ' '; i++; }
      if (i < n) { code += '  '; i += 2; }
      continue;
    }
    if (QUOTES.has(c)) {
      const quote = c;
      code += c; i++;
      while (i < n) {
        const ch = src[i];
        if (ch === '\\') { code += ch + (i + 1 < n ? src[i + 1] : ''); i += 2; continue; }
        code += ch; i++;
        if (ch === quote) break;
      }
      continue;
    }
    code += c; i++;
  }
  return code;
}

function defsOf(code) {
  const out = [];
  const lines = code.split('\n');
  for (let k = 0; k < lines.length; k++) {
    const line = lines[k];
    if (!line) continue;
    let m = RE_DEF_FN.exec(line);
    if (m) { if (!KEYWORDS.has(m[1])) out.push({ name: m[1], line: k + 1 }); continue; }
    m = RE_DEF_BLOCK.exec(line);
    if (m) { if (!KEYWORDS.has(m[1])) out.push({ name: m[1], line: k + 1 }); continue; }
    m = RE_DEF_ARROW.exec(line);
    if (m) { if (!KEYWORDS.has(m[1])) out.push({ name: m[1], line: k + 1 }); continue; }
    m = RE_CLASS.exec(line);
    if (m) { if (!KEYWORDS.has(m[1])) out.push({ name: m[1], line: k + 1 }); }
  }
  return out;
}

function productEts(root) { return walk(root, PRODUCT_DIR, ['.ets'], SKIP_DIRS, []); }
function uiEts(root) { return walk(root, PRODUCT_DIR + '/ui', ['.ets'], SKIP_DIRS, []); }

function detectProduct(root, fam) {
  const sites = [];
  for (const file of productEts(root)) {
    let src;
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    const code = stripComments(src);
    const lines = code.split('\n');
    if (fam.id === 'fileUrl') {
      for (let k = 0; k < lines.length; k++) if (RE_FILE_URL.test(lines[k])) sites.push({ file: file, line: k + 1, name: 'file://+' });
      continue;
    }
    for (const d of defsOf(code)) {
      if (!PRODUCT_NAME_TESTS[fam.id](d.name)) continue;
      if (fam.needBody && !fam.needBody.test(lines.slice(d.line, d.line + 15).join('\n'))) continue;
      sites.push({ file: file, line: d.line, name: d.name });
    }
  }
  return { count: sites.length, sites: sites };
}

function detectToastDirect(root) {
  const sites = [];
  for (const file of productEts(root)) {
    let src;
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    const code = stripComments(src);
    const lines = code.split('\n');
    for (let k = 0; k < lines.length; k++) if (/this\.showToast\s*\(/.test(lines[k])) sites.push({ file: file, line: k + 1, name: 'call' });
  }
  return { count: sites.length, sites: sites };
}

function detectUiBackKey(root) {
  const sites = [];
  for (const file of uiEts(root)) {
    let src;
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    const code = stripComments(src);
    const lines = code.split('\n');
    for (let k = 0; k < lines.length; k++) if (/Text\(\s*'.{0,3}'\s*\)/.test(lines[k]) && /[‹<〈]/.test(lines[k])) sites.push({ file: file, line: k + 1, name: 'back-key' });
  }
  return { count: sites.length, sites: sites };
}

function detectUiHandcraftLayout(root) {
  const sites = [];
  for (const file of uiEts(root)) {
    let src;
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    const code = stripComments(src);
    const lines = code.split('\n');
    let hitLine = 0, hitIndent = 0;
    for (let k = 0; k < lines.length; k++) {
      const m = /^( {16,})(?:Row|Column)\s*\(/.exec(lines[k]);
      if (!m) continue;
      hitLine = k + 1; hitIndent = m[1].length;
      break;
    }
    if (hitLine > 0) sites.push({ file: file, line: hitLine, name: 'indent-' + hitIndent });
  }
  return { count: sites.length, sites: sites };
}

function detectUiDupStruct(root) {
  const seen = new Map();
  for (const file of uiEts(root)) {
    let src;
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    const code = stripComments(src);
    const lines = code.split('\n');
    for (let k = 0; k < lines.length; k++) {
      const m = /^\s*(?:export\s+)?(?:default\s+)?struct\s+([A-Za-z_$][\w$]*)/.exec(lines[k]);
      if (!m) continue;
      const arr = seen.get(m[1]);
      const hit = { file: file, line: k + 1, name: m[1] };
      if (arr) arr.push(hit); else seen.set(m[1], [hit]);
    }
  }
  const sites = [];
  let dupNames = 0;
  for (const entry of seen) {
    const files = new Set(entry[1].map(function (s) { return s.file; }));
    if (files.size >= 2) { dupNames++; for (const s of entry[1]) sites.push(s); }
  }
  return { count: dupNames, sites: sites };
}

// specifier 解析：相对路径按 import 者所在目录归一化，并依次试 x.ets / x/index.ets / x/Index.ets / x。
// 覆盖 alias（as）、聚合导出（export * from / export {} from）、动态 import('...') 与双引号写法；
// 目录形式 import（from '../../common'）必须解析到 <dir>/index.ets，否则 index 入口会被误判成孤儿。
function resolveSpec(root, fromFile, spec) {
  if (!spec || spec.charAt(0) !== '.') return null;
  const norm = path.posix.normalize(path.posix.join(path.posix.dirname(fromFile), spec));
  const cands = [norm + '.ets', norm + '/index.ets', norm + '/Index.ets', norm];
  for (const c of cands) {
    try { if (fs.existsSync(path.join(root, c))) return c; } catch (e) { /* ignore */ }
  }
  return null;
}

function detectOrphanUi(root) {
  const files = uiEts(root);
  const imported = new Set();
  const importedPaths = new Set();
  for (const file of productEts(root)) {
    let src;
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    const re = /(?:from\s*|import\s*\(?\s*)['"]([^'"]+)['"]/g;
    let m = re.exec(src);
    while (m !== null) {
      const spec = m[1];
      imported.add(spec.split('/').pop());
      const resolved = resolveSpec(root, file, spec);
      if (resolved) importedPaths.add(resolved);
      m = re.exec(src);
    }
  }
  const sites = [];
  for (const file of files) {
    const base = file.split('/').pop().replace(/\.ets$/, '');
    if (importedPaths.has(file)) continue;
    if (base === 'Index') continue;
    if (imported.has(base) || imported.has('./' + base) || imported.has(base + '.ets')) continue;
    sites.push({ file: file, line: 1, name: 'orphan' });
  }
  return { count: sites.length, sites: sites };
}

function caseDirs(root) {
  const out = [];
  let names = [];
  try { names = fs.readdirSync(path.join(root, 'cases')); } catch (e) { return out; }
  for (const name of names) {
    if (name.indexOf('_') === 0) continue;
    try { if (!fs.statSync(path.join(root, 'cases', name)).isDirectory()) continue; } catch (e) { continue; }
    out.push('cases/' + name);
  }
  return out;
}

function detectCaseFiles(root, fileNames) {
  const sites = [];
  for (const dir of caseDirs(root)) for (const f of fileNames) if (fs.existsSync(path.join(root, dir, f))) sites.push({ file: dir + '/' + f, line: 1, name: f });
  return { count: sites.length, sites: sites };
}

function detectCaseDefs(root, nameRe) {
  const sites = [];
  for (const file of walk(root, 'cases', ['.mjs', '.ts'], SKIP_DIRS, [])) {
    let src;
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    for (const d of defsOf(stripComments(src))) if (nameRe.test(d.name)) sites.push({ file: file, line: d.line, name: d.name });
  }
  return { count: sites.length, sites: sites };
}

function detectCaseGoldenBlock(root) {
  const sites = [];
  for (const dir of caseDirs(root)) {
    const f = dir + '/run.mjs';
    if (!fs.existsSync(path.join(root, f))) continue;
    const src = fs.readFileSync(path.join(root, f), 'utf8');
    if (!/golden/.test(src) || !/drift|verdict|pass/.test(src)) continue;
    const lines = src.split('\n');
    let line = 1;
    for (let k = 0; k < lines.length; k++) if (/function .*golden|const golden|readGolden/.test(lines[k])) { line = k + 1; break; }
    sites.push({ file: f, line: line, name: 'golden-block' });
  }
  return { count: sites.length, sites: sites };
}

function scriptFiles(root) { return walk(root, 'scripts', ['.mjs'], SKIP_DIRS, []); }

function detectScriptDefs(root, nameRe) {
  const sites = [];
  for (const file of scriptFiles(root)) {
    let src;
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    for (const d of defsOf(stripComments(src))) if (nameRe.test(d.name)) sites.push({ file: file, line: d.line, name: d.name });
  }
  return { count: sites.length, sites: sites };
}

// gateHelpText 的正确定义（2026-12-03 修订，Lead 裁定）：只测「帮助文本渲染实现」——
// ① 渲染函数（helpText/usageText/printHelp）；② 列出 >=2 条命令的多行帮助块。
// 单个 --flag 字面量是参数名，不是第二套实现，不算（旧定义按 /--help/ 计文件，把 flag 名也数进去了）。
function detectHelpTextBlocks(root) {
  const sites = [];
  for (const file of scriptFiles(root)) {
    let src = '';
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    const lines = src.split('\n');
    let hit = null;
    for (let k = 0; k < lines.length; k++) {
      if (/^\s*(export\s+)?function\s+(helpText|usageText|printHelp)\s*\(/.test(lines[k])) { hit = k + 1; break; }
    }
    if (hit === null) {
      let run = 0;
      let start = 0;
      for (let k = 0; k < lines.length; k++) {
        const isUsageLine = /^\s*['"]?\s*--[a-z][a-z0-9-]*/.test(lines[k]) && /['"]/.test(lines[k]);
        if (isUsageLine) { run++; if (run === 1) start = k; } else { run = 0; }
        if (run >= 2) { hit = start + 1; break; }
      }
    }
    if (hit !== null) sites.push({ file: file, line: hit, name: 'help-block' });
  }
  return { count: sites.length, sites: sites };
}

function detectScriptMarkers(root, markerRe, needRe) {
  const sites = [];
  for (const file of scriptFiles(root)) {
    let src;
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    if (needRe && !needRe.test(src)) continue;
    const lines = src.split('\n');
    for (let k = 0; k < lines.length; k++) if (markerRe.test(lines[k])) { sites.push({ file: file, line: k + 1, name: 'marker' }); break; }
  }
  return { count: sites.length, sites: sites };
}

function detectGateRegistryInline(root) {
  const sites = [];
  const dir = 'agents/gates';
  let names = [];
  try { names = fs.readdirSync(path.join(root, dir)); } catch (e) { return { count: 0, sites: [] }; }
  const inline = /grep\s+-c|node\s+-e|awk\s|sed\s+-n|python3\s+-c/;
  for (const name of names) {
    if (!name.endsWith('.json')) continue;
    let src;
    try { src = fs.readFileSync(path.join(root, dir, name), 'utf8'); } catch (e) { continue; }
    const lines = src.split('\n');
    for (let k = 0; k < lines.length; k++) if (inline.test(lines[k]) && /"run"/.test(lines[k])) sites.push({ file: dir + '/' + name, line: k + 1, name: 'inline-judgement' });
  }
  return { count: sites.length, sites: sites };
}

function proseFiles(root, group) {
  const out = [];
  if (group === 'docs') {
    for (const f of walk(root, 'docs', ['.md'], SKIP_DIRS, [])) if (f.indexOf('docs/facts/') !== 0) out.push(f);
    return out;
  }
  let rootNames = [];
  try { rootNames = fs.readdirSync(root); } catch (e) { rootNames = []; }
  for (const n of rootNames) if (n.endsWith('.md')) out.push(n);
  for (const f of walk(root, 'cases', ['.md'], SKIP_DIRS, [])) { if (/^cases\/_shared-stubs\//.test(f)) continue; if (/README\.md$|PORTING\.md$/.test(f)) out.push(f); }
  for (const f of walk(root, PRODUCT_DIR, ['.md'], SKIP_DIRS, [])) if (/PORTING\.md$/.test(f)) out.push(f);
  for (const f of walk(root, '.github', ['.md'], SKIP_DIRS, [])) out.push(f);
  for (const f of walk(root, '.tmp-work/briefs', ['.md'], SKIP_DIRS, [])) out.push(f);
  return out;
}

function normLine(text) { return text.replace(/\s+/g, ' ').trim(); }

function trivialLine(t) {
  if (/^[|\-:=\s]+$/.test(t)) return true;
  if (/^\|[\s|:-]+\|$/.test(t)) return true;
  if (t.indexOf(FENCE) === 0) return true;
  if (/^[\d\s.,%()（）]+$/.test(t)) return true;
  return false;
}

function pushKey(map, key, file, line) {
  const arr = map.get(key);
  if (arr) arr.push({ file: file, line: line }); else map.set(key, [{ file: file, line: line }]);
}

function fingerprint(root, group, mode) {
  const files = proseFiles(root, group);
  const perKey = new Map();
  for (const file of files) {
    let src;
    try { src = fs.readFileSync(path.join(root, file), 'utf8'); } catch (e) { continue; }
    const norm = src.split('\n').map(function (t, k) { return { k: k + 1, t: normLine(t) }; });
    if (mode === 'line') {
      for (const item of norm) {
        if (item.t.length < 60 || trivialLine(item.t)) continue;
        pushKey(perKey, item.t, file, item.k);
      }
    } else {
      for (let k = 0; k + 2 < norm.length; k++) {
        const a = norm[k], b = norm[k + 1], c = norm[k + 2];
        if (a.t.length < 20 || b.t.length < 20 || c.t.length < 20) continue;
        if (a.t.length < 60 && b.t.length < 60 && c.t.length < 60) continue;
        if (trivialLine(a.t) || trivialLine(b.t) || trivialLine(c.t)) continue;
        pushKey(perKey, a.t + '\u0001' + b.t + '\u0001' + c.t, file, a.k);
      }
    }
  }
  const groups = [];
  for (const entry of perKey) {
    if (entry[1].length < 2) continue;
    groups.push({ text: entry[0].split('\u0001')[0].slice(0, 120), sites: entry[1] });
  }
  groups.sort(function (x, y) { return y.sites.length - x.sites.length; });
  let hits = 0;
  for (const g of groups) hits += g.sites.length - 1;
  return { count: groups.length, hits: hits, groups: groups, files: files.length };
}

// mergeTarget 的单一事实源是 docs/facts/reuse-index.json 的 canonical（族登记时就声明了唯一出口）。
// 族定义里的 mergeTarget 字面值只是「未登记族」的兜底：登记过的一律被 canonical 覆盖，
// 且只有 canonical 指向的文件真实存在才算落地（mergeTargetExists）。
function canonicalMap(root, indexPath) {
  const map = Object.create(null);
  let idx = null;
  try { idx = JSON.parse(fs.readFileSync(path.isAbsolute(indexPath) ? indexPath : path.join(root, indexPath), 'utf8')); } catch (e) { return map; }
  const fams = (idx && idx.families) || [];
  for (const f of fams) {
    if (!f || !f.id || !f.canonical) continue;
    const file = String(f.canonical).split('#')[0];
    let exists = false;
    try { exists = fs.existsSync(path.join(root, file)); } catch (e) { exists = false; }
    // 符号级披露：路径存在但 # 后的符号不在文件里，是最隐蔽的一类漂移（只披露、不判红）。
    let symbolExists = null;
    const hashAt = String(f.canonical).indexOf('#');
    if (exists && hashAt >= 0) {
      const sym = String(f.canonical).slice(hashAt + 1);
      const last = sym.split('.').pop();
      try {
        const body = fs.readFileSync(path.join(root, file), 'utf8');
        symbolExists = new RegExp('(^|[^A-Za-z0-9_])' + last + '([^A-Za-z0-9_]|$)').test(body);
      } catch (e) { symbolExists = null; }
    }
    map[f.id] = { canonical: f.canonical, exists: exists, symbolExists: symbolExists, allowedTotal: (typeof f.allowedTotal === 'number' ? f.allowedTotal : null), allowedList: (Array.isArray(f.allowedList) ? f.allowedList.slice() : null) };
  }
  return map;
}

function buildFamilies(root, indexPath) {
  const fams = [];
  for (const f of PRODUCT_FAMILIES) {
    fams.push({ id: f.id, kind: 'product', label: f.label, capability: f.capability, mergeTarget: f.mergeTarget, upstream: f.upstream, unit: 'sites', expectedTotal: f.fixedAllowed != null ? f.fixedAllowed : 1, measure: function () { return detectProduct(root, f); } });
  }
  fams.push({ id: 'toastDirect', kind: 'product', label: 'Toast 包装调用点', capability: '弹一条短提示（Toast）：调用点也应走唯一出口', mergeTarget: 'entry/src/main/ets/ui/common/AppToast.ets#toast（唯一出口）', upstream: null, unit: 'sites', expectedTotal: 0, measure: function () { return detectToastDirect(root); } });
  fams.push({ id: 'uiBackKey', kind: 'ui', label: '手拼返回键', capability: '返回：用 Navigation 的返回或系统标题栏', mergeTarget: 'ui/common（唯一出口）', upstream: null, unit: 'sites', expectedTotal: 0, measure: function () { return detectUiBackKey(root); } });
  fams.push({ id: 'uiHandcraftLayout', kind: 'ui', label: 'Row/Column 手拼嵌套 4 层以上', capability: '版式：套 ui-baseline 模板容器', mergeTarget: 'ui/common 布局模板', upstream: null, unit: 'files', expectedTotal: 1, measure: function () { return detectUiHandcraftLayout(root); } });
  fams.push({ id: 'uiDupStruct', kind: 'ui', label: '同名 struct 跨文件', capability: '组件：一个组件只许一个定义', mergeTarget: 'ui/common/index.ets 单文件导出', upstream: null, unit: 'sites', expectedTotal: 1, measure: function () { return detectUiDupStruct(root); } });
  fams.push({ id: 'orphanUiFiles', kind: 'ui', label: 'ui 下 0 import 的组件文件', capability: '死代码：新增组件必须顺带退掉一个孤儿', mergeTarget: '收敛到 ui/common 唯一出口', upstream: null, unit: 'files', expectedTotal: 0, measure: function () { return detectOrphanUi(root); } });

  fams.push({ id: 'caseRunEntry', kind: 'test', label: 'case 私有 run.mjs', capability: '跑一个 case 的 golden/actual 对拍并输出信封', mergeTarget: 'cases/_shared/runner.mjs', upstream: null, unit: 'files', expectedTotal: 1, measure: function () { return detectCaseFiles(root, ['run.mjs']); } });
  fams.push({ id: 'caseReplayEntry', kind: 'test', label: 'case 私有 replay 入口', capability: '把产品 .ets 复制成 .ts 在 Node 里重放', mergeTarget: 'cases/_shared/replay-harness.ts', upstream: null, unit: 'files', expectedTotal: 1, measure: function () { return detectCaseFiles(root, ['replay.ts', 'golden-replay.ts']); } });
  fams.push({ id: 'caseAssertHelper', kind: 'test', label: 'case 私有断言助手', capability: 'item()/expect() 的断言与打印', mergeTarget: 'cases/_shared/assert.mjs', upstream: null, unit: 'sites', expectedTotal: 1, measure: function () { return detectCaseDefs(root, /^(?:item|expect|assert|expectEq|assertEq|expectEqual|expectThrows|checks)$/); } });
  fams.push({ id: 'caseGoldenBlock', kind: 'test', label: 'case 私有 golden 读取+比对块', capability: '读 golden、比对、出 verdict', mergeTarget: 'cases/_shared/runner.mjs#golden', upstream: null, unit: 'files', expectedTotal: 1, measure: function () { return detectCaseGoldenBlock(root); } });

  fams.push({ id: 'gateArgParse', kind: 'gate', label: '参数解析样板', capability: '--json/--help/--root 解析', mergeTarget: 'scripts/_args.mjs#parseArgs（unknown 策略开关）', upstream: null, unit: 'sites', expectedTotal: 1, measure: function () { return detectScriptDefs(root, /^parseArgs$/); } });
  fams.push({ id: 'gateExitCodes', kind: 'gate', label: 'EXIT 常量三件套', capability: '0/1/2 退出码语义', mergeTarget: 'scripts/_exit.mjs', upstream: null, unit: 'files', expectedTotal: 1, measure: function () { return detectScriptMarkers(root, /const\s+EXIT_[A-Z_]+\s*=/, null); } });
  fams.push({ id: 'gateApk2hapResolve', kind: 'gate', label: 'apk2hap 可执行文件解析', capability: 'APK2HAP_BIN 到 ~/.local/bin 到 PATH', mergeTarget: 'scripts/_cli.mjs#resolveApk2hap', upstream: null, unit: 'files', expectedTotal: 1, measure: function () { return detectScriptMarkers(root, /APK2HAP_BIN/, null); } });
  // 探测口径（2026-12-15 #402 收紧，只降不升）：族能力是「机读输出 {pass, verdict}」，故判「源文件同时出现 pass 字段与 verdict 字段」，
  // 不再用 /verdict/ + /JSON\.stringify/ 的粗口径 —— 旧口径把 6 个假阳算进来（内部变量名 verdict / 文件名撞词 / Fact 记录字段 / 族定义文本）。
  fams.push({ id: 'gateJsonEnvelope', kind: 'gate', label: 'JSON 信封与 pass/verdict', capability: '机读输出 {pass, verdict} 与 exit code', mergeTarget: 'scripts/_report.mjs', upstream: null, unit: 'files', expectedTotal: 1, measure: function () { return detectScriptMarkers(root, /verdict\s*:/, /pass\s*:/); } });
  fams.push({ id: 'gateHelpText', kind: 'gate', label: '帮助文本渲染实现', capability: '帮助文本只许一份（_cli.helpText 从调用方头部注释渲染）；flag 名是参数名，不是第二套实现', mergeTarget: 'scripts/_cli.mjs#helpText', upstream: null, unit: 'files', expectedTotal: 1, measure: function () { return detectHelpTextBlocks(root); } });
  fams.push({ id: 'gateBaselineRatchet', kind: 'gate', label: '基线棘轮读写', capability: '--write-baseline / --allow-increase / 只许降', mergeTarget: 'scripts/_baseline.mjs', upstream: null, unit: 'files', expectedTotal: 1, measure: function () { return detectScriptMarkers(root, /--write-baseline|allowIncrease/, /baseline/i); } });
  fams.push({ id: 'gateAnsiStrip', kind: 'gate', label: 'ANSI 剥色', capability: '去掉终端着色再解析', mergeTarget: 'scripts/_text.mjs#stripAnsi', upstream: null, unit: 'sites', expectedTotal: 1, measure: function () { return detectScriptMarkers(root, /\\u001[bB]|\\x1[bB]|\\033|0x1[bB]/, null); } });
  fams.push({ id: 'gateRegistryInline', kind: 'gate', label: 'gate json 内联判据', capability: '判据只许在脚本里，不许多写一份进 gate json', mergeTarget: 'gate json 只准调脚本', upstream: null, unit: 'sites', expectedTotal: 0, measure: function () { return detectGateRegistryInline(root); } });
  fams.push({ id: 'docsDupLine', kind: 'prose', label: 'docs 重复行（去空白 60 字符以上）', capability: '同一事实/数字/清单/口径只许一处并引用', mergeTarget: '单源 + 指针（docs/facts/ 快照豁免）', upstream: null, unit: 'clusters', expectedTotal: 0, measure: function () { return fingerprint(root, 'docs', 'line'); } });
  fams.push({ id: 'docsDupBlock', kind: 'prose', label: 'docs 重复段（连续 3 行）', capability: '整段誊写即重复', mergeTarget: '单源 + 指针（docs/facts/ 快照豁免）', upstream: null, unit: 'clusters', expectedTotal: 0, measure: function () { return fingerprint(root, 'docs', 'block'); } });
  fams.push({ id: 'textDupLine', kind: 'prose', label: '说明文本重复行（PORTING/case README/.github/briefs）', capability: '同一说明只许一处并引用', mergeTarget: '单源 + 指针', upstream: null, unit: 'clusters', expectedTotal: 0, measure: function () { return fingerprint(root, 'text', 'line'); } });
  fams.push({ id: 'textDupBlock', kind: 'prose', label: '说明文本重复段（连续 3 行）', capability: '整段誊写即重复', mergeTarget: '单源 + 指针', upstream: null, unit: 'clusters', expectedTotal: 0, measure: function () { return fingerprint(root, 'text', 'block'); } });

  const canon = canonicalMap(root, indexPath);
  for (const f of fams) {
    // mergeTargetExists=false（canonical 尚未落盘）是 migrating 族的正常态，只作事实披露，
    // 绝不参与 violations / 升降判断（见 docs/facts/reuse-index.json 的 mergeTargetExistsNote）。
    if (canon[f.id]) {
      f.mergeTarget = canon[f.id].canonical;
      f.mergeTargetExists = canon[f.id].exists;
      f.mergeTargetSymbolExists = canon[f.id].symbolExists;
      // allowed 的唯一来源：reuse-index 该族的 allowedTotal + allowedList（带理由的合法保留清单）。
      // allowedList 里每一个文件必须仍是「当前实测的孤儿」，否则门禁判 stale-allowed（防止 allowed 变永久豁免）。
      if (canon[f.id].allowedTotal != null) f.expectedTotal = canon[f.id].allowedTotal;
      if (canon[f.id].allowedList) f.allowedList = canon[f.id].allowedList;
    }
  }
  return fams;
}

function loadJson(file) { try { return JSON.parse(fs.readFileSync(file, 'utf8')); } catch (e) { return null; } }

function sortSites(sites) { return sites.slice().sort(function (a, b) { return a.file < b.file ? -1 : a.file > b.file ? 1 : a.line - b.line; }); }

function perFileCounts(sites) {
  const map = {};
  for (const s of sites) map[s.file] = (map[s.file] || 0) + 1;
  const out = {};
  for (const k of Object.keys(map).sort()) out[k] = map[k];
  return out;
}

function parseArgs(argv) {
  const out = { root: REPO_ROOT, baseline: BASELINE_DEFAULT, index: INDEX_DEFAULT, json: false, details: false, writeBaseline: false, allowIncrease: false, enforceTarget: false, family: null, top: 5, help: false, checkCmdDrift: false, allowDrift: [] };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--root') out.root = path.resolve(argv[++i]);
    else if (a === '--baseline') out.baseline = path.resolve(argv[++i]);
    else if (a === '--index') out.index = argv[++i];
    else if (a === '--json') out.json = true;
    else if (a === '--details') out.details = true;
    else if (a === '--write-baseline') out.writeBaseline = true;
    else if (a === '--allow-increase') out.allowIncrease = true;
    else if (a === '--enforce-target') out.enforceTarget = true;
    else if (a === '--check-cmd-drift') out.checkCmdDrift = true;
    else if (a === '--allow-drift') out.allowDrift.push(argv[++i]);
    else if (a === '--top') out.top = Math.max(1, parseInt(argv[++i], 10) || 5);
    else if (a === '--family') out.family = argv[++i];
    else if (a === '-h' || a === '--help') out.help = true;
    else { process.stderr.write('未知参数：' + a + '\n用 --help 看用法。\n'); process.exit(2); }
  }
  return out;
}

import { helpText } from './_cli.mjs';

function indexEntries(root, indexRel) {
  const data = loadJson(path.join(root, indexRel));
  if (!data || !Array.isArray(data.families)) return null;
  const map = new Map();
  for (const f of data.families) if (f && f.id) map.set(f.id, f);
  return map;
}

function canonicalExists(root, canonical) {
  if (!canonical) return false;
  return fs.existsSync(path.join(root, String(canonical).split('#')[0].trim()));
}

function pad(s, n) { let out = s; while (out.length < n) out += ' '; return out; }

function addedSites(r, oldEntry) {
  const prev = (oldEntry && oldEntry.files) ? oldEntry.files : {};
  const counted = perFileCounts(r.sites);
  const added = [];
  for (const file of Object.keys(counted)) {
    const before = prev[file] || 0;
    const after = counted[file];
    if (after <= before) continue;
    const pool = r.sites.filter(function (s) { return s.file === file; });
    for (const s of pool.slice(pool.length - (after - before))) added.push(s.file + ':' + s.line);
  }
  return added.length > 0 ? added : ['（同文件新增，无法定位到行）'];
}

// cmd 漂移自查：cmd 是人写的文本、检测器是代码；两者能独立漂移就一定会在下次重构时漂。
// 规则：cmdKind=grep 的族必须真跑 cmd 并与检测器 count 相等；要豁免必须 --allow-drift <族> 且在
// reuse-index 该族写 cmdDriftAllow 说明理由（无理由直接 exit 2）。
function runCmdDrift(results, idx, args) {
  const wantAllow = {};
  for (const a of (args.allowDrift || [])) wantAllow[a] = true;
  const rows = [], drift = [], exempted = [], skipped = [];
  for (const r of results) {
    if (!r.cmd || r.cmdKind !== 'grep') { if (r.cmd) skipped.push({ id: r.id, cmdKind: r.cmdKind }); continue; }
    let out = '', err = null;
    try { out = execSync(r.cmd, { cwd: args.root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'], maxBuffer: 1 << 24 }).trim(); }
    catch (e) { err = String(e.message || '').split('\n')[0]; }
    const m = err ? null : /^[0-9]+$/.exec(out);
    const measured = m ? Number(m[0]) : null;
    const ok = measured === r.count;
    const row = { id: r.id, detector: r.count, cmdCount: measured, ok: ok, cmd: r.cmd };
    if (err) row.error = err;
    if (!ok) {
      const e = idx ? idx.get(r.id) : null;
      const reason = e ? e.cmdDriftAllow : null;
      if (wantAllow[r.id] && reason) { row.exempted = true; row.reason = reason; exempted.push(row); }
      else if (wantAllow[r.id]) {
        process.stderr.write('--allow-drift ' + r.id + ' 缺理由：请在 docs/facts/reuse-index.json 该族写 cmdDriftAllow 说明为什么可以不一致。\n');
        return 2;
      } else drift.push(row);
    }
    rows.push(row);
  }
  const pass = drift.length === 0;
  if (args.json) {
    process.stdout.write(JSON.stringify({ pass: pass, checked: rows.length, drift: drift, exempted: exempted, skipped: skipped, rows: rows }, null, 2) + '\n');
  } else {
    process.stdout.write('cmd 漂移自查：检查 ' + rows.length + ' 族（grep-kind），漂移 ' + drift.length + '，豁免 ' + exempted.length + '，跳过 ' + skipped.length + '\n');
    for (const row of drift) process.stdout.write('  DRIFT ' + pad(row.id, 20) + '检测器 ' + row.detector + ' / cmd ' + String(row.cmdCount) + '\n    cmd: ' + row.cmd + '\n');
    for (const row of exempted) process.stdout.write('  豁免  ' + pad(row.id, 20) + String(row.reason) + '\n');
    for (const s of skipped) process.stdout.write('  跳过  ' + pad(s.id, 20) + 'cmdKind=' + s.cmdKind + '\n');
    process.stdout.write('结果: ' + (pass ? 'PASS（cmd 与检测器一致）' : 'FAIL（cmd 与检测器不一致）') + '\n');
  }
  return pass ? 0 : 1;
}

function main(argv) {
  const args = parseArgs(argv);
  if (args.help) { process.stdout.write(helpText(import.meta.url) + '\n'); return 0; }

  if (args.checkCmdDrift) {
    const probe = [];
    for (const fam of buildFamilies(args.root, args.index)) {
      if (args.family && fam.id !== args.family) continue;
      const rr = fam.measure();
      const c = cmdTable(fam.id);
      probe.push({ id: fam.id, count: rr.count, cmd: c.cmd, cmdKind: c.kind });
    }
    return runCmdDrift(probe, indexEntries(args.root, args.index), args);
  }

  const results = [];
  for (const fam of buildFamilies(args.root, args.index)) {
    if (args.family && fam.id !== args.family) continue;
    const r = fam.measure();
    const c = cmdTable(fam.id);
    results.push({ id: fam.id, kind: fam.kind, label: fam.label, capability: fam.capability, mergeTarget: fam.mergeTarget, mergeTargetExists: fam.mergeTargetExists !== false, mergeTargetSymbolExists: fam.mergeTargetSymbolExists === undefined ? null : fam.mergeTargetSymbolExists, allowedList: fam.allowedList || null, upstream: fam.upstream, unit: fam.unit, expectedTotal: fam.expectedTotal, count: r.count, hits: r.hits == null ? null : r.hits, cmd: c.cmd, cmdKind: c.kind, cmdMissing: !c.cmd, sites: sortSites(r.sites || []), groups: r.groups || [] });
  }
  if (results.length === 0) { process.stderr.write('--family 没匹配到任何族：' + args.family + '\n'); return 2; }

  const idx = indexEntries(args.root, args.index);

  if (args.writeBaseline) {
    const prev = loadJson(args.baseline);
    if (prev && prev.families && !args.allowIncrease) {
      const rises = [];
      for (const r of results) {
        const old = prev.families[r.id];
        if (old && r.count > old.count) rises.push('  ' + r.id + ' ' + old.count + ' -> ' + r.count);
      }
      if (rises.length > 0) {
        process.stderr.write('拒绝写入：以下族比基线变松（改基线等于放行）。先删重复，或显式 --allow-increase。\n' + rises.join('\n') + '\n');
        return 2;
      }
    }
    // 单族写入模式：以现有基线为底，只覆盖本次扫到的族（全量写入才重建整份基线）。
    const single = !!(args.family && prev && prev.families);
    const out = single
      ? { schema: prev.schema == null ? 1 : prev.schema, contract: prev.contract, written_at: new Date().toISOString(), note: prev.note, families: Object.assign({}, prev.families) }
      : { schema: 1, contract: 'AGENTS.md §5.1 替换即删除；判据见 scripts/check-no-dup.mjs 头部', written_at: new Date().toISOString(), note: 'count=当前实测定义点/副本数（棘轮上限，只许降）；allowedTotal=允许并存数（无上游依据的实现族=1 即仅 canonical，prose=0）；redundant=max(0,count-allowedTotal)', families: {} };
    for (const r of results) {
      const e = { kind: r.kind, unit: r.unit, count: r.count, hits: r.hits, allowedTotal: r.expectedTotal, whitelistBasis: r.upstream, mergeTarget: r.mergeTarget, mergeTargetExists: r.mergeTargetExists, allowedList: r.allowedList || null, cmd: r.cmd, cmdKind: r.cmdKind, cmdMissing: r.cmdMissing };
      if (r.kind === 'prose') e.topGroups = r.groups.slice(0, 10).map(function (g) { return { text: g.text, n: g.sites.length, at: g.sites.slice(0, 3).map(function (s) { return s.file + ':' + s.line; }) }; });
      else e.files = perFileCounts(r.sites);
      out.families[r.id] = e;
    }
    fs.writeFileSync(args.baseline, JSON.stringify(out, null, 2) + '\n');
    process.stdout.write('已写基线：' + path.relative(process.cwd(), args.baseline) + '（' + results.length + ' 族）\n');
    for (const r of results) process.stdout.write('  ' + pad(r.id, 20) + r.count + '（allowed ' + r.expectedTotal + '）\n');
    return 0;
  }

  const base = loadJson(args.baseline);
  if (!base || !base.families) {
    process.stderr.write('没有基线：' + args.baseline + '\n首次使用先跑 node scripts/check-no-dup.mjs --write-baseline（基线要跟着删除动作一起收紧）。\n');
    return 2;
  }

  const violations = [];
  const pending = [];
  for (const r of results) {
    const old = base.families[r.id];
    r.baselineCount = old ? old.count : 0;
    r.delta = r.count - r.baselineCount;
    r.redundant = Math.max(0, r.count - r.expectedTotal);
    r.hitsBase = old && old.hits != null ? old.hits : null;
    if (r.hits != null && r.hitsBase != null && r.hits > r.hitsBase) violations.push({ id: r.id, kind: r.kind, reason: 'hits-increase', base: r.hitsBase, count: r.hits, delta: r.hits - r.hitsBase });
    if (r.delta > 0 && r.cmdMissing) { r.recordOnly = true; }
    else if (r.delta > 0) violations.push({ id: r.id, kind: r.kind, reason: 'increase', base: r.baselineCount, count: r.count, delta: r.delta, added: addedSites(r, old) });
    if (r.redundant > 0) pending.push(r);
  }

  // allowedList 锁死判据：清单里的文件必须仍存在且仍无 import；一旦被接线或删除就红，逼着把 allowed 同步下调。
  for (const r of results) {
    if (!r.allowedList || r.allowedList.length === 0) continue;
    const live = new Set((r.sites || []).map(function (s) { return s.file; }));
    const stale = r.allowedList.filter(function (p) { return !live.has(p); });
    if (stale.length > 0) {
      violations.push({ id: r.id, kind: r.kind, reason: 'stale-allowed', files: stale, hint: '这些文件已接线或已删除；请从 docs/facts/reuse-index.json 该族的 allowedList 移除，并把 allowedTotal 下调到当前孤儿数后重跑 --write-baseline（allowed 不是永久豁免）' });
    }
  }

  const unregistered = [];
  for (const r of results) {
    if (r.kind === 'prose' || r.count <= 0) continue;
    const e = idx ? idx.get(r.id) : null;
    if (!e) { unregistered.push(r.id + '（reuse-index 无登记）'); continue; }
    if (e.status === 'canonical' && !canonicalExists(args.root, e.canonical)) unregistered.push(r.id + '（canonical 不存在：' + e.canonical + '）');
    if (!e.canonical) unregistered.push(r.id + '（缺 canonical）');
  }
  if (unregistered.length > 0) violations.push({ id: 'reuse-index', reason: 'unregistered', detail: unregistered });

  const orphanFamily = results.filter(function (r) { return r.id === 'orphanUiFiles'; })[0];
  if (orphanFamily && orphanFamily.delta === 0) {
    const prevFiles = (base.families.orphanUiFiles && base.families.orphanUiFiles.files) ? base.families.orphanUiFiles.files : null;
    if (prevFiles) {
      const fresh = Object.keys(perFileCounts(orphanFamily.sites)).filter(function (f) { return !prevFiles[f]; });
      if (fresh.length > 0 && orphanFamily.count >= orphanFamily.baselineCount) {
        violations.push({ id: 'orphanUiFiles', reason: 'new-component-without-reduction', added: fresh.slice(0, 8) });
      }
    }
  }

  const targetViolations = args.enforceTarget ? pending.map(function (r) { return { id: r.id, kind: r.kind, reason: 'target', count: r.count, allowed: r.expectedTotal, redundant: r.redundant }; }) : [];
  const all = violations.concat(targetViolations);
  const pass = all.length === 0;

  if (args.json) {
    process.stdout.write(JSON.stringify({
      pass: pass, gate: 'no-dup', baseline: path.relative(args.root, args.baseline), families: results.length,
      rows: results.map(function (r) { return { id: r.id, kind: r.kind, count: r.count, baseline: r.baselineCount, delta: r.delta, mergeTargetExists: r.mergeTargetExists, mergeTargetSymbolExists: r.mergeTargetSymbolExists, cmd: r.cmd, cmdKind: r.cmdKind, allowedList: r.allowedList || null, allowedTotal: r.expectedTotal, redundant: r.redundant, unit: r.unit, mergeTarget: r.mergeTarget, upstream: r.upstream }; }),
      violations: all, pendingTarget: pending.map(function (r) { return r.id; }),
      topGroups: results.filter(function (r) { return r.kind === 'prose'; }).map(function (r) { return { id: r.id, count: r.count, top: r.groups.slice(0, args.top).map(function (g) { return { text: g.text, n: g.sites.length, at: g.sites.slice(0, 3).map(function (s) { return s.file + ':' + s.line; }) }; }) }; })
    }, null, 2) + '\n');
    return pass ? 0 : 1;
  }

  const pools = { product: 0, ui: 0, test: 0, gate: 0, prose: 0 };
  for (const r of results) pools[r.kind]++;
  const lines = [];
  lines.push('重复实现门禁（替换即删除 · 基线棘轮，只许降不许升）');
  lines.push('族：' + results.length + '（product ' + pools.product + ' / ui ' + pools.ui + ' / test ' + pools.test + ' / gate ' + pools.gate + ' / prose ' + pools.prose + '）  基线：' + path.relative(process.cwd(), args.baseline));
  lines.push('');
  for (const kind of ['product', 'ui', 'test', 'gate']) {
    const rows = results.filter(function (r) { return r.kind === kind; });
    if (rows.length === 0) continue;
    lines.push('[' + kind + ']');
    for (const r of rows) {
      const tag = r.delta > 0 ? '红' : (r.delta < 0 ? '降' : '  ');
      lines.push('  ' + tag + ' ' + pad(r.id, 20) + ' ' + r.count + '（基线 ' + r.baselineCount + '，allowed ' + r.expectedTotal + '，多余 ' + r.redundant + '）');
      if (r.delta > 0) lines.push('      新增位置：' + addedSites(r, base.families[r.id]).slice(0, 8).join('，'));
      else if (args.details) for (const s of r.sites.slice(0, 6)) lines.push('      ' + s.file + ':' + s.line + ' ' + s.name);
    }
    lines.push('');
  }
  lines.push('[prose 文档/说明文本]');
  for (const r of results.filter(function (x) { return x.kind === 'prose'; })) {
    const tag = r.delta > 0 ? '红' : (r.delta < 0 ? '降' : '  ');
    lines.push('  ' + tag + ' ' + pad(r.id, 20) + ' ' + r.count + '（基线 ' + r.baselineCount + '，allowed 0）');
    const show = r.groups.slice(0, args.details ? args.top : (r.delta > 0 ? args.top : 2));
    for (const g of show) lines.push('      x' + g.sites.length + ' ' + g.sites.slice(0, 4).map(function (s) { return s.file + ':' + s.line; }).join(' / '));
  }
  lines.push('');
  if (violations.length > 0) lines.push('违规：' + violations.map(function (v) { return v.id + ' ' + (v.reason === 'increase' ? '+' + v.delta : v.reason); }).join('，'));
  if (pending.length > 0) lines.push('待收口（allowed 未达，--enforce-target 才判红）：' + pending.map(function (r) { return r.id + ' 多余 ' + r.redundant; }).join('，'));
  lines.push('');
  lines.push(pass ? '结果: PASS（' + results.length + ' 族均未上涨）' : '结果: FAIL（' + all.length + ' 项）');
  process.stdout.write(lines.join('\n') + '\n');
  return pass ? 0 : 1;
}

process.exit(main(process.argv.slice(2)));
