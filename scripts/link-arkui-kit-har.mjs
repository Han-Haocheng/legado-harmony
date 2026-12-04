#!/usr/bin/env node
/**
 * link-arkui-kit-har.mjs —— 把 arkui-kit 产出的 HAR 接线进本仓（真依赖路线）。
 *
 * 路线背景（2026-12-04）：arkui-kit 侧改为打包 HAR，本仓走 ohpm 真依赖；此前「构建前源码单向同步」
 * （scripts/sync-arkui-kit.mjs）已删除——两套并行禁止。
 *
 * 容器格式：**按魔数判定**，两种都支持，读清单只有一条实现（package/oh-package.json5）：
 *   - 1f 8b             → gzip，先 zlib.gunzipSync，再按 ustar/GNU tar 解析（纯 Node，不依赖系统 tar）；
 *   - 50 4b 03 04/05 06 → zip，按中央目录解析。
 *   实测 2026-12-04 的 md3.har 是 gzip+tar（197 076 B → 861 696 B，55 条目），不是 zip；
 *   旧版脚本只认 zip，会死在「End-of-central-directory signature not found」。
 *
 * 为什么拷到 libs/<包名末段>.har：entry/oh-package.json5 的 file: 依赖相对 entry/ 解析，主树与
 * .dsh-ops/worktrees/<lane> 深度不同；固定 libs/ 后 "file:../libs/<x>.har" 在所有工作树都成立。
 * libs/ 已在 .gitignore（HAR 不入库——入库即分叉，违「单向依赖、跟随变更」）。
 *
 * 用法：node scripts/link-arkui-kit-har.mjs [--har <path>] [--no-install] [--no-write-dep]
 *   查找顺序：--har → 环境变量 ARKUI_KIT_HAR → kit 仓内递归找所有 .har（多个取最新，全部列出）。
 *
 * 行为：按魔数解容器 → 读内层 package/oh-package.json5（name/version/types/artifactType/
 *   byteCodeHar/sdk）→ 打印容器类型、条目数、sha256 → 拷到 libs/<name 末段>.har →
 *   把依赖写进 entry/oh-package.json5（包名只从 HAR 内层读，不猜）→ 在 entry/ 跑 ohpm install。
 * 找不到 HAR / 容器无法识别 → stderr 报错 exit 1，**绝不回退到源码同步**。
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

/** 递归找 .har，按 mtime 倒序。 */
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

// ---- 容器判定：只看魔数，不看扩展名 ----
const isGzip = (b) => b.length >= 2 && b[0] === 0x1f && b[1] === 0x8b;
const isZip = (b) => b.length >= 4 && b[0] === 0x50 && b[1] === 0x4b
  && ((b[2] === 0x03 && b[3] === 0x04) || (b[2] === 0x05 && b[3] === 0x06));
const isTar = (b) => b.length >= 512 && b.toString('utf8', 257, 262) === 'ustar';

/** 取 NUL 结尾的定长字符串字段。 */
function cstr(buf, start, len) {
  const raw = buf.subarray(start, start + len);
  const end = raw.indexOf(0);
  const text = end >= 0 ? raw.subarray(0, end) : raw;
  return text.toString('utf8');
}

/** zip：走中央目录，返回 name → 内容 的 Map。 */
function readZipEntries(buf) {
  let eocd = -1;
  const floor = Math.max(0, buf.length - 22 - 0xffff);
  for (let i = buf.length - 22; i >= floor; i--) {
    if (buf.readUInt32LE(i) === 0x06054b50) {
      eocd = i;
      break;
    }
  }
  if (eocd < 0) throw new Error('zip：找不到 EOCD');
  const count = buf.readUInt16LE(eocd + 10);
  let off = buf.readUInt32LE(eocd + 16);
  const out = new Map();
  for (let n = 0; n < count; n++) {
    if (buf.readUInt32LE(off) !== 0x02014b50) throw new Error('zip：中央目录损坏（第 ' + n + ' 项）');
    const method = buf.readUInt16LE(off + 10);
    const compSize = buf.readUInt32LE(off + 20);
    const nameLen = buf.readUInt16LE(off + 28);
    const extraLen = buf.readUInt16LE(off + 30);
    const commentLen = buf.readUInt16LE(off + 32);
    const localOff = buf.readUInt32LE(off + 42);
    const name = buf.toString('utf8', off + 46, off + 46 + nameLen);
    if (buf.readUInt32LE(localOff) !== 0x04034b50) throw new Error('zip：本地文件头损坏：' + name);
    const lNameLen = buf.readUInt16LE(localOff + 26);
    const lExtraLen = buf.readUInt16LE(localOff + 28);
    const start = localOff + 30 + lNameLen + lExtraLen;
    const data = buf.subarray(start, start + compSize);
    if (method === 0) out.set(name, data);
    else if (method === 8) out.set(name, zlib.inflateRawSync(data));
    else throw new Error('zip：不支持的压缩方式 ' + method + '（' + name + '）');
    off += 46 + nameLen + extraLen + commentLen;
  }
  return out;
}

/** tar（ustar / GNU）：512 字节头，name[100] / prefix[155] / size[12 八进制]；支持 GNU 'L' 长名。 */
function readTarEntries(tar) {
  const out = new Map();
  let off = 0;
  let longName = null;
  while (off + 512 <= tar.length) {
    const header = tar.subarray(off, off + 512);
    let allZero = true;
    for (let i = 0; i < 512; i++) {
      if (header[i] !== 0) {
        allZero = false;
        break;
      }
    }
    if (allZero) break;
    const name = cstr(header, 0, 100);
    const prefix = cstr(header, 345, 155);
    const sizeText = cstr(header, 124, 12).trim();
    const size = sizeText === '' ? 0 : Number.parseInt(sizeText, 8);
    const typeflag = String.fromCharCode(header[156] === 0 ? 0x30 : header[156]);
    const dataStart = off + 512;
    const body = tar.subarray(dataStart, dataStart + size);
    const full = longName === null ? (prefix === '' ? name : prefix + '/' + name) : longName;
    if (typeflag === '0' || typeflag === '7') {
      out.set(full, body);
      longName = null;
    } else if (typeflag === 'L') {
      longName = body.toString('utf8').replace(/\u0000+$/, '');
    } else {
      longName = null;
    }
    off = dataStart + Math.ceil(size / 512) * 512;
  }
  return out;
}

/** 统一入口：按魔数判定容器，返回 {container, entries(entryName → 内容), count}。读清单只走这一条。 */
function readArchiveEntries(buf) {
  if (isZip(buf)) {
    const entries = readZipEntries(buf);
    return { container: 'zip', entries, count: entries.size };
  }
  let tar = buf;
  let container = 'tar';
  if (isGzip(buf)) {
    tar = zlib.gunzipSync(buf);
    container = 'gzip+tar';
  }
  if (!isTar(tar)) {
    const head = Array.from(buf.subarray(0, 4)).map((b) => b.toString(16).padStart(2, '0')).join(' ');
    throw new Error('容器格式未识别：前 4 字节 = ' + head
      + '（既不是 gzip 1f 8b、也不是 zip 50 4b、也不是 ustar tar）');
  }
  const entries = readTarEntries(tar);
  return { container, entries, count: entries.size };
}

/** json5 轻量解析（内层 oh-package.json5 可能带注释/尾逗号）。 */
function parseJson5Lite(text) {
  const stripped = text
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/(^|[^:])\/\/.*$/gm, '$1')
    .replace(/,\s*([}\]])/g, '$1');
  return JSON.parse(stripped);
}

/** 把 HAR 依赖写进 entry/oh-package.json5：新增或就地改写那一行，不动其它内容与格式。 */
function writeDependency(pkgName, depValue) {
  const ohPath = path.join(REPO_ROOT, 'entry/oh-package.json5');
  const text = fs.readFileSync(ohPath, 'utf8');
  const escaped = pkgName.replace(/[.*+?^\${}()|[\]\\]/g, '\\$&');
  const lineRe = new RegExp('(^|\n)([ \t]*)"' + escaped + '"\\s*:\\s*"[^"]*"');
  const line = '"' + pkgName + '": "' + depValue + '"';
  if (lineRe.test(text)) {
    const next = text.replace(lineRe, (m, lead, indent) => lead + indent + line);
    if (next === text) return { action: 'unchanged', line };
    fs.writeFileSync(ohPath, next);
    return { action: 'updated', line };
  }
  const depsRe = /"dependencies"\s*:\s*\{/;
  const m = depsRe.exec(text);
  if (m === null) throw new Error('entry/oh-package.json5 里没有 dependencies 段，无法自动接线');
  const after = text.slice(m.index + m[0].length);
  const indentMatch = /\n([ \t]+)"/.exec(after);
  const indent = indentMatch === null ? '    ' : indentMatch[1];
  const insertAt = m.index + m[0].length;
  const next = text.slice(0, insertAt) + '\n' + indent + line + ',' + text.slice(insertAt);
  fs.writeFileSync(ohPath, next);
  return { action: 'added', line };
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
    fail('kit 仓里没有任何 .har：' + KIT_ROOT + '\n'
      + '  arkui-kit 侧还没打包 HAR？产出后用 --har <path> 指定。\n'
      + '  注意：本脚本不会回退到源码同步（两套并行禁止）。');
  }
  harPath = found[0];
  if (found.length > 1) {
    process.stdout.write('发现 ' + found.length + ' 个 HAR，取最新的一个：\n');
    for (const f of found) process.stdout.write('  ' + path.relative(MAIN_ROOT, f) + '\n');
  }
}

const harBuf = fs.readFileSync(harPath);
let archive = null;
try {
  archive = readArchiveEntries(harBuf);
} catch (err) {
  fail('解包 HAR 失败：' + (err instanceof Error ? err.message : String(err)));
}

const MANIFEST_ENTRY = 'package/oh-package.json5';
if (!archive.entries.has(MANIFEST_ENTRY)) {
  fail('HAR 内没有 ' + MANIFEST_ENTRY + '（容器 ' + archive.container + '，共 ' + archive.count + ' 条目）');
}
const manifestText = archive.entries.get(MANIFEST_ENTRY).toString('utf8');
let manifest = null;
try {
  manifest = parseJson5Lite(manifestText);
} catch (err) {
  fail('HAR 内 ' + MANIFEST_ENTRY + ' 解析失败（' + (err instanceof Error ? err.message : String(err))
    + '），原文前 200 字：\n' + manifestText.slice(0, 200));
}

const sha = crypto.createHash('sha256').update(harBuf).digest('hex');
const relOf = (p) => (p.startsWith(MAIN_ROOT + path.sep) ? path.relative(MAIN_ROOT, p) : p).split(path.sep).join('/');
const field = (v) => (v === undefined || v === null ? '(缺)' : String(v));
const meta = manifest.metadata === undefined || manifest.metadata === null ? {} : manifest.metadata;

process.stdout.write('arkui-kit HAR 校验\n');
process.stdout.write('  file      : ' + relOf(harPath) + '\n');
process.stdout.write('  bytes     : ' + harBuf.length + '\n');
process.stdout.write('  container : ' + archive.container + '（条目 ' + archive.count + ' 个）\n');
process.stdout.write('  sha256    : ' + sha + '\n');
process.stdout.write('  name      : ' + field(manifest.name) + '\n');
process.stdout.write('  version   : ' + field(manifest.version) + '\n');
process.stdout.write('  main      : ' + field(manifest.main) + '\n');
process.stdout.write('  types     : ' + field(manifest.types) + '\n');
process.stdout.write('  artifactType : ' + field(manifest.artifactType) + '\n');
process.stdout.write('  byteCodeHar  : ' + field(meta.byteCodeHar) + '\n');
process.stdout.write('  sdk       : ' + field(manifest.compatibleSdkVersion) + ' / ' + field(manifest.compatibleSdkType) + '\n');

const pkgName = manifest.name === undefined ? null : String(manifest.name);
if (pkgName === null) fail('HAR 内层 oh-package.json5 没有 name，无法接线依赖（不猜包名）');
const harBase = pkgName.split('/').pop();
if (!harBase) fail('HAR 包名不含可用的末段：' + pkgName);

const targetDir = path.join(REPO_ROOT, 'libs');
const targetHar = path.join(targetDir, harBase + '.har');
fs.mkdirSync(targetDir, { recursive: true });
if (path.resolve(harPath) !== path.resolve(targetHar)) fs.copyFileSync(harPath, targetHar);
process.stdout.write('  已拷贝    : ' + path.relative(REPO_ROOT, targetHar).split(path.sep).join('/') + '\n');

const depValue = 'file:../libs/' + harBase + '.har';
if (process.argv.indexOf('--no-write-dep') > 0) {
  process.stdout.write('  （--no-write-dep：跳过写依赖；应为 "' + pkgName + '": "' + depValue + '"）\n');
} else {
  let result = null;
  try {
    result = writeDependency(pkgName, depValue);
  } catch (err) {
    fail('写 entry/oh-package.json5 失败：' + (err instanceof Error ? err.message : String(err)));
  }
  process.stdout.write('  depend    : entry/oh-package.json5 ' + result.action + ' → ' + result.line + '\n');
}

if (process.argv.indexOf('--no-install') > 0) {
  process.stdout.write('  （--no-install：跳过 ohpm install）\n');
  process.exit(0);
}

const entryDir = path.join(REPO_ROOT, 'entry');

/**
 * ohpm 要把状态写进 $HOME/.ohpm（.mtime / .ohpmrc）。某些沙箱里 $HOME 不可写
 * （实测：ENOENT: mkdir '/home/hanhaocheng/.ohpm/.mtime'，且 OHPM_HOME 覆盖无效）——
 * 此时只给**子进程**换 HOME 到 <仓根>/.tmp-work/home，不改父进程环境，也不无条件改 HOME。
 */
function ohpmHomeOverride() {
  const home = process.env.HOME;
  if (!home) {
    return { home: path.join(REPO_ROOT, '.tmp-work/home'), reason: 'HOME 未设置' };
  }
  try {
    fs.accessSync(path.join(home, '.ohpm'), fs.constants.W_OK);
    return null;
  } catch (err) {
    return { home: path.join(REPO_ROOT, '.tmp-work/home'), reason: '$HOME/.ohpm 不可写' };
  }
}

const homeFix = ohpmHomeOverride();
const childEnv = Object.assign({}, process.env);
if (homeFix !== null) {
  fs.mkdirSync(homeFix.home, { recursive: true });
  childEnv.HOME = homeFix.home;
  process.stdout.write('  HOME    : ' + homeFix.reason + ' → 子进程 HOME=' + path.relative(REPO_ROOT, homeFix.home)
    + '（仅本次 ohpm 子进程，父进程环境不改）\n');
}
process.stdout.write('  ohpm install @ entry ...\n');
let rc = 0;
try {
  execFileSync('ohpm', ['install'], { cwd: entryDir, stdio: 'inherit', env: childEnv });
} catch (err) {
  rc = typeof err.status === 'number' ? err.status : 1;
  process.stderr.write('link-arkui-kit-har: ohpm install 失败，rc=' + rc + '\n');
}
process.stdout.write('  ohpm install rc=' + rc + '\n');
process.exit(rc);
