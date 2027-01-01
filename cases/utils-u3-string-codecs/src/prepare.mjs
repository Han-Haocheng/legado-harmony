#!/usr/bin/env node
// cases/utils-u3-string-codecs/src/prepare.mjs —— utils 批 U3（字符串/编解码/输入探测 6 文件）的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = 6 个目标文件（UPSTREAM.lock 的 pin commit 用 git show 读 blob，逐文件 sha256 断言），
//      就位到 ${refs}/utils-u3-string-codecs/closure；
//   3) harness/Main.kt 拷进闭包；边界符号（android.* 两个类、Uri、Color、printOnDebug、String?.isJson）
//      只经 manual-extractions 内联注入（不在闭包内预置 stub）；
//   4) 把 6 个产品 .ets + Charsets + help/http/Zlib 转成 .ts 放进 cases/<id>/.tmp/tree，
//      一处平台边界（@kit.ArkTS 的 util.TextDecoder → 目录内 __kit_arkts.ts）替换；
//      供 src/scenarios.ts 直接跑产品真身（ETS 语义等价，不是 ArkTS 运行时等价）。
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
const CASE_ID = 'utils-u3-string-codecs';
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
    ['entry/src/main/ets/utils/StringUtils.ets', 'c4032ffb3918d77a0e6449de5e7091c80de506775c4c64a5746fd3e5d5e77973'],
    ['entry/src/main/ets/utils/EncoderUtils.ets', 'b48b281ee4d778c311bd069e6bb8c57ea1d19318a3ed452c3698c414d5fbadaf'],
    ['entry/src/main/ets/utils/InputStreamExtensions.ets', 'ee87a32e0f4e8ea28a42483712d0b3fb9d1c251aeefef7d817101070b401e83e'],
    ['entry/src/main/ets/utils/StringExtensions.ets', 'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
    ['entry/src/main/ets/utils/kt/KtText.ets', '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
    ['entry/src/main/ets/utils/JsURL.ets', 'aed9762baedd6abe96f1bf1fa1e104d1cc728e6840a0b27b7502e31e195aa4b2'],
    ['entry/src/main/ets/utils/IntentType.ets', '6047d97108d4abfc9bafa7a7538beb11486198b94d79b7bf22d84eacdacf50fa'],
    ['entry/src/main/ets/utils/RandomColor.ets', '68883264cb0e859b5bf116a8e702bb1b9d62c9d5e6fdfe5d4c2df2f786230713'],
    ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
    ['entry/src/main/ets/help/http/Zlib.ets', 'ecf2a978f29e6cb5a8cd4bdce2f4d6463e18035716163b8792841623c7ebaf15'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单）。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：6 个目标文件（pin commit 的 git blob + 逐文件 sha256 断言）。
const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/utils/StringUtils.kt', '9c8dd9d993b6809bac5e261568fd3fc82ceca6129806dd270571687521b3cd10'],
  ['app/src/main/java/io/legado/app/utils/EncoderUtils.kt', '7f0b671208ee55205f70a0b6c4b165237f473cc88d74f0c1c619d6f27260d61b'],
  ['app/src/main/java/io/legado/app/utils/InputStreamExtensions.kt', '428c9c97d75a83686beb9908cd983261dce9e264a9fdf63849d5d9558dfda5ab'],
  ['app/src/main/java/io/legado/app/utils/JsURL.kt', 'aef754a2a0cd146bf23b9c1634e59502823c9d752491e962f2054ac21df4798f'],
  ['app/src/main/java/io/legado/app/utils/IntentType.kt', '1226e28d642b9d71559b3a9e74ced6ae4d4c376be78a9b72e50fc201b5825f5d'],
  ['app/src/main/java/io/legado/app/utils/RandomColor.kt', '434f62b4a55b7adc56eb0892bc0c246fe0d0e1ce838c48adf0f4cb5df34dea98'],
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
  'entry/src/main/ets/utils/StringUtils.ets',
  'entry/src/main/ets/utils/EncoderUtils.ets',
  'entry/src/main/ets/utils/InputStreamExtensions.ets',
  'entry/src/main/ets/utils/StringExtensions.ets',
  'entry/src/main/ets/utils/kt/KtText.ets',
  'entry/src/main/ets/utils/JsURL.ets',
  'entry/src/main/ets/utils/IntentType.ets',
  'entry/src/main/ets/utils/RandomColor.ets',
  'entry/src/main/ets/utils/Charsets.ets',
  'entry/src/main/ets/help/http/Zlib.ets',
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

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 8,
  tree,
  treeFiles: written.length + 1,
}) + '\n');
