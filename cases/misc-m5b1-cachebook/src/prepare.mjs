#!/usr/bin/env node
// cases/misc-m5b1-cachebook/src/prepare.mjs —— 其余逻辑根批 M-5b-1（#757，B 档 2 件：
//   model/CacheBook.kt(855) + service/CacheBookService.kt(636)）准备阶段：
//   1) 上游闭包 = pin 2e2c63c3 的 2 个目标 Kotlin 文件 + 6 个纯 Kotlin 依赖（model/cache 4 件、
//      constant/IntentAction、constant/NotificationId、domain/model/CacheableBook）+ harness/Main.kt
//      （从 pin commit 用 git show 读 blob，逐文件 sha256 断言）；
//   2) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   3) 产品重放树 cases/misc-m5b1-cachebook/.tmp/tree：被测产品 .ets 与真实 .ets 依赖转成 .ts；
//      边界 import 映射到 .tmp/tree/entry/src/main/ets/__stubs/*（replay-stubs/ 拷贝 + prepare 生成的 __strings）。
// fail-closed：产品钉漂移、pin commit 读不到或 sha 不符、被测文件缺失、字符串资源口径漂移都 exit 2。
// --closure-only：只建上游闭包（迭代 Kotlin golden 用），不校验产品钉/不建重放树。
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { dirname, join, posix, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'misc-m5b1-cachebook';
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

const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/model/CacheBook.kt', '8d9b8e61d2c0d062bbf8f20177c0cf2e8594a997f0cad1297eea2682cb0d12ee'],
  ['app/src/main/java/io/legado/app/service/CacheBookService.kt', 'c285181ff6ef4201a5c2b0376db48fe6bc0b8cfc8281a908c03ae9c5cae815e0'],
  ['app/src/main/java/io/legado/app/model/cache/CacheDownloadModels.kt', 'ae06407c8794039c24d4139cb4990d8b052c3a92071fa6b1681a3d1a80f2a8b4'],
  ['app/src/main/java/io/legado/app/model/cache/CacheDownloadStateStore.kt', '095eacda3facacbf138ea8cec5352a11096552bff8491ee24128cf688cc3730b'],
  ['app/src/main/java/io/legado/app/model/cache/ExplicitCacheBookFifo.kt', '5d3ea20278974290dce03025f71c631fdd53d6b4da622078a8757cb3f8825b17'],
  ['app/src/main/java/io/legado/app/model/cache/CacheDownloadAdmissionQueue.kt', '2a8ec8ade8b740432dd335e9eb32088807597cd9e6ab7e373e5b79db283549d7'],
  ['app/src/main/java/io/legado/app/constant/IntentAction.kt', '07e2fa7a4d1755592a24b4341f924ae8d42e05001c34425b0a4ae6d353c94780'],
  ['app/src/main/java/io/legado/app/constant/NotificationId.kt', '60fcad362f269041d736a1374404c9a093ca6dfaa66ccf870504d7d93a2446ed'],
  ['app/src/main/java/io/legado/app/domain/model/CacheableBook.kt', 'b2ce24426473cff1907e466731838431217d79d63547387be54eb96b7c1fe7ff'],
];

const refsRoot = resolve(refs);
const closure = resolve(refsRoot, CASE_ID + '/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/' + CASE_ID + '/closure')) {
  fail('闭包路径不在 refs 下或不含 ' + CASE_ID + '/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
assertUpstreamPin(UPSTREAM);
for (const [entry, want] of UPSTREAM_FILES) {
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + entry], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + entry + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const got = sha256(blob.stdout);
  if (got !== want) fail('上游文件 sha256 与 pin 期望不符：' + entry + ' 实际 ' + got + ' 期望 ' + want);
  const target = resolve(closure, entry);
  mkdirSync(dirname(target), { recursive: true });
  // 写入闭包时去掉行尾空白（上游空行带缩进，会触发 CI git diff --check）；sha 断言仍按上游 blob 原文。
  writeFileSync(target, blob.stdout.replace(/[ \t]+$/gm, ''), 'utf8');
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

if (args.includes('--closure-only')) {
  process.stdout.write(JSON.stringify({ ok: true, closureOnly: true, closure }) + '\n');
  process.exit(0);
}

const PINS = [
  ['entry/src/main/ets/model/CacheBook.ets', '1c8a09a32f03e35bacf63cd08fb6c6c061d2b0a5aa2a6e808e57e97404676ceb'],
  ['entry/src/main/ets/service/CacheBookService.ets', 'ad3404b1aebd8d840a39d71c2f2d0e1042611de546f754eae3f5d4361b342393'],
  ['entry/src/main/ets/model/cache/CacheDownloadModels.ets', '6eeac905d124b3a213b4a13856a1e68dccfbd947544431fb401c33d699aa7a83'],
  ['entry/src/main/ets/model/cache/CacheDownloadStateStore.ets', 'ee8aa59a976dfb46231d94aaabb385581d265106e99a3309ef13f6d872ef1a16'],
  ['entry/src/main/ets/model/cache/ExplicitCacheBookFifo.ets', '52bda2d12b66da050db08e5255ffc212e7c7c1407a247ff4ad0e1c7953beb52c'],
  ['entry/src/main/ets/model/cache/CacheDownloadAdmissionQueue.ets', '784df752b099a647ab1f2b57feea177c778c51f0e73bc20cb2666b52383df660'],
  ['entry/src/main/ets/constant/IntentAction.ets', '0deb55cd0980cd0ff72c3c8b3404d667171bca58d46555d3c295c34dd7cd5d87'],
  ['entry/src/main/ets/constant/NotificationId.ets', 'd1867622cd139822db5d0501e58e083e15b1432471b52df0a8f03cb21ace7ea8'],
  ['entry/src/main/ets/constant/AppConst.ets', 'ece16d693acbde3647a59ef9587b3d77ac4f935bcfbd34e4521544097791797b'],
  ['entry/src/main/ets/help/update/AppReleaseInfo.ets', 'ee4e94989c56d2453b84956cb2826a139c03a2fb16c535191e209302b34b1fae'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });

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

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const ETS_PREFIX = 'entry/src/main/ets/';
const stubsDir = resolve(tree, ETS_PREFIX, '__stubs');
mkdirSync(stubsDir, { recursive: true });
// help 批 H6：AppConst 改引 canonical help/update/AppReleaseInfo.ets#AppVariant → 重放树补其依赖的 deviceInfo 同形替身。
writeFileSync(resolve(stubsDir, '__device_info.ts'), "const deviceInfo = { abiList: 'arm64-v8a' };\nexport default deviceInfo;\n", 'utf8');

// ---- 字符串资源口径：与产品 string.json 的英文资源值一致性校验，生成 __strings.ts ----
const STRING_KEYS = {
  cancel: 'Cancel',
  service_starting: 'Starting service',
  offline_cache: 'Offline cache',
  error_no_source: 'No source',
  error_get_book_info: 'Failed to obtain book information',
  error_get_chapter_list: 'Failed to obtain chapters list',
};
const stringsJson = JSON.parse(readFileSync(resolve(SELF_ROOT, 'entry/src/main/resources/base/element/string.json'), 'utf8'));
const actualStrings = {};
for (const entry of stringsJson.string) {
  if (Object.prototype.hasOwnProperty.call(STRING_KEYS, entry.name)) {
    actualStrings[entry.name] = entry.value;
  }
}
for (const [key, want] of Object.entries(STRING_KEYS)) {
  if (actualStrings[key] !== want) {
    fail('string.json 的 ' + key + ' 与替身口径不一致：实际 ' + JSON.stringify(actualStrings[key]) + ' 期望 ' + JSON.stringify(want));
  }
}
writeFileSync(resolve(stubsDir, '__strings.ts'), 'export const SERVICE_STRINGS: Record<string, string> = ' + JSON.stringify(STRING_KEYS, null, 2) + ';\n', 'utf8');

// ---- 重放树：真实产品文件（相对 import 改 .ts、纯值 enum 展开） ----
const REWRITE_IMPORTS = new Map([
  ['data/entities/Book', '../__stubs/entities'],
  ['data/entities/BookChapter', '../__stubs/entities'],
  ['data/entities/BookSource', '../__stubs/entities'],
  ['model/CacheBookModel', '../__stubs/cache_book_model'],
  ['utils/AppLog', '../__stubs/app_log'],
  ['model/webBook/WebBook', '../__stubs/web_book'],
  ['help/book/BookExtensions', '../__stubs/book_extensions'],
  ['help/http/HttpClientInterceptors', '../__stubs/__ua_name'],
]);
const REAL_FILES = [
  'model/CacheBook.ets',
  'service/CacheBookService.ets',
  'model/cache/CacheDownloadModels.ets',
  'model/cache/CacheDownloadStateStore.ets',
  'model/cache/ExplicitCacheBookFifo.ets',
  'model/cache/CacheDownloadAdmissionQueue.ets',
  'constant/IntentAction.ets',
  'constant/NotificationId.ets',
  'constant/AppConst.ets',
  'help/update/AppReleaseInfo.ets',
  'exception/NoStackTraceException.ets',
];
/** node strip-types 要求类型导入带 type 标记：接口名在运行时不存在，重放树里拆成 type-only import */
const TYPE_ONLY_FIXES = new Map([]);

function rewriteImports(text, fileRel) {
  const fileDir = posix.dirname(ETS_PREFIX + fileRel);
  return text.replace(/(^|\n)(import\s+[\s\S]*?from\s+)(['"])([^'"]+)\3;/g, (full, lead, head, q, spec) => {
    if (/^import\s+type\s/.test(head)) return full;
    let target;
    if (spec === '@ohos.deviceInfo') {
      target = ETS_PREFIX + '__stubs/__device_info.ts';
    } else if (spec.startsWith('.')) {
      const resolved = posix.normalize(posix.join(fileDir, spec));
      if (!resolved.startsWith(ETS_PREFIX)) fail('相对 import 越出 ets 根: ' + spec + ' in ' + fileRel);
      const relEts = resolved.slice(ETS_PREFIX.length);
      const key = relEts.replace(/\.(ets|ts)$/, '');
      const mapped = REWRITE_IMPORTS.get(key);
      if (mapped !== undefined) {
        target = ETS_PREFIX + mapped.replace(/^\.\.\//, '') + '.ts';
      } else {
        target = ETS_PREFIX + key + '.ts';
      }
    } else {
      fail('未知 import specifier: ' + spec + ' in ' + fileRel);
    }
    let rel = posix.relative(fileDir, target);
    if (!rel.startsWith('.')) rel = './' + rel;
    return lead + head + q + rel + q + ';';
  });
}
for (const rel of REAL_FILES) {
  const from = resolve(SELF_ROOT, ETS_PREFIX + rel);
  if (!existsSync(from)) fail('产品文件缺失：' + rel);
  let text = readFileSync(from, 'utf8');
  text = rewriteImports(text, rel);
  for (const [find, replace] of TYPE_ONLY_FIXES.get(rel) ?? []) {
    if (!text.includes(find)) fail('type-only import 改写未命中：' + rel + ' :: ' + find);
    text = text.split(find).join(replace);
  }
  const to = resolve(tree, ETS_PREFIX + rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, deEnum(text), 'utf8');
}
// ---- replay-stubs 拷贝到 __stubs ----
const replayDir = resolve(CASE_DIR, 'replay-stubs');
for (const name of readdirSync(replayDir)) {
  if (!name.endsWith('.ts')) continue;
  const raw = readFileSync(resolve(replayDir, name), 'utf8');
  const fixed = raw.replace(/from '(\.\/[^']+)'/g, (full, spec) => {
    return "from '" + (spec.endsWith('.ts') ? spec : spec + '.ts') + "'";
  });
  writeFileSync(resolve(stubsDir, name), fixed, 'utf8');
}
process.stdout.write(JSON.stringify({ ok: true, pins: PINS.length, closure, tree }) + '\n');
