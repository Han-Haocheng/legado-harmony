#!/usr/bin/env node
// cases/misc-m3-logic-roots/src/prepare.mjs —— 其余逻辑根批 M-3（#734，A+B 5 件：SystemTtsSpeechWindow / AppConst /
// NoBooksDirException / NetworkChangedListener / TimeBatteryReceiver）准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 5 个目标 Kotlin 文件 + 依赖 EventBus.kt / NoStackTraceException.kt + harness/Main.kt
//      （从 pin commit 用 git show 读 blob，逐文件 sha256 断言，就位到 refs/misc-m3-logic-roots/closure）；
//   3) 产品 .ets 与重放依赖（AppEventBus / AppLog / EventBus）按原目录树转成 .ts 放进
//      cases/misc-m3-logic-roots/.tmp/tree：相对 import 补 .ts、纯值 enum（AppVariant）机械展开，
//      平台边界 import 换成 __stubs（@kit.PerformanceAnalysisKit → __perf_stub；
//      help/http/HttpClientInterceptors → __ua_name，其值从钉住的产品文件里现读）。
// fail-closed：产品钉漂移、pin commit 读不到或 sha 不符、被测文件缺失都 exit 2。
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
const CASE_ID = 'misc-m3-logic-roots';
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

const PINS = [
  ['entry/src/main/ets/service/SystemTtsSpeechWindow.ets', 'f550ff36b187c4e802018b1df9ecc066c426465bc93c1528fdd0fb011685bd5a'],
  ['entry/src/main/ets/constant/AppConst.ets', 'ece16d693acbde3647a59ef9587b3d77ac4f935bcfbd34e4521544097791797b'],
  ['entry/src/main/ets/help/update/AppReleaseInfo.ets', 'ee4e94989c56d2453b84956cb2826a139c03a2fb16c535191e209302b34b1fae'],
  ['entry/src/main/ets/exception/NoBooksDirException.ets', 'a4971bcb04a6675abbf58a9c545133cd9f9bd0d318110fa0466bcfff4568a04a'],
  ['entry/src/main/ets/exception/NoStackTraceException.ets', '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
  ['entry/src/main/ets/receiver/NetworkChangedListener.ets', 'c2cbf431c6d2df5b0e8b2886c1dd14f4d449e5e4bb3b8b297e386065b2322402'],
  ['entry/src/main/ets/receiver/TimeBatteryReceiver.ets', '283d39e87abd262dc0abd657447b624a3e18023d2e8708849e323ecd62057190'],
  ['entry/src/main/ets/help/http/HttpClientInterceptors.ets', 'df4c5bfeee88b4ba36e3a069cffe15333660a1319d4a66e2d7978809c351b91c'],
  ['entry/src/main/ets/utils/AppEventBus.ets', '0750534e4635d2a4be7273c405a9ad238a552ded610d94a644e3fe107b9c94f4'],
  ['entry/src/main/ets/utils/AppLog.ets', '0b6d9853306690e82390bf74da99458f3519d6bf93b9a5a8dfa090e0a174a382'],
  ['entry/src/main/ets/constant/EventBus.ets', '1f9020f12b97062e8bdda36c5d6db49a1598ace4b09926812f35173c13cf1127'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/service/SystemTtsSpeechWindow.kt', 'ebdc9e557ca9d5c43c94dd2b885bdea494e37e4b53b6203fc1ff99f094f40aa4'],
  ['app/src/main/java/io/legado/app/constant/AppConst.kt', 'b12edd6512672e3021527c04a5d4e6bc211c49a053df13379394f62bb602024b'],
  ['app/src/main/java/io/legado/app/exception/NoBooksDirException.kt', '99ffae4bd7884eddbd3e841057e89ceb3c7c420d58df053aaa40dbf9133cabf1'],
  ['app/src/main/java/io/legado/app/receiver/NetworkChangedListener.kt', 'd4eb4c6dcadcd616e019a16274d254502ec1ccb2e826e1ec3d195503f71858bf'],
  ['app/src/main/java/io/legado/app/receiver/TimeBatteryReceiver.kt', 'c214c84f012128fc42775c88daee79401f34b36cb0c1ef27c4a0b0ede2684b4f'],
  ['app/src/main/java/io/legado/app/constant/EventBus.kt', '284a4084111f6c8afdf114befd4dfa0720d74f2b1e661f8c6518a54f9c0ad140'],
  ['app/src/main/java/io/legado/app/exception/NoStackTraceException.kt', 'd9d91f93c5bd189de2f22bc15d5ffa4e9873e41a7cd0546e92cc5b57afa38b10'],
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, CASE_ID + '/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/' + CASE_ID + '/closure')) {
  fail('闭包路径不在 refs 下或不含 ' + CASE_ID + '/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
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
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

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
          let value = line.slice(eq + 1).trim();
          if (value.startsWith("'") && value.endsWith("'")) value = JSON.stringify(value.slice(1, -1));
          return '  ' + key + ': ' + value + ',';
        }
        return '  ' + line + ': ' + JSON.stringify(line) + ',';
      });
    return 'export const ' + name + ' = {\n' + entries.join('\n') + '\n};';
  });
}

function toRunnable(text) {
  return text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, spec) => {
    let next = spec;
    if (next.endsWith('.ets')) next = next.slice(0, -4) + '.ts';
    else if (!next.endsWith('.ts')) next += '.ts';
    return pre + q + next + q;
  });
}

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });

// AppConst 的 UA_NAME 来自既有单源 help/http/HttpClientInterceptors.ets；重放只替换该 import 为同值单行模块。
const httpFile = readFileSync(resolve(SELF_ROOT, 'entry/src/main/ets/help/http/HttpClientInterceptors.ets'), 'utf8');
const uaMatch = /export const UA_NAME: string = '([^']+)';/.exec(httpFile);
if (!uaMatch) fail('help/http/HttpClientInterceptors.ets 找不到 UA_NAME 字面量');
if (uaMatch[1] !== 'User-Agent') fail('UA_NAME 值与上游 AppConst.UA_NAME 不一致：' + uaMatch[1]);
const stubsDir = resolve(tree, 'entry/src/main/ets/__stubs');
mkdirSync(stubsDir, { recursive: true });
writeFileSync(resolve(stubsDir, '__ua_name.ts'), 'export const UA_NAME: string = ' + JSON.stringify(uaMatch[1]) + ';\n', 'utf8');
// help 批 H6：AppConst 改引 canonical help/update/AppReleaseInfo.ets#AppVariant → 重放树补其依赖的 deviceInfo 同形替身。
writeFileSync(resolve(stubsDir, '__device_info.ts'), [
  '// 重放边界替身：@ohos.deviceInfo（AppReleaseInfo 默认 supportedAbis 读 abiList）。',
  "const deviceInfo = { abiList: 'arm64-v8a' };",
  'export default deviceInfo;',
  '',
].join('\n'), 'utf8');
writeFileSync(resolve(stubsDir, '__perf_stub.ts'), [
  '// 重放边界替身：@kit.PerformanceAnalysisKit 的 hilog（AppLog 只打日志，重放侧静默）。',
  'export const hilog = {',
  '  info(domain: number, tag: string, format: string, message: string): void {},',
  '  warn(domain: number, tag: string, format: string, message: string): void {},',
  '  error(domain: number, tag: string, format: string, message: string): void {},',
  '};',
  '',
].join('\n'), 'utf8');

const PRODUCT_FILES = [
  'entry/src/main/ets/service/SystemTtsSpeechWindow.ets',
  'entry/src/main/ets/constant/AppConst.ets',
  'entry/src/main/ets/constant/EventBus.ets',
  'entry/src/main/ets/exception/NoBooksDirException.ets',
  'entry/src/main/ets/exception/NoStackTraceException.ets',
  'entry/src/main/ets/receiver/NetworkChangedListener.ets',
  'entry/src/main/ets/receiver/TimeBatteryReceiver.ets',
  'entry/src/main/ets/utils/AppEventBus.ets',
  'entry/src/main/ets/utils/AppLog.ets',
  'entry/src/main/ets/help/update/AppReleaseInfo.ets',
];
for (const rel of PRODUCT_FILES) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('产品文件缺失：' + rel);
  let text = readFileSync(from, 'utf8');
  if (rel === 'entry/src/main/ets/constant/AppConst.ets') {
    text = text.replace("from '../help/http/HttpClientInterceptors'", "from '../__stubs/__ua_name'");
  }
  if (rel === 'entry/src/main/ets/help/update/AppReleaseInfo.ets') {
    text = text.replace("from '@ohos.deviceInfo'", "from '../../__stubs/__device_info'");
  }
  if (rel === 'entry/src/main/ets/utils/AppLog.ets') {
    text = text.replace("from '@kit.PerformanceAnalysisKit'", "from '../__stubs/__perf_stub'");
  }
  if (rel === 'entry/src/main/ets/utils/AppEventBus.ets') {
    // node strip-types 要求类型导入带 type 标记：AppEventBus 以 value import 引入类型 AppEventType，重放侧拆开。
    text = text.replace('import { EventBus, AppEventType as EventBusEventType } from ', 'import { EventBus } from ');
    text = text.replace('export type AppEventType = EventBusEventType;', 'export type AppEventType = string;');
  }
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, deEnum(toRunnable(text)), 'utf8');
}
process.stdout.write(JSON.stringify({ ok: true, pins: PINS.length, closure, tree }) + '\n');
