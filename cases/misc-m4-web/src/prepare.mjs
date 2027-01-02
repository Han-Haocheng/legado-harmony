#!/usr/bin/env node
// cases/misc-m4-web/src/prepare.mjs —— 其余逻辑根批 M-4（#741，B 档 5 件：AssetsWeb / 3 个 WebSocket / KtorServer）
// 准备阶段：
//   1) 产品依赖显式钉（成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 5 个目标 Kotlin 文件 + harness/Main.kt（从 pin commit git show 读 blob，逐文件 sha256 断言，
//      就位到 refs/misc-m4-web/closure）；
//   3) 产品重放树 cases/misc-m4-web/.tmp/tree：把被测产品 .ets 与重放依赖转成 .ts；
//      边界 import 映射到 .tmp/tree/entry/src/main/ets/__stubs/*（replay-stubs/ 拷贝）。
// fail-closed：产品钉漂移、pin commit 读不到或 sha 不符、被测文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { spawnSync } from 'node:child_process';
import { dirname, posix, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'misc-m4-web';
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
  ['entry/src/main/ets/web/utils/AssetsWeb.ets', 'e12dfa65c150cf3d73b65fb19ae4c60a7a7b3a7e658b4a4da029ffc83e91aea1'],
  ['entry/src/main/ets/web/socket/WebSocketSession.ets', '81284b8894d38dfca0287ffea2399c39581510211b9fe36c4195328b7d085152'],
  ['entry/src/main/ets/web/socket/WebSocketProtocol.ets', '82563c347f6399cc5be33eae7f44ea8593b8e92ffa8be8dfbe8de635a7f60d78'],
  ['entry/src/main/ets/web/socket/BookSourceDebugWebSocket.ets', 'c39e289a1018f1f91ab932e9107612d1cc850aa7203a1ee85d4ea9ccd3e7054c'],
  ['entry/src/main/ets/web/socket/RssSourceDebugWebSocket.ets', 'f8e172c591c7984e908e0f102186df7835c9593326613d8fab306be10b3c0af9'],
  ['entry/src/main/ets/web/socket/BookSearchWebSocket.ets', '5080a18921dca94aa247dc242690370aa370e34a60499bb3b017158769e66614'],
  ['entry/src/main/ets/web/HttpServer.ets', 'c3c569835949c8a4d2a87c47c6b217865aceb1d34b4436579d88ac845fc5624a'],
  ['entry/src/main/ets/web/KtorServer.ets', 'f6856ba7b3e53b9de8a166d68e360e102196adca2a09bb531c6a9e0f877229c5'],
  ['entry/src/main/ets/service/WebService.ets', '0c3bd5e63f50611cd45ae0b1c3e52461fcd71682dcc5ce4afb9771f08ab59146'],
  ['entry/src/main/ets/utils/GsonExtensions.ets', '9a18f3d4e67ac34cc34960da300d517006821a5c9bcbad143b9ace466149cad7'],
  ['entry/src/main/ets/utils/StringExtensions.ets', 'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
  ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
  ['entry/src/main/ets/utils/EncoderUtils.ets', 'b48b281ee4d778c311bd069e6bb8c57ea1d19318a3ed452c3698c414d5fbadaf'],
  ['entry/src/main/ets/utils/kt/KtText.ets', '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
  ['entry/src/main/ets/utils/AppLog.ets', '0b6d9853306690e82390bf74da99458f3519d6bf93b9a5a8dfa090e0a174a382'],
  ['entry/src/main/ets/api/ReturnData.ets', 'f8aae973d96310312566824e6e823ab5941b205e716869392b252b74ab5489e5'],
  ['entry/src/main/ets/constant/LocalPreferenceKeys.ets', '0e4d68f1e58a94362c43dfe39ad70861aa76e7ecb5260685828694a59db066fb'],
  ['entry/src/main/ets/domain/model/BookSearchScope.ets', 'a7af2d66e0b2d1ae6ac1e9f8f4a9fff13a5d2076f01a44e9650606f4f2772e19'],
  ['entry/src/main/ets/domain/model/MatchMode.ets', '45d5ebdfb3f56b31e6e2d8e558851dd5b2b1057dc835958f2e1be662b63a223c'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/web/utils/AssetsWeb.kt', 'bd36fd699e5c3ac89b6a15bd989b0d1183b134b788a06252fc9d0eb7cfcdf5bd'],
  ['app/src/main/java/io/legado/app/web/socket/BookSourceDebugWebSocket.kt', 'e954583ae974b1c1cf0b339885b98419bc70ed6c9cf18608373bb5e2f44cfb88'],
  ['app/src/main/java/io/legado/app/web/socket/RssSourceDebugWebSocket.kt', '1610c08c5fe5acc29b92579927c81841d1041491be9c8adf37497de114e682c9'],
  ['app/src/main/java/io/legado/app/web/socket/BookSearchWebSocket.kt', '7562dad61587ddfbf7ac12ae3c5634117f1f7a52ebaa163ba95e9dad92f273fe'],
  ['app/src/main/java/io/legado/app/web/KtorServer.kt', '0b1d2d9bd2aa8a7e5dda50d1d01bf37c4fc2c025f469b027d7f94c56078bd041'],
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

// ---------------- 重放树 ----------------
const ETS_PREFIX = 'entry/src/main/ets/';
const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const STUB_TARGETS = new Map([
  ['di/AppModule', '__stubs/app_module.ts'],
  ['model/Debug', '__stubs/debug.ts'],
  ['help/coroutine/Coroutine', '__stubs/coroutine.ts'],
  ['domain/usecase/SearchBooksUseCase', '__stubs/search_usecase.ts'],
  ['service/WebService', '__stubs/web_service.ts'],
  ['api/controller/BookController', '__stubs/controllers.ts'],
  ['api/controller/BookSourceController', '__stubs/controllers.ts'],
  ['api/controller/RssSourceController', '__stubs/controllers.ts'],
  ['api/controller/ReplaceRuleController', '__stubs/controllers.ts'],
]);
const KIT_TARGETS = new Map([
  ['@kit.ArkTS', '__stubs/kit_arkts.ts'],
  ['@kit.NetworkKit', '__stubs/kit_network.ts'],
  ['@kit.BasicServicesKit', '__stubs/kit_basic.ts'],
  ['@kit.PerformanceAnalysisKit', '__stubs/kit_perf.ts'],
  ['@kit.CoreFileKit', '__stubs/kit_corefile.ts'],
]);
const REAL_FILES = [
  'web/utils/AssetsWeb.ets',
  'web/socket/WebSocketSession.ets',
  'web/socket/WebSocketProtocol.ets',
  'web/socket/BookSourceDebugWebSocket.ets',
  'web/socket/RssSourceDebugWebSocket.ets',
  'web/socket/BookSearchWebSocket.ets',
  'web/HttpServer.ets',
  'web/KtorServer.ets',
  'utils/Charsets.ets',
  'utils/EncoderUtils.ets',
  'utils/GsonExtensions.ets',
  'utils/StringExtensions.ets',
  'utils/kt/KtText.ets',
  'utils/AppLog.ets',
  'api/ReturnData.ets',
  'constant/LocalPreferenceKeys.ets',
  'domain/model/BookSearchScope.ets',
  'domain/model/MatchMode.ets',
];

function rewriteImports(text, fileRel) {
  const fileDir = posix.dirname(fileRel);
  const importRe = /(^|\n)(import\s+[\s\S]*?from\s+)(['"])([^'"]+)\3;/g;
  return text.replace(importRe, (full, lead, head, q, spec) => {
    if (/^import\s+type\s/.test(head)) {
      return full;
    }
    let target;
    if (spec.startsWith('@kit.')) {
      target = KIT_TARGETS.get(spec);
      if (target === undefined) fail('未登记的 @kit import: ' + spec + ' in ' + fileRel);
    } else if (spec.startsWith('.')) {
      const resolved = posix.normalize(posix.join(fileDir, spec));
      if (!resolved.startsWith(ETS_PREFIX)) fail('相对 import 越出 ets 根: ' + spec + ' in ' + fileRel);
      const relEts = resolved.slice(ETS_PREFIX.length).replace(/\.ets$/, '').replace(/\.ts$/, '');
      target = STUB_TARGETS.get(relEts);
      if (target === undefined) target = relEts + '.ts';
    } else {
      fail('未知 import specifier: ' + spec + ' in ' + fileRel);
    }
    const targetAbs = ETS_PREFIX + target;
    let rel = posix.relative(fileDir, targetAbs);
    if (!rel.startsWith('.')) rel = './' + rel;
    return lead + head + q + rel + q + ';';
  });
}

const treeFiles = [];
for (const rel of REAL_FILES) {
  const from = resolve(SELF_ROOT, ETS_PREFIX + rel);
  if (!existsSync(from)) fail('产品文件缺失：' + rel);
  const text = readFileSync(from, 'utf8');
  const outRel = ETS_PREFIX + rel.replace(/\.ets$/, '.ts');
  const outAbs = resolve(tree, outRel);
  mkdirSync(dirname(outAbs), { recursive: true });
  writeFileSync(outAbs, rewriteImports(text, outRel), 'utf8');
  treeFiles.push(outRel);
}
const stubSrcDir = resolve(CASE_DIR, 'replay-stubs');
for (const name of readdirSync(stubSrcDir).sort()) {
  const outAbs = resolve(tree, ETS_PREFIX + '__stubs', name);
  mkdirSync(dirname(outAbs), { recursive: true });
  copyFileSync(resolve(stubSrcDir, name), outAbs);
  treeFiles.push(ETS_PREFIX + '__stubs/' + name);
}

// 校验：tree 内每个非 type-only 的相对 import 目标都存在（fail-closed，避免重放期 ERR_MODULE_NOT_FOUND）
for (const rel of treeFiles) {
  const text = readFileSync(resolve(tree, rel), 'utf8');
  const re = /(^|\n)(import\s+[\s\S]*?from\s+)(['"])([^'"]+)\3;/g;
  for (const m of text.matchAll(re)) {
    if (/^import\s+type\s/.test(m[2])) continue;
    const spec = m[4];
    if (spec.startsWith('node:')) continue;
    if (!spec.startsWith('.')) fail('tree 内残留裸 import: ' + spec + ' in ' + rel);
    const target = posix.normalize(posix.join(posix.dirname(rel), spec));
    if (!existsSync(resolve(tree, target))) fail('import 目标缺失: ' + spec + ' in ' + rel);
  }
}
process.stdout.write(JSON.stringify({ ok: true, pins: PINS.length, closure, tree, treeFiles: treeFiles.length }) + '\n');
