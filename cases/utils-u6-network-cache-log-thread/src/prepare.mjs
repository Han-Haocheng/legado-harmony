#!/usr/bin/env node
// cases/utils-u6-network-cache-log-thread/src/prepare.mjs —— utils 批 U6（网络/缓存/日志/线程 8 文件）的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = 8 个目标文件（UPSTREAM.lock 的 pin commit 用 git show 读 blob，逐文件 sha256 断言），
//      就位到 ${refs}/utils-u6-network-cache-log-thread/closure；
//   3) harness/Main.kt 拷进闭包；android.* / okhttp PSL / org.json / koin / splitties / io.legado.app.*
//      边界只经 manual-extractions 注入（不在闭包内预置 stub）；
//   4) 把 8 个产品 .ets + StringExtensions/Charsets/KtText/AppLog 转成 .ts 放进 cases/<id>/.tmp/tree，
//      平台边界（@kit.NetworkKit / @kit.CoreFileKit / @kit.ArkTS / @kit.PerformanceAnalysisKit）替换为 __stubs 同形替身。
// fail-closed：产品钉漂移 / pin blob 读不到或 sha 不符 / 产品文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'utils-u6-network-cache-log-thread';
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';
const sha256 = (text) => createHash('sha256').update(text).digest('hex');

function fail(message) {
  process.stderr.write('prepare(' + CASE_ID + '): ' + message + '\n');
  process.exit(2);
}

// 0) 产品依赖显式钉（先于任何写操作）。
assertProductPins({
  selfRoot: SELF_ROOT,
  caseDir: CASE_DIR,
  fail,
  pins: [
    ['entry/src/main/ets/utils/NetworkUtils.ets', '84f28964c618c22aed21c2ba04fca4cd69f11b71f226fbbcd43497c4bce0d5ba'],
    ['entry/src/main/ets/utils/ACache.ets', 'c0feca2804bb4d3fb0bd68e37e486e8bf4c28b3f9693858cfd89349b251df89a'],
    ['entry/src/main/ets/utils/LogUtils.ets', 'd5eebaeda45afcc74322aa95d9d5fbc7e238e7faf422d28c506528a2db641ca5'],
    ['entry/src/main/ets/utils/DebugLog.ets', '2c2f5ca3bafc2216a7c1c36d08b07f8d27beff6a75ba7c20b529f63f21f5e0b5'],
    ['entry/src/main/ets/utils/AsyncFileHandler.ets', '0d60acf93661e3206649c482b6f011d524a0643fe64bf5ec2eb23ac453d3e541'],
    ['entry/src/main/ets/utils/HandlerUtils.ets', '9568d5bab20028397089830f2df58f0e2565d4367354d132b7f2422af3b94292'],
    ['entry/src/main/ets/utils/Debounce.ets', '21690975669e70a95e7c51829c54278ab6510dfb0ddf85f3370c620a6ecef453'],
    ['entry/src/main/ets/utils/Throttle.ets', '35775ccc85a75590edf71299e721d0a32c0b07ee5d55101c4ccbcc14615a22e0'],
    ['entry/src/main/ets/utils/StringExtensions.ets', 'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
    ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
    ['entry/src/main/ets/utils/kt/KtText.ets', '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
    ['entry/src/main/ets/utils/AppLog.ets', '0b6d9853306690e82390bf74da99458f3519d6bf93b9a5a8dfa090e0a174a382'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单）。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：8 个目标文件（pin commit 的 git blob + 逐文件 sha256 断言）。
const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/utils/NetworkUtils.kt', '72f13f566ea97338331680deb7ced514b0eadffbce21792d505632fe8d043154'],
  ['app/src/main/java/io/legado/app/utils/ACache.kt', '34497ceb8e969fa4d73d5b4d9d2d4a49f7c29fa32b93e414636c7b37fdcedf09'],
  ['app/src/main/java/io/legado/app/utils/LogUtils.kt', '6fabaeb5cb0a1192f3859b537ecc0d1dbb3d064dd1696df10d4b7044e0fa4888'],
  ['app/src/main/java/io/legado/app/utils/DebugLog.kt', '0caaa19d4e705ef9498262b9b58ee52d09ca0d2eef9c4fb8c6e34fb95c0e0530'],
  ['app/src/main/java/io/legado/app/utils/AsyncFileHandler.kt', 'fcab485d1b669d7f8017e83021c5775d1e6cbbbe2b3bef6967450c97cbc47d9f'],
  ['app/src/main/java/io/legado/app/utils/HandlerUtils.kt', '73fadf5c8eac13beed498f9f18c87b1fa296a3976b6c893d7d0804619b567d76'],
  ['app/src/main/java/io/legado/app/utils/Debounce.kt', '8b57cfd20e8b695607e93ea6ed32524c295d31ce602c556738ad5d671d7439ee'],
  ['app/src/main/java/io/legado/app/utils/Throttle.kt', '2275157e366e7394bf9cd1cf9fc06de8234eedd58dd670fcd1fbb012fb1ce04b'],
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, CASE_ID + '/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/' + CASE_ID + '/closure')) {
  fail('闭包路径不在 refs 下或不含 ' + CASE_ID + '/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const [entry, want] of UPSTREAM_FILES) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const got = sha256(blob.stdout);
  if (got !== want) fail('上游文件 sha256 与 pin 期望不符：' + entry + ' 实际 ' + got + ' 期望 ' + want);
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

// 3) 产品 .ets -> .ts 语料树（cases/<id>/.tmp/tree，gitignored）。
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const PRODUCT_FILES = [
  'entry/src/main/ets/utils/NetworkUtils.ets',
  'entry/src/main/ets/utils/ACache.ets',
  'entry/src/main/ets/utils/LogUtils.ets',
  'entry/src/main/ets/utils/DebugLog.ets',
  'entry/src/main/ets/utils/AsyncFileHandler.ets',
  'entry/src/main/ets/utils/HandlerUtils.ets',
  'entry/src/main/ets/utils/Debounce.ets',
  'entry/src/main/ets/utils/Throttle.ets',
  'entry/src/main/ets/utils/StringExtensions.ets',
  'entry/src/main/ets/utils/Charsets.ets',
  'entry/src/main/ets/utils/kt/KtText.ets',
  'entry/src/main/ets/utils/AppLog.ets',
];
function toRunnable(text) {
  let out = text.replace(/^import (type )?\{ ([^}]+) \} from (['"])([^'"]+)\3;$/gm, (line, isType, names, quote, spec) => {
    let next = spec;
    if (spec.startsWith('.') && !/\.(ts|js)$/.test(spec)) {
      next = spec + '.ts';
    }
    return 'import ' + (isType ?? '') + '{ ' + names + ' } from ' + quote + next + quote + ';';
  });
  out = out.replace(/(from\s+)(['"])(\.[^'"]+)\2/g, (whole, pre, quote, spec) => {
    if (/\.(ts|js)$/.test(spec)) return whole;
    return pre + quote + spec + '.ts' + quote;
  });
  return out;
}
function repAll(text, from, to) {
  return text.split(from).join(to);
}
function toReplayable(rel, text) {
  let out = text;
  if (rel === 'entry/src/main/ets/utils/Charsets.ets') {
    out = repAll(out, "from '@kit.ArkTS'", "from '../__stubs/__kit_arkts'");
  }
  if (rel === 'entry/src/main/ets/utils/AppLog.ets' || rel === 'entry/src/main/ets/utils/DebugLog.ets') {
    out = repAll(out, "from '@kit.PerformanceAnalysisKit'", "from '../__stubs/__perf_stub'");
  }
  if (rel === 'entry/src/main/ets/utils/AsyncFileHandler.ets' || rel === 'entry/src/main/ets/utils/LogUtils.ets' || rel === 'entry/src/main/ets/utils/ACache.ets') {
    out = repAll(out, "from '@kit.CoreFileKit'", "from '../__stubs/__fileio'");
  }
  if (rel === 'entry/src/main/ets/utils/NetworkUtils.ets') {
    out = repAll(out, "from '@kit.NetworkKit'", "from '../__stubs/__networkkit_stub'");
  }
  return toRunnable(out);
}
const written = [];
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toReplayable(rel, readFileSync(from, 'utf8')), 'utf8');
  written.push(to);
}

const STUB_DIR = resolve(tree, 'entry/src/main/ets/__stubs');
mkdirSync(STUB_DIR, { recursive: true });
const stubs = {};
stubs['__kit_arkts.ts'] = [
  '// Node 重放边界替身：@kit.ArkTS 的 util.TextDecoder（Charsets.ets 只调 decodeToString）。',
  'export const util = {',
  '  TextDecoder: {',
  '    create(name, options) {',
  '      const decoder = new globalThis.TextDecoder(name, options);',
  '      return {',
  '        decodeToString(bytes) {',
  '          return decoder.decode(bytes);',
  '        },',
  '      };',
  '    },',
  '  },',
  '};',
  '',
].join('\n');
stubs['__perf_stub.ts'] = [
  '// Node 重放边界替身：@kit.PerformanceAnalysisKit hilog（AppLog / DebugLog 落点）；记录调用供场景断言。',
  'export const hilogCalls = [];',
  'function push(level, domain, tag, args) {',
  '  const text = args.length > 0 ? args[args.length - 1] : "";',
  '  hilogCalls.push({ level, domain, tag, text: String(text) });',
  '}',
  'export const hilog = {',
  '  debug(domain, tag, ...args) { push("debug", domain, tag, args); },',
  '  info(domain, tag, ...args) { push("info", domain, tag, args); },',
  '  warn(domain, tag, ...args) { push("warn", domain, tag, args); },',
  '  error(domain, tag, ...args) { push("error", domain, tag, args); },',
  '};',
  'export function clearHilog() { hilogCalls.length = 0; }',
  '',
].join('\n');
stubs['__networkkit_stub.ts'] = [
  '// Node 重放边界替身：@kit.NetworkKit connection（NetworkUtils.isAvailable / getLocalIPAddress）；状态由场景写 netState。',
  'export const netState = { netId: 0, bearerTypes: [], capsNull: false, links: [] };',
  'export const connection = {',
  '  NetBearType: { BEARER_CELLULAR: 0, BEARER_WIFI: 1, BEARER_BLUETOOTH: 2, BEARER_ETHERNET: 3, BEARER_VPN: 4 },',
  '  getDefaultNetSync() {',
  '    if (netState.netId === 0) { return { netId: 0 }; }',
  '    return { netId: netState.netId };',
  '  },',
  '  getNetCapabilitiesSync(handle) {',
  '    if (netState.capsNull) { return null; }',
  '    return { bearerTypes: netState.bearerTypes.slice() };',
  '  },',
  '  getConnectionPropertiesSync(handle) {',
  '    return { linkAddresses: netState.links.slice() };',
  '  },',
  '};',
  '',
].join('\n');
stubs['__fileio.ts'] = [
  '// Node 重放边界替身：@kit.CoreFileKit fileIo（ACache / AsyncFileHandler / LogUtils 的同步文件面）→ node:fs。',
  "import * as nodeFs from 'node:fs';",
  'const READ_ONLY = 0;',
  'const WRITE_ONLY = 1;',
  'const READ_WRITE = 2;',
  'const CREATE = 64;',
  'const TRUNC = 512;',
  'const APPEND = 1024;',
  'function mapFlags(mode) {',
  '  if (mode & APPEND) return "a";',
  '  if (mode & TRUNC) return "w";',
  '  if (mode & (CREATE | WRITE_ONLY | READ_WRITE)) return "r+";',
  '  return "r";',
  '}',
  'export const fileIo = {',
  '  OpenMode: { READ_ONLY, WRITE_ONLY, READ_WRITE, CREATE, TRUNC, APPEND },',
  '  accessSync(path) {',
  '    try { nodeFs.accessSync(path); return true; } catch (e) { return false; }',
  '  },',
  '  mkdirSync(path, recursive = false) { nodeFs.mkdirSync(path, { recursive }); },',
  '  openSync(path, mode = READ_ONLY) {',
  '    const flags = mapFlags(mode);',
  '    if (flags === "r+" && !nodeFs.existsSync(path)) {',
  '      return { fd: nodeFs.openSync(path, "w+") };',
  '    }',
  '    return { fd: nodeFs.openSync(path, flags) };',
  '  },',
  '  writeSync(fd, data) {',
  '    if (typeof data === "string") { return nodeFs.writeSync(fd, data, null, "utf8"); }',
  '    return nodeFs.writeSync(fd, Buffer.from(new Uint8Array(data)));',
  '  },',
  '  closeSync(fileOrFd) { const fd = typeof fileOrFd === "number" ? fileOrFd : fileOrFd.fd; nodeFs.closeSync(fd); },',
  '  readSync(fd, buffer) {',
  '    const view = new Uint8Array(buffer);',
  '    return nodeFs.readSync(fd, view, 0, view.length, null);',
  '  },',
  '  statSync(path) {',
  '    const st = nodeFs.statSync(path);',
  '    return {',
  '      size: st.size,',
  '      mtime: Math.floor(st.mtimeMs / 1000),',
  '      isFile: () => st.isFile(),',
  '      isDirectory: () => st.isDirectory(),',
  '    };',
  '  },',
  '  readTextSync(path) { return nodeFs.readFileSync(path, "utf8"); },',
  '  listFileSync(dir) { return nodeFs.readdirSync(dir); },',
  '  unlinkSync(path) { nodeFs.unlinkSync(path); },',
  '};',
  '',
].join('\n');
for (const [name, content] of Object.entries(stubs)) {
  writeFileSync(resolve(STUB_DIR, name), content, 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 12,
  tree,
  treeFiles: written.length + Object.keys(stubs).length,
}) + '\n');
