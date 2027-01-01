#!/usr/bin/env node
// cases/utils-u4-string-ext-convert/src/prepare.mjs —— utils 批 U4（字符串扩展/转换/配置/缓存/协程 5 文件）的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = 5 个目标文件 + AppPattern.kt（UPSTREAM.lock 的 pin commit 用 git show 读 blob，逐文件 sha256 断言），
//      就位到 ${refs}/utils-u4-string-ext-convert/closure；
//   3) harness/Main.kt 拷进闭包；android.* / splitties / FileUtils / kotlinx.coroutines / Coroutine 边界符号
//      只经 manual-extractions 内联注入（不在闭包内预置 stub）；
//   4) 把 5 个产品 .ets + Charsets + kt/KtText + InputStreamExtensions 转成 .ts 放进 cases/<id>/.tmp/tree，
//      两处平台边界替换：@kit.ArkTS util.TextDecoder → __kit_arkts.ts；TTSCacheUtils 的 FileUtils import
//      → __fileutils_recorder.ts（调用记录器，与 golden 的 FileUtils stub 同形）。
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
const CASE_ID = 'utils-u4-string-ext-convert';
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
    ['entry/src/main/ets/utils/StringExtensions.ets', 'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
    ['entry/src/main/ets/utils/ConvertExtensions.ets', 'e7ec1c451295b1575a5dcf24428f977609d7df54195af8467e116f59d9978417'],
    ['entry/src/main/ets/utils/ConfigurationExtensions.ets', 'dd5581c36f1506ffee33b6e1a5ddc2bc4b71485170e873321230b43a51ae0fc3'],
    ['entry/src/main/ets/utils/TTSCacheUtils.ets', '167cbcb4ddb10b1d731adf813d082d5d042fb945e05eac5adb2302dfaced7340'],
    ['entry/src/main/ets/utils/CoroutineExtensions.ets', '8cc39d5b941d345e36458a9af4a00b2a82d923b0e8874b1ba2db1a2e4b111eeb'],
    ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
    ['entry/src/main/ets/utils/kt/KtText.ets', '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
    ['entry/src/main/ets/utils/InputStreamExtensions.ets', 'ee87a32e0f4e8ea28a42483712d0b3fb9d1c251aeefef7d817101070b401e83e'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单）。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：5 个目标文件 + AppPattern.kt（pin commit 的 git blob + 逐文件 sha256 断言）。
const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/utils/StringExtensions.kt', 'fc780f508e12cfeddfcd6b91ff43ddab1f03103fbee5b627b5f3edb6b8edda01'],
  ['app/src/main/java/io/legado/app/utils/ConvertExtensions.kt', 'cbefa9380c48d41926c5183bbcfb2689739c5b40211c88433273bebe716dbbb8'],
  ['app/src/main/java/io/legado/app/utils/ConfigurationExtensions.kt', '61365440f8d9bb34a1ffe1be582bcb3921434a89730895acc8589a5fe3f2b7f9'],
  ['app/src/main/java/io/legado/app/utils/TTSCacheUtils.kt', '640fa8851e074ba11dc21a3f98c9a1e3f678b221a10842bbfbc04e67534f4460'],
  ['app/src/main/java/io/legado/app/utils/CoroutineExtensions.kt', '4ef0373fac41b760d800e12089ee0df11a80c68405785d781843391d2e64bbbd'],
  ['app/src/main/java/io/legado/app/constant/AppPattern.kt', '71feafedd85c06c25ab8f879d7bd4277109185ee2b8862e9dd4096383ebb28e1'],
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
  'entry/src/main/ets/utils/StringExtensions.ets',
  'entry/src/main/ets/utils/ConvertExtensions.ets',
  'entry/src/main/ets/utils/ConfigurationExtensions.ets',
  'entry/src/main/ets/utils/TTSCacheUtils.ets',
  'entry/src/main/ets/utils/CoroutineExtensions.ets',
  'entry/src/main/ets/utils/Charsets.ets',
  'entry/src/main/ets/utils/kt/KtText.ets',
  'entry/src/main/ets/utils/InputStreamExtensions.ets',
];
function toRunnable(text) {
  return text.replace(/^import (type )?\{ ([^}]+) \} from (['"])([^'"]+)\3;$/gm, (line, isType, names, quote, spec) => {
    let next = spec;
    if (spec.startsWith('.') && !/\.(ts|js)$/.test(spec)) {
      next = spec + '.ts';
    }
    return 'import ' + (isType ?? '') + '{ ' + names + ' } from ' + quote + next + quote + ';';
  });
}
function toReplayable(rel, text) {
  let out = text;
  if (rel === 'entry/src/main/ets/utils/Charsets.ets') {
    out = out.replace("from '@kit.ArkTS'", "from './__kit_arkts'");
  }
  if (rel === 'entry/src/main/ets/utils/TTSCacheUtils.ets') {
    out = out.replace("from './FileUtils'", "from './__fileutils_recorder'");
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
const kitStub = [
  '// Node 重放边界替身：@kit.ArkTS 的 util.TextDecoder（ArkTS 侧为系统模块）。',
  '// Charsets.ets 运行时只调用 util.TextDecoder.create(name, { ignoreBOM: true }).decodeToString(bytes)；',
  '// Node 全局 TextDecoder 提供同义 UTF-8 解码（ignoreBOM 保留 U+FEFF）。',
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
writeFileSync(resolve(tree, 'entry/src/main/ets/utils/__kit_arkts.ts'), kitStub, 'utf8');
const fileUtilsStub = [
  '// Node 重放边界替身：utils/FileUtils.ets 只被 TTSCacheUtils.clearTtsCache() 以 deleteByPath 调用。',
  '// 记录调用（与 golden 的 FileUtils stub 同形），不触碰真实文件系统。',
  'export const recordedCalls: string[] = [];',
  'export class FileUtils {',
  '  static deleteByPath(path: string, deleteRootDir: boolean = true): boolean {',
  "    recordedCalls.push(path + '|deleteRootDir=' + String(deleteRootDir));",
  '    return true;',
  '  }',
  '}',
  '',
].join('\n');
writeFileSync(resolve(tree, 'entry/src/main/ets/utils/__fileutils_recorder.ts'), fileUtilsStub, 'utf8');

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 8,
  tree,
  treeFiles: written.length + 2,
}) + '\n');
