#!/usr/bin/env node
// cases/misc-m5a-logic-roots/src/prepare.mjs —— 其余逻辑根批 M-5a（#749，B 档 3 件：
//   service/BookSourceCheckService.kt / service/playback/PlaybackCapsuleGatewayAdapter.kt / base/BaseRuleViewModel.kt）准备阶段：
//   1) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 3 个目标 Kotlin 文件 + 12 个纯 Kotlin 依赖（PlaybackCapsuleState/Gateway/
//      BookSourceCheckGateway/UseCases/EventBus/Status/AppConst/IntentAction/NotificationId/IntentData/
//      ImportState/ListUiState）+ harness/Main.kt（从 pin commit 用 git show 读 blob，逐文件 sha256 断言）；
//   3) 产品重放树 cases/misc-m5a-logic-roots/.tmp/tree：被测产品 .ets 与重放依赖转成 .ts；
//      边界 import 映射到 .tmp/tree/entry/src/main/ets/__stubs/*（replay-stubs/ 拷贝 + prepare 生成的 __ua_name/__strings）。
// fail-closed：产品钉漂移、pin commit 读不到或 sha 不符、被测文件缺失、字符串资源口径漂移都 exit 2。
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
const CASE_ID = 'misc-m5a-logic-roots';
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
  ['entry/src/main/ets/service/BookSourceCheckService.ets', '8b331fb3a1bd9238be938ecf83e68ee2a0cde4242e1afa83babe3ebe9252b23f'],
  ['entry/src/main/ets/service/playback/PlaybackCapsuleGatewayAdapter.ets', '505eabee8d4bf5a504bff8a3f0573885fb7e4d67937cc7dc422edab00c7d0e4e'],
  ['entry/src/main/ets/base/BaseRuleViewModel.ets', '6c0c39e9ff54769212f45ea399ef372c597d0375ba1f26677a69bd56b8722862'],
  ['entry/src/main/ets/ui/widget/components/importComponents/ImportState.ets', '1c17e069b6aec106fd0ebdf90bb34a3f6bd7d52908f9a4413e849fcab307c732'],
  ['entry/src/main/ets/domain/model/PlaybackCapsuleState.ets', '4212e39e5b5a3f9d068ec88eae65fdde7cac543b87984baee63bffad77f78eb0'],
  ['entry/src/main/ets/domain/gateway/PlaybackCapsuleGateway.ets', '1dc160c6d6ec8e9b288db3e8d2a30c9b3ad7e51dd642d8e4a5299c5b8b7cf095'],
  ['entry/src/main/ets/domain/gateway/BookSourceCheckGateway.ets', 'e8541a6689c4d770a75c680d8d768e0d50610df6c5db17c46f8145d7dcc0e23f'],
  ['entry/src/main/ets/domain/usecase/BookSourceCheckUseCases.ets', '2534b445d88713a07d22b69cc243f8b284980628c1a7a42a47f890aaf1afbc6a'],
  ['entry/src/main/ets/help/IntentData.ets', 'f5ece93791bcfc583dbb70ab156d18da2ab1546ced97e546b930dc9269619be3'],
  ['entry/src/main/ets/constant/AppConst.ets', 'ece16d693acbde3647a59ef9587b3d77ac4f935bcfbd34e4521544097791797b'],
  ['entry/src/main/ets/help/update/AppReleaseInfo.ets', 'ee4e94989c56d2453b84956cb2826a139c03a2fb16c535191e209302b34b1fae'],
  ['entry/src/main/ets/utils/StringExtensions.ets', 'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
  ['entry/src/main/ets/utils/kt/KtText.ets', '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
  ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
  ['entry/src/main/ets/model/audio/ReadAloudSessionStore.ets', '3c7db60a26718686cdc235d0b0e1dddaa76b505e6eab11cb8fda4811a5bbba76'],
  ['entry/src/main/ets/model/audio/ReadAloudTypes.ets', '1c074a1610c6af3ec30e6797612a3981f893302bf84117fce3d8acc6bf4b0af7'],
  ['entry/src/main/ets/help/config/settings/SettingsEnums.ets', '286abcf4a230d31e95459a6f925dfc8a7beaaacd07f89b812f7188169d5b478d'],
  ['entry/src/main/ets/domain/model/readaloud/ReadAloudSpeechModels.ets', '12f130890ff17dd660e335137a0e25355fda1c24e9ab75957a82aa3d1d7f4c2e'],
  ['entry/src/main/ets/help/http/HttpClientInterceptors.ets', 'df4c5bfeee88b4ba36e3a069cffe15333660a1319d4a66e2d7978809c351b91c'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/service/BookSourceCheckService.kt', '38f0eadb4dddc18afdd8582c9a74e27e4fc05b22244cde92be061e6cf4edccfb'],
  ['app/src/main/java/io/legado/app/service/playback/PlaybackCapsuleGatewayAdapter.kt', 'ba40a5b2b60804d8485b4ca84babf3832e1b567b47347d9e069733da76c0cf9c'],
  ['app/src/main/java/io/legado/app/base/BaseRuleViewModel.kt', '08fe3c70987bb7bc5e40b9ad723cc31c278e9a728eabe58a3ef86ec40c3a99ff'],
  ['app/src/main/java/io/legado/app/domain/model/PlaybackCapsuleState.kt', '59588f315bed1892c55eafcff197c6bdb8cc3f17ee101f01ae20d3f798153a8c'],
  ['app/src/main/java/io/legado/app/domain/gateway/PlaybackCapsuleGateway.kt', '5b3d1d15503767b408911ba9cbb8ab0cb6d80a17fc1eb135486bae7568445ca5'],
  ['app/src/main/java/io/legado/app/domain/usecase/BookSourceCheckUseCases.kt', 'c70053de40fdf5217720586406dc59157bd6c95a8edd2cbee1f87109543f60e0'],
  ['app/src/main/java/io/legado/app/domain/gateway/BookSourceCheckGateway.kt', '52cb1fcf5100ab31ee10e5488042746d143eeb211b552df99f7572c7000ee89a'],
  ['app/src/main/java/io/legado/app/constant/EventBus.kt', '284a4084111f6c8afdf114befd4dfa0720d74f2b1e661f8c6518a54f9c0ad140'],
  ['app/src/main/java/io/legado/app/constant/Status.kt', 'cab65328b2724a2a6402a5d842c3f6d2b7bda6831a588f0acdf8cb09f5d71b4b'],
  ['app/src/main/java/io/legado/app/constant/AppConst.kt', 'b12edd6512672e3021527c04a5d4e6bc211c49a053df13379394f62bb602024b'],
  ['app/src/main/java/io/legado/app/constant/IntentAction.kt', '07e2fa7a4d1755592a24b4341f924ae8d42e05001c34425b0a4ae6d353c94780'],
  ['app/src/main/java/io/legado/app/constant/NotificationId.kt', '60fcad362f269041d736a1374404c9a093ca6dfaa66ccf870504d7d93a2446ed'],
  ['app/src/main/java/io/legado/app/help/IntentData.kt', '43e15eb2a615130bf818143ad7982785ee494dc48189ee100b391afa7421284e'],
  ['app/src/main/java/io/legado/app/ui/widget/components/importComponents/ImportState.kt', '0e59baf28bab0ff97c3e7d61efbbf5b253b675041a674abdcdc317a994bf3245'],
  ['app/src/main/java/io/legado/app/ui/widget/components/list/ListUiState.kt', '9de9ec9feab916ea5ee70072594ab02f40be6343ecd302b9ab8c6d1ab383206f'],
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

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const ETS_PREFIX = 'entry/src/main/ets/';
const stubsDir = resolve(tree, ETS_PREFIX, '__stubs');
mkdirSync(stubsDir, { recursive: true });

// ---- 生成的边界模块：__ua_name / __strings ----
const httpFile = readFileSync(resolve(SELF_ROOT, 'entry/src/main/ets/help/http/HttpClientInterceptors.ets'), 'utf8');
const uaMatch = /export const UA_NAME: string = '([^']+)';/.exec(httpFile);
if (!uaMatch) fail('help/http/HttpClientInterceptors.ets 找不到 UA_NAME 字面量');
if (uaMatch[1] !== 'User-Agent') fail('UA_NAME 值与上游 AppConst.UA_NAME 不一致：' + uaMatch[1]);
writeFileSync(resolve(stubsDir, '__ua_name.ts'), 'export const UA_NAME: string = ' + JSON.stringify(uaMatch[1]) + ';\n', 'utf8');
// help 批 H6：AppConst 改引 canonical help/update/AppReleaseInfo.ets#AppVariant → 重放树补其依赖的 deviceInfo 同形替身。
writeFileSync(resolve(stubsDir, '__device_info.ts'), "const deviceInfo = { abiList: 'arm64-v8a' };\nexport default deviceInfo;\n", 'utf8');

const STRING_KEYS = {
  check_book_source: 'Check book sources',
  cancel: 'Cancel',
  progress_show: '%s Progress %d/%d',
  service_starting: 'Starting service',
  book_source_check_completed: 'Check completed: %d succeeded, %d failed',
  book_source_check_cancelled: 'Check stopped: %d succeeded, %d failed, %d cancelled',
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
    fail('string.json 的 ' + key + ' 与上游替身口径不一致：实际 ' + JSON.stringify(actualStrings[key]) + ' 期望 ' + JSON.stringify(want));
  }
}
writeFileSync(resolve(stubsDir, '__strings.ts'), 'export const SERVICE_STRINGS: Record<string, string> = ' + JSON.stringify(STRING_KEYS, null, 2) + ';\n', 'utf8');

// ---- 重放树：真实产品文件（相对 import 改 .ts、纯值 enum 展开） ----
const REWRITE_IMPORTS = new Map([
  ['help/http/HttpClientInterceptors', '../__stubs/__ua_name'],
  ['data/entities/Book', '../__stubs/book'],
  ['model/audio/AudioPlay', '../__stubs/audio_play'],
  ['model/audio/ReadAloud', '../__stubs/read_aloud'],
  ['service/audio/AudioPlayService', '../__stubs/audio_play_service'],
  ['service/audio/BaseReadAloudService', '../__stubs/base_read_aloud_service'],
  ['utils/AppEventBus', '../__stubs/event_bus'],
  ['ui/widget/components/ListScaffold', '../__stubs/list_ui_state'],
  ['data/repository/UploadRepository', '../__stubs/upload_repository'],
]);
const REAL_FILES = [
  'service/BookSourceCheckService.ets',
  'service/playback/PlaybackCapsuleGatewayAdapter.ets',
  'base/BaseRuleViewModel.ets',
  'ui/widget/components/importComponents/ImportState.ets',
  'domain/model/PlaybackCapsuleState.ets',
  'domain/gateway/PlaybackCapsuleGateway.ets',
  'domain/gateway/BookSourceCheckGateway.ets',
  'domain/usecase/BookSourceCheckUseCases.ets',
  'help/IntentData.ets',
  'constant/AppConst.ets',
  'utils/StringExtensions.ets',
  'utils/kt/KtText.ets',
  'utils/Charsets.ets',
  'model/audio/ReadAloudSessionStore.ets',
  'model/audio/ReadAloudTypes.ets',
  'help/config/settings/SettingsEnums.ets',
  'domain/model/readaloud/ReadAloudSpeechModels.ets',
  'help/update/AppReleaseInfo.ets',
  'exception/NoStackTraceException.ets',
];
/** node strip-types 要求类型导入带 type 标记：接口名在运行时不存在，重放树里拆成 type-only import */
const TYPE_ONLY_FIXES = new Map([
  ['service/BookSourceCheckService.ets', [
    ["import { BookSourceCheckGateway, BookSourceCheckState } from '../domain/gateway/BookSourceCheckGateway.ts';", "import type { BookSourceCheckGateway } from '../domain/gateway/BookSourceCheckGateway.ts';\nimport { BookSourceCheckState } from '../domain/gateway/BookSourceCheckGateway.ts';"],
  ]],
  ['domain/usecase/BookSourceCheckUseCases.ets', [
    ["import { BookSourceCheckGateway } from '../gateway/BookSourceCheckGateway.ts';", "import type { BookSourceCheckGateway } from '../gateway/BookSourceCheckGateway.ts';"],
  ]],
  ['service/playback/PlaybackCapsuleGatewayAdapter.ets', [
    ["import { PlaybackCapsuleGateway } from '../../domain/gateway/PlaybackCapsuleGateway.ts';", "import type { PlaybackCapsuleGateway } from '../../domain/gateway/PlaybackCapsuleGateway.ts';"],
  ]],
]);

function rewriteImports(text, fileRel) {
  const fileDir = posix.dirname(ETS_PREFIX + fileRel);
  return text.replace(/(^|\n)(import\s+[\s\S]*?from\s+)(['"])([^'"]+)\3;/g, (full, lead, head, q, spec) => {
    if (/^import\s+type\s/.test(head)) return full;
    let target;
    if (spec === '@kit.ArkTS') {
      target = ETS_PREFIX + '__stubs/kit_arkts.ts';
    } else if (spec === '@ohos.deviceInfo') {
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
