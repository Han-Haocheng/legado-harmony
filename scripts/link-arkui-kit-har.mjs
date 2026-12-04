#!/usr/bin/env node
/**
 * link-arkui-kit-har.mjs —— 把 arkui-kit 产出的 HAR 接线进本仓（真依赖路线）。
 *
 * 背景（2026-12-04 路线变更）：arkui-kit 侧改为打包 HAR，本仓改走 ohpm 真依赖；
 * 之前的「构建前源码单向同步」（scripts/sync-arkui-kit.mjs）**已删除**——两套并行禁止。
 *
 * 为什么把 HAR 拷到固定的 libs/arkui-kit.har：
 *   entry/oh-package.json5 里的 file: 依赖是**相对 entry/** 解析的；主树与 .dsh-ops/worktrees/<lane>
 *   的深度不同，直接写 ../harmony-support/arkui-kit/out/*.har 会按树分叉。固定 libs/ 后，
 *   "file:../libs/arkui-kit.har" 在所有工作树都成立（libs/ 已在 .gitignore，HAR 不入库：
 *   入库即分叉，违「单向依赖、跟随变更」）。
 *
 * 用法：
 *   node scripts/link-arkui-kit-har.mjs [--har <path>] [--no-install]
 *   查找顺序：--har → 环境变量 ARKUI_KIT_HAR → kit 仓内递归找所有 .har（多个取最新，全部列出）。
 *
 * 行为：
 *   1. 解包读内层 package/oh-package.json5，取 name/version/main/types 打印（包名/版本以 HAR 为准，别猜）；
 *   2. 打印 HAR 的 sha256；
 *   3. 拷到 <仓根>/libs/arkui-kit.har；
 *   4. 把依赖写进 entry/oh-package.json5：'"<har 内层 name>": "file:../libs/arkui-kit.har"'，
 *      已存在则就地改写版本（包名只从 HAR 内层读，不猜；--no-write-dep 可跳过）；
 *   5. 在 entry/ 跑 ohpm install 并回显 rc（非 0 即以同样码退出）。
 * 找不到 HAR → stderr 报错 exit 1，**绝不回退到源码同步**。
 */
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import crypto from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, '..');

function argValue(flag) {
  const i = process.argv.indexOf(flag);
  return i > 0 && process.argv[i + 1] ? process.argv[i + 1] : null;
}

function fail(msg) {
  process.stderr.write('link-arkui-kit-har: ' + msg + '\n');
  process.exit(1);
}

/** 主仓根（并行开发在 .dsh-ops/worktrees/<lane> 里，跨仓路径不能靠相对深度猜）。 */
function mainRepoRoot() {
  try {
    const common = execFileSync('git', ['rev-parse', '--path-format=absolute', '--git-common-dir'],
      { cwd: REPO_ROOT, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
    const dir = path.resolve(REPO_ROOT, common);
    return path.basename(dir) === '.git' ? path.dirname(dir) : REPO_ROOT;
  } catch (err) {
    return REPO_ROOT;
  }
}

const MAIN_ROOT = mainRepoRoot();
const KIT_ROOT = path.resolve(MAIN_ROOT, '../harmony-support/arkui-kit');

/** 递归找 *.har，按 mtime 倒序。 */
function findHars(dir) {
  const out = [];
  const walk = (d) => {
    let entries = [];
    try {
      entries = fs.readdirSync(d, { withFileTypes: true });
    } catch (err) {
      return;
    }
    for (const e of entries) {
      if (e.name === 'node_modules' || e.name === '.git') continue;
      const full = path.join(d, e.name);
      if (e.isDirectory()) walk(full);
      else if (e.isFile() && e.name.endsWith('.har')) out.push(full);
    }
  };
  walk(dir);
  return out.sort((a, b) => fs.statSync(b).mtimeMs - fs.statSync(a).mtimeMs);
}

/** 从 zip 里取一个条目的原始内容（无第三方依赖）。 */
function readZipEntry(buf, entryName) {
  let eocd = -1;
  const floor = Math.max(0, buf.length - 22 - 0xffff);
  for (let i = buf.length - 22; i >= floor; i--) {
    if (buf.readUInt32LE(i) === 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw new Error('不是 zip 容器（找不到 EOCD）');
  const count = buf.readUInt16LE(eocd + 10);
  let off = buf.readUInt32LE(eocd + 16);
  for (let n = 0; n < count; n++) {
    if (buf.readUInt32LE(off) !== 0x02014b50) throw new Error('zip 中央目录损坏（第 ' + n + ' 项）');
    const method = buf.readUInt16LE(off + 10);
    const compSize = buf.readUInt32LE(off + 20);
    const nameLen = buf.readUInt16LE(off + 28);
    const extraLen = buf.readUInt16LE(off + 30);
    const commentLen = buf.readUInt16LE(off + 32);
    const localOff = buf.readUInt32LE(off + 42);
    const name = buf.toString('utf8', off + 46, off + 46 + nameLen);
    if (name === entryName) {
      if (buf.readUInt32LE(localOff) !== 0x04034b50) throw new Error('zip 本地文件头损坏');
      const lNameLen = buf.readUInt16LE(localOff + 26);
      const lExtraLen = buf.readUInt16LE(localOff + 28);
      const start = localOff + 30 + lNameLen + lExtraLen;
      const data = buf.subarray(start, start + compSize);
      if (method === 0) return data;
      if (method === 8) return zlib.inflateRawSync(data);
      throw new Error('不支持的 zip 压缩方式：' + method);
    }
    off += 46 + nameLen + extraLen + commentLen;
  }
  return null;
}

/** json5 的轻量解析（内层 oh-package.json5 可能带注释/尾逗号）。 */
function parseJson5Lite(text) {
  const stripped = text
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/(^|[^:])\/\/.*$/gm, '$1')
    .replace(/,\s*([}\]])/g, '$1');
  return JSON.parse(stripped);
}

/**
 * 把 HAR 依赖写进 entry/oh-package.json5：新增或就地改写那一行，**不动**其它内容与格式。
 * 包名来自 HAR 内层 oh-package.json5（"别猜"），路径固定为 file:../libs/arkui-kit.har（相对 entry/）。
 */
function writeDependency(pkgName) {
  const ohPath = path.join(REPO_ROOT, 'entry/oh-package.json5');
  const text = fs.readFileSync(ohPath, 'utf8');
  const value = 'file:../libs/arkui-kit.har';
  const escaped = pkgName.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const lineRe = new RegExp('(^|\\n)([ \\t]*)"' + escaped + '"\\s*:\\s*"[^"]*"');
  if (lineRe.test(text)) {
    const next = text.replace(lineRe, (m, lead, indent) => lead + indent + '"' + pkgName + '": "' + value + '"');
    if (next === text) {
      return { action: 'unchanged', line: '"' + pkgName + '": "' + value + '"' };
    }
    fs.writeFileSync(ohPath, next);
    return { action: 'updated', line: '"' + pkgName + '": "' + value + '"' };
  }
  const depsRe = /"dependencies"\s*:\s*\{/;
  const m = depsRe.exec(text);
  if (m === null) {
    throw new Error('entry/oh-package.json5 里没有 dependencies 段，无法自动接线');
  }
  const after = text.slice(m.index + m[0].length);
  const indentMatch = /\n([ \t]+)"/.exec(after);
  const indent = indentMatch === null ? '    ' : indentMatch[1];
  const insertAt = m.index + m[0].length;
  const next = text.slice(0, insertAt) + '\n' + indent + '"' + pkgName + '": "' + value + '",' + text.slice(insertAt);
  fs.writeFileSync(ohPath, next);
  return { action: 'added', line: '"' + pkgName + '": "' + value + '"' };
}

const harArg = argValue('--har');
const harEnv = process.env.ARKUI_KIT_HAR ? process.env.ARKUI_KIT_HAR : null;
let harPath = null;

if (harArg !== null) {
  harPath = path.resolve(harArg);
  if (!fs.existsSync(harPath)) fail('--har 指定的文件不存在：' + harPath);
} else if (harEnv) {
  harPath = path.resolve(harEnv);
  if (!fs.existsSync(harPath)) fail('ARKUI_KIT_HAR 指定的文件不存在：' + harPath);
} else {
  if (!fs.existsSync(KIT_ROOT)) {
    fail('kit 仓不存在：' + KIT_ROOT + '（用 --har <path> 或 ARKUI_KIT_HAR 指定 HAR）');
  }
  const found = findHars(KIT_ROOT);
  if (found.length === 0) {
    fail('kit 仓里没有任何 *.har：' + KIT_ROOT + '\n' +
      '  arkui-kit 侧还没打包 HAR？产出后用 --har <path> 指定，或把 HAR 放进 kit 仓后再跑。\n' +
      '  注意：本脚本不会回退到源码同步（两套并行禁止）。');
  }
  harPath = found[0];
  if (found.length > 1) {
    process.stdout.write('发现 ' + found.length + ' 个 HAR，取最新的一个：\n');
    for (const f of found) process.stdout.write('  ' + path.relative(MAIN_ROOT, f) + '\n');
  }
}

const harBuf = fs.readFileSync(harPath);
let manifestText = null;
try {
  const entry = readZipEntry(harBuf, 'package/oh-package.json5');
  if (entry === null) fail('HAR 内没有 package/oh-package.json5（不是标准 HAR 结构）：' + harPath);
  manifestText = entry.toString('utf8');
} catch (err) {
  fail('解包 HAR 失败：' + (err instanceof Error ? err.message : String(err)));
}

let manifest = null;
try {
  manifest = parseJson5Lite(manifestText);
} catch (err) {
  fail('HAR 内 package/oh-package.json5 解析失败（' + (err instanceof Error ? err.message : String(err)) +
    '），原文前 200 字：\n' + manifestText.slice(0, 200));
}

const sha = crypto.createHash('sha256').update(harBuf).digest('hex');
const relHar = (p) => (p.startsWith(MAIN_ROOT + path.sep) ? path.relative(MAIN_ROOT, p) : p).split(path.sep).join('/');

process.stdout.write('arkui-kit HAR 校验\n');
process.stdout.write('  file    : ' + relHar(harPath) + '\n');
process.stdout.write('  bytes   : ' + harBuf.length + '\n');
process.stdout.write('  sha256  : ' + sha + '\n');
process.stdout.write('  name    : ' + (manifest.name === undefined ? '(缺)' : String(manifest.name)) + '\n');
process.stdout.write('  version : ' + (manifest.version === undefined ? '(缺)' : String(manifest.version)) + '\n');
process.stdout.write('  main    : ' + (manifest.main === undefined ? '(缺)' : String(manifest.main)) + '\n');
process.stdout.write('  types   : ' + (manifest.types === undefined ? '(缺)' : String(manifest.types)) + '\n');

const targetDir = path.join(REPO_ROOT, 'libs');
const targetHar = path.join(targetDir, 'arkui-kit.har');
fs.mkdirSync(targetDir, { recursive: true });
fs.copyFileSync(harPath, targetHar);
process.stdout.write('  已拷贝  : ' + path.relative(REPO_ROOT, targetHar).split(path.sep).join('/') + '\n');

const pkgName = manifest.name === undefined ? null : String(manifest.name);
if (pkgName === null) fail('HAR 内层 oh-package.json5 没有 name，无法接线依赖（不猜包名）');
if (process.argv.indexOf('--no-write-dep') > 0) {
  process.stdout.write('  （--no-write-dep：跳过 entry/oh-package.json5 写依赖）\n');
} else {
  let result = null;
  try {
    result = writeDependency(pkgName);
  } catch (err) {
    fail('写 entry/oh-package.json5 失败：' + (err instanceof Error ? err.message : String(err)));
  }
  process.stdout.write('  depend  : entry/oh-package.json5 ' + result.action + ' → ' + result.line + '\n');
}

if (process.argv.indexOf('--no-install') > 0) {
  process.stdout.write('  （--no-install：跳过 ohpm install）\n');
  process.exit(0);
}

const entryDir = path.join(REPO_ROOT, 'entry');
process.stdout.write('  ohpm install @ ' + path.relative(REPO_ROOT, entryDir).split(path.sep).join('/') + ' ...\n');
let rc = 0;
try {
  execFileSync('ohpm', ['install'], { cwd: entryDir, stdio: 'inherit' });
} catch (err) {
  rc = typeof err.status === 'number' ? err.status : 1;
  process.stderr.write('link-arkui-kit-har: ohpm install 失败，rc=' + rc + '\n');
}
process.stdout.write('  ohpm install rc=' + rc + '\n');
process.exit(rc);
