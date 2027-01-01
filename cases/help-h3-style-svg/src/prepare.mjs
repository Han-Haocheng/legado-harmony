#!/usr/bin/env node
// cases/help-h3-style-svg/src/prepare.mjs —— help 批 H3（ReadStyleResolver + PackageSvgResourceResolver）准备阶段：
//   1) 产品依赖显式钉（ReadStyleResolver / ReadBookConfig / ReadSessionState / PackageSvgResourceResolver / PackageResource / ColorUtils）；
//   2) 上游闭包 = pin 2e2c63c3 的 ReadStyleResolver.kt + PackageSvgResourceResolver.kt + PackageResource.kt，从 pin commit 读 blob；
//   3) harness/Main.kt 拷进闭包；边界 stub 只经 manual-extractions.json 注入（共享于 cases/_shared-stubs/help-h3/）；
//   4) 产品 .ets -> .ts 重放树：@kit.CoreFileKit / @kit.ImageKit 换 node:fs / 占位垫片，ReadBookConfig 边缘依赖为同形替身。
// fail-closed：产品钉漂移 / pin blob 读不到 / 产品文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'help-h3-style-svg';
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
  ['entry/src/main/ets/help/config/ReadStyleResolver.ets', '7f76ececaf21734b19fe0fc0aea2aaf9a471a2a66fd95e326d361c965ac5e7be'],
  ['entry/src/main/ets/help/config/ReadBookConfig.ets', '62af481d2eb291a19415c6009d3d82d67e344d97a4b54bdeb8ca95a2dc5a32aa'],
  ['entry/src/main/ets/model/ReadSessionState.ets', '1049b6c60c09ba4eb4f8a9f4bcca7ccd0d16a847b24ace498890f6d623df9eb9'],
  ['entry/src/main/ets/help/config/PackageSvgResourceResolver.ets', 'aa317ba74eae867b109f567715c47cdd1473042cb1d78c21b3c244f857de1cf9'],
  ['entry/src/main/ets/help/config/PackageResource.ets', 'c9b2f994edb2724f71d17b02322830425e7fe76b6690d0edf5a7d38768245b0d'],
  ['entry/src/main/ets/ui/common/theme/ColorUtils.ets', '371fbf9aca870884051232f8a185260cc238455cd161a1ec27a703628597a322'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/config/ReadStyleResolver.kt',
  'app/src/main/java/io/legado/app/help/config/PackageSvgResourceResolver.kt',
  'app/src/main/java/io/legado/app/help/config/PackageResource.kt',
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
function toRunnable(text, rel) {
  let out = text.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (whole, pre, quote, spec) => {
    if (/\.(ts|js)$/.test(spec)) return whole;
    return pre + quote + spec + '.ts' + quote;
  });
  if (rel.endsWith('help/config/PackageResource.ets')) {
    out = out.replace("from '@kit.CoreFileKit'", "from '../../kit/CoreFileKit.ts'");
  }
  if (rel.endsWith('help/config/ReadStyleResolver.ets')) {
    out = out.replace("from '@kit.ImageKit'", "from '../../kit/ImageKit.ts'");
  }
  if (rel.endsWith('model/ReadSessionState.ets')) {
    out = out.replace("from '@kit.ImageKit'", "from '../kit/ImageKit.ts'");
  }
  return out;
}
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, 'utf8'), rel), 'utf8');
}

const REPLAY_STUBS = [
  ['entry/src/main/ets/common/Constants.ts', 'replay/common/Constants.ts'],
  ['entry/src/main/ets/data/repository/ReadStyleConfigStore.ts', 'replay/data/repository/ReadStyleConfigStore.ts'],
  ['entry/src/main/ets/help/config/settings/ReadSettings.ts', 'replay/help/config/settings/ReadSettings.ts'],
  ['entry/src/main/ets/di/AppModule.ts', 'replay/di/AppModule.ts'],
  ['entry/src/main/ets/utils/FileUtils.ts', 'replay/utils/FileUtils.ts'],
  ['entry/src/main/ets/kit/ImageKit.ts', 'replay/kit/ImageKit.ts'],
  ['entry/src/main/ets/kit/CoreFileKit.ts', 'replay/kit/CoreFileKit.ts'],
  ['entry/src/main/ets/constant/ReadTipType.ts', 'replay/constant/ReadTipType.ts'],
];
for (const [srel, local] of REPLAY_STUBS) {
  const p = resolve(tree, srel);
  mkdirSync(dirname(p), { recursive: true });
  writeFileSync(p, readFileSync(resolve(CASE_DIR, local), 'utf8'), 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: PINS.length,
  tree,
  treeFiles: PINS.length + REPLAY_STUBS.length,
}) + '\n');