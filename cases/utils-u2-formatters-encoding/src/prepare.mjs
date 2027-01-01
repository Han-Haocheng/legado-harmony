#!/usr/bin/env node
// cases/utils-u2-formatters-encoding/src/prepare.mjs —— utils 批 U2（时间/异常/编码/BOM/UUID/导出 6 文件）的准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = 6 个目标文件，从 UPSTREAM.lock 的 pin commit 用 git show 读 blob（与上游工作副本 HEAD 解耦），
//      逐文件 sha256 断言，就位到 ${refs}/utils-u2-formatters-encoding/closure；
//   3) harness/Main.kt 拷进闭包；边界类型 BookExportSettings / BookExportSettingsGateway / GlobalContext
//      只经 manual-extractions 内联注入（不在闭包内预置 stub）；
//   4) 把 6 个产品 .ets + 其本地依赖（Charsets/MD5Utils/IOException）转成 .ts 放进 cases/<id>/.tmp/tree，
//      两处平台边界在重放树里换成目录内替身（@kit.ArkTS 的 util.TextDecoder / SettingsGateways）；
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
const CASE_ID = 'utils-u2-formatters-encoding';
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
    ['entry/src/main/ets/utils/ReadRecordTimeFormatter.ets', '92d2922ef1cf8df01c6ab9df7d9cdf1c588170b95e8190237556f65f933b9371'],
    ['entry/src/main/ets/utils/TimeUtils.ets', 'd9216ffee8bb48c68fdf45ba07a20807c3cb0c12ec4861087bbca5c0aaab1482'],
    ['entry/src/main/ets/utils/ThrowableExtensions.ets', '0839e65dd7d3b9fcbf3a5afed0f29bc325bcae93eca5eecf4674ffed8af4a1ce'],
    ['entry/src/main/ets/utils/Utf8BomUtils.ets', 'f5b1c9ad6d2473d705b08732b1757b9b15bf48f8fad3c423aee99a40df1ddb27'],
    ['entry/src/main/ets/utils/UuidExtensions.ets', 'bb5e2c00e82aced1664900d48179062d1e9409b98be4292f87fadaad824bd47a'],
    ['entry/src/main/ets/utils/CustomExportUtils.ets', '386b2dc6788c13c5b6185637adf44a0f6f4f99e6822e06b4242848d898db3d04'],
    ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
    ['entry/src/main/ets/utils/MD5Utils.ets', 'a667366a33d6e0f7f8eb6d8e5b49e2b6fa15dd138f68944bcfead98bf5e6ca54'],
    ['entry/src/main/ets/help/http/IOException.ets', 'a4586c1280b74cc450a52f1dee79b4bf648ea8dead89016f15335c7bfffd1e73'],
  ],
});

// 1) 上游 pin 校验（静态读 UPSTREAM.lock files: 清单），先于第一个写操作。
assertUpstreamPin(UPSTREAM);

// 2) 上游闭包：6 个目标文件（pin commit 的 git blob + 逐文件 sha256 断言）。
const UPSTREAM_FILES = [
  ['app/src/main/java/io/legado/app/utils/ReadRecordTimeFormatter.kt', 'be98e9c5180e3e5a8104e18c3d0767d678a56649c9412c36dc25dab957aa0f47'],
  ['app/src/main/java/io/legado/app/utils/TimeUtils.kt', '4d56fb4199275cfa7045973be7e656fb07db876ee5bf8b8433f4e78a1a4c1dd9'],
  ['app/src/main/java/io/legado/app/utils/ThrowableExtensions.kt', 'ec4cfe786997a21b1b1c83ad908880a8e39589e90b5751d8f35d6e72e2d2bd5d'],
  ['app/src/main/java/io/legado/app/utils/Utf8BomUtils.kt', '8884cbb57c7e760856b666c9e6d3bd9a9ad6d41dedac0a0a103ceb304fb7b60f'],
  ['app/src/main/java/io/legado/app/utils/UuidExtensions.kt', 'a1e344192a30ba8c39f655aa7514e666bc23f0b4c710d0b36f799c5661f0a1f6'],
  ['app/src/main/java/io/legado/app/utils/CustomExportUtils.kt', 'd4cd7523954216ec6eb7d45266373ff06dd01fd115fd13d8d6aff12214049323'],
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
  'entry/src/main/ets/utils/ReadRecordTimeFormatter.ets',
  'entry/src/main/ets/utils/TimeUtils.ets',
  'entry/src/main/ets/utils/ThrowableExtensions.ets',
  'entry/src/main/ets/utils/Utf8BomUtils.ets',
  'entry/src/main/ets/utils/UuidExtensions.ets',
  'entry/src/main/ets/utils/CustomExportUtils.ets',
  'entry/src/main/ets/utils/Charsets.ets',
  'entry/src/main/ets/utils/MD5Utils.ets',
  'entry/src/main/ets/help/http/IOException.ets',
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
  if (rel === 'entry/src/main/ets/utils/CustomExportUtils.ets') {
    out = out.replace("from '../help/config/settings/SettingsGateways'", "from './__stub_settings_gateways'");
  }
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
// 两处平台边界替身（只存在于 .tmp/tree，不入产品树）：
const kitStub = [
  '// Node 重放边界替身：@kit.ArkTS 的 util.TextDecoder（ArkTS 侧为系统模块）。',
  '// Charsets.ets 的运行时只调用 util.TextDecoder.create(name, { ignoreBOM: true }).decodeToString(bytes)；',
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
const settingsStub = [
  '// Node 重放边界替身：CustomExportUtils.ets 经 SettingsGateways.bookExport.currentSettings 读导出设置。',
  'export const SettingsGateways = {',
  '  bookExport: {',
  '    currentSettings: { enableCustomExport: false, exportType: 0 },',
  '  },',
  '};',
  '',
].join('\n');
const utilsTree = resolve(tree, 'entry/src/main/ets/utils');
writeFileSync(resolve(utilsTree, '__kit_arkts.ts'), kitStub, 'utf8');
writeFileSync(resolve(utilsTree, '__stub_settings_gateways.ts'), settingsStub, 'utf8');

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: 9,
  tree,
  treeFiles: written.length + 2,
}) + '\n');
