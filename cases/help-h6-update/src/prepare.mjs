#!/usr/bin/env node
// cases/help-h6-update/src/prepare.mjs —— help 批 H6（AppReleaseInfo / AppUpdate / AppUpdateGitHub）准备阶段：
//   1) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 AppReleaseInfo.kt / AppUpdate.kt / AppUpdateGitHub.kt / AppUpdateEndpoint.kt
//      + 依赖 exception/NoStackTraceException.kt，从 pin commit 用 git show 读 blob，
//      就位到 ${refs}/help-h6-update/closure；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 内联注入；
//   4) 产品 .ets -> .ts 重放树：产品真身（update 四件 / Keep? / NoStackTraceException / utils/CoroutineExtensions）
//      + 同形边界替身（constant/AppConst、help/coroutine/Coroutine、SettingsGateways、HttpHelper、OkHttpUtils、
//      @ohos.deviceInfo）；AppVariant 枚举机械展开为常量对象（node strip-types 不支持 enum）。
// fail-closed：产品钉漂移 / pin blob 读不到 / 产品文件缺失 / 待替换 import 未命中 都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'help-h6-update';
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';

function fail(message) {
  process.stderr.write('prepare(' + CASE_ID + '): ' + message + '\n');
  process.exit(2);
}

const PINS = [
  ['entry/src/main/ets/help/update/AppReleaseInfo.ets', 'ee4e94989c56d2453b84956cb2826a139c03a2fb16c535191e209302b34b1fae'],
  ['entry/src/main/ets/help/update/AppUpdate.ets', 'b683f5039e36b2dd408d8745a63094f85a2fe64654a7928c23a4fcf3b484bded'],
  ['entry/src/main/ets/help/update/AppUpdateGitHub.ets', 'dd0b01a5375da7540db1fbec6e4c672156f66e3aa02035ab0a9f2606a146e485'],
  ['entry/src/main/ets/help/update/AppUpdateEndpoint.ets', '48ef4be0fee11d29e127a54fcb9b71bda1307faa3bac42a8cc6add42e8f177dd'],
  ['entry/src/main/ets/exception/NoStackTraceException.ets', '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
  ['entry/src/main/ets/utils/CoroutineExtensions.ets', '8cc39d5b941d345e36458a9af4a00b2a82d923b0e8874b1ba2db1a2e4b111eeb'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/update/AppReleaseInfo.kt',
  'app/src/main/java/io/legado/app/help/update/AppUpdate.kt',
  'app/src/main/java/io/legado/app/help/update/AppUpdateGitHub.kt',
  'app/src/main/java/io/legado/app/help/update/AppUpdateEndpoint.kt',
  'app/src/main/java/io/legado/app/exception/NoStackTraceException.kt',
];

const refsRoot = resolve(refs);
const closure = resolve(refsRoot, CASE_ID + '/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/' + CASE_ID + '/closure')) {
  fail('闭包路径不在 refs 下或不含 ' + CASE_ID + '/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
const copied = [];
for (const entry of UPSTREAM_FILES) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
  copied.push({ entry, bytes: Buffer.byteLength(blob.stdout, 'utf8') });
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
function toRunnable(text) {
  return text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (whole, pre, quote, spec) => {
    if (/\.(ts|js)$/.test(spec)) return whole;
    return pre + quote + spec + '.ts' + quote;
  });
}
/** node strip-types 不支持 enum：纯值 enum 机械展开为常量对象（成员顺序保留） */
function deEnum(text) {
  return text.replace(/export\s+enum\s+(\w+)\s*\{([\s\S]*?)\n\}/g, (match, name, body) => {
    const entries = body.split(',')
      .map((line) => line.trim())
      .filter((line) => line.length > 0 && !line.startsWith('//') && !line.startsWith('*'))
      .map((line) => {
        const eq = line.indexOf('=');
        if (eq > 0) {
          const key = line.slice(0, eq).trim();
          const value = line.slice(eq + 1).trim();
          return '  ' + key + ': ' + value + ',';
        }
        return '  ' + line + ': ' + JSON.stringify(line) + ',';
      });
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n};';
  });
}
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  let text = toRunnable(readFileSync(from, 'utf8'));
  if (rel === 'entry/src/main/ets/help/update/AppReleaseInfo.ets') {
    if (!text.includes("'@ohos.deviceInfo'")) fail('AppReleaseInfo.ets 找不到 @ohos.deviceInfo import');
    text = text.split("'@ohos.deviceInfo'").join("'../__stubs/deviceInfo.ts'");
    text = deEnum(text);
  }
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, text, 'utf8');
}

const STUBS = new Map();
STUBS.set('entry/src/main/ets/help/__stubs/deviceInfo.ts', [
  '// case 替身：@ohos.deviceInfo（AppReleaseInfo 默认 supportedAbis 读 abiList）',
  "const deviceInfo = { abiList: 'arm64-v8a' };",
  'export default deviceInfo;',
].join('\n'));
STUBS.set('entry/src/main/ets/constant/AppConst.ts', [
  '// case 替身：AppConst.appInfo（harness 脚本设置 versionName/appVariant；AppVariant 数值来自产品 deEnum）',
  "export const __appConstState = { appInfo: { versionCode: 1, versionName: '1.0.0', appVariant: 0 } };",
  'export class AppConst {',
  '  static get appInfo(): any { return __appConstState.appInfo; }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/coroutine/Coroutine.ts', [
  '// case 替身：Coroutine / CancellationException / DISPATCHER_*（Coroutine.create 立即执行块并暴露 promise）',
  'export class CancellationException extends Error {',
  "  constructor(message: string = 'Job was cancelled') { super(message); this.name = 'CancellationException'; }",
  '}',
  'export class TimeoutCancellationException extends CancellationException {',
  "  constructor(message: string) { super(message); this.name = 'TimeoutCancellationException'; }",
  '}',
  'export class CoroutineScope {',
  "  readonly name: string; constructor(name: string = '') { this.name = name; }",
  '}',
  "export const DISPATCHER_IO = { name: 'Dispatchers.IO' };",
  "export const DISPATCHER_MAIN = { name: 'Dispatchers.Main' };",
  "export const CoroutineStart = { DEFAULT: 'DEFAULT' };",
  'export class Coroutine {',
  '  readonly promise: Promise<any>;',
  '  constructor(promise: Promise<any>) { this.promise = promise; }',
  '  static create<T>(scope: any, _context: any, _start: any, _executeContext: any, _semaphore: any, block: (scope: any) => Promise<T>): Coroutine {',
  '    return new Coroutine(block(scope));',
  '  }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/config/settings/SettingsGateways.ts', [
  '// case 替身：SettingsGateways.other.currentSettings（updateToVariant / updateEndpoint 可变）',
  "export const __otherSettings = { updateToVariant: 'official_version', updateEndpoint: 'auto' };",
  'export class SettingsGateways {',
  '  static readonly other = { currentSettings: __otherSettings };',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/http/HttpHelper.ts', [
  '// case 替身：HttpHelper.okHttpClient 返回占位 client（真正请求由 OkHttpUtils stub 记录）',
  'export class HttpHelper {',
  '  static okHttpClient(): any { return { stubClient: true }; }',
  '}',
].join('\n'));
STUBS.set('entry/src/main/ets/help/http/OkHttpUtils.ts', [
  '// case 替身：newCallResponse/text 走 __httpState 队列（与 golden 侧 HttpStubState 同形）',
  'export const __httpState: any = {',
  '  queue: [] as { code: number; headers: [string, string][]; body: string }[],',
  '  requests: [] as { url: string; headers: [string, string][] }[],',
  '  failWith: null as any,',
  '};',
  'function makeHeaders(pairs: [string, string][]): any {',
  '  return {',
  '    get(name: string): string | null {',
  '      const lower: string = name.toLowerCase();',
  '      let found: string | null = null;',
  '      for (const p of pairs) { if (p[0].toLowerCase() === lower) found = p[1]; }',
  '      return found;',
  '    },',
  '  };',
  '}',
  'export async function newCallResponse(_client: any, _retry: number, _onCall: any, builder: (b: any) => void): Promise<any> {',
  '  const headerPairs: [string, string][] = [];',
  "  let url: string = 'http://localhost/';",
  '  const requestBuilder: any = {',
  '    url(u: string): any { url = u; return requestBuilder; },',
  '    header(name: string, value: string): any {',
  '      const lower: string = name.toLowerCase();',
  '      for (let i = headerPairs.length - 1; i >= 0; i--) { if (headerPairs[i][0].toLowerCase() === lower) headerPairs.splice(i, 1); }',
  '      headerPairs.push([name, value]);',
  '      return requestBuilder;',
  '    },',
  '  };',
  '  builder(requestBuilder);',
  '  __httpState.requests.push({ url, headers: headerPairs });',
  '  if (__httpState.failWith !== null) { const failure = __httpState.failWith; __httpState.failWith = null; throw failure; }',
  '  const reply = __httpState.queue.shift();',
  "  if (reply === undefined) throw new Error('stub: queue empty');",
  '  return {',
  '    code: reply.code,',
  "    message: '',",
  '    headers: makeHeaders(reply.headers),',
  '    body: { text: (): string => reply.body },',
  '    request: { urlText: url },',
  '    isSuccessful: (): boolean => reply.code >= 200 && reply.code < 300,',
  '    close: (): void => {},',
  '  };',
  '}',
  'export function text(body: any, _encode: string | null = null): string { return body.text(); }',
].join('\n'));
for (const [srel, content] of STUBS) {
  const p = resolve(tree, srel);
  mkdirSync(dirname(p), { recursive: true });
  writeFileSync(p, content + '\n', 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: PINS.length,
  tree,
  treeFiles: PINS.length + STUBS.size,
}) + '\n');
