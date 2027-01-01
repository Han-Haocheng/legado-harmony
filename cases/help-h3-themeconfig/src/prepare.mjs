#!/usr/bin/env node
// cases/help-h3-themeconfig/src/prepare.mjs —— help 批 H3（ThemeConfigStore）准备阶段：
//   1) 产品依赖显式钉（ThemeConfigStore / ThemeConfigStoreConfig / ReadSessionState / PreferKey / ColorUtils）；
//   2) 上游闭包 = pin 2e2c63c3 的 ThemeConfigStore.kt + constant/PreferKey.kt + constant/Theme.kt，从 pin commit 读 blob；
//   3) harness/Main.kt 拷进闭包；边界 stub 只经 manual-extractions.json 注入（共享于 cases/_shared-stubs/help-h3/ 与 _shared-stubs/gson/）；
//   4) 产品 .ets -> .ts 重放树：@kit.* 换成 node:fs / 最小垫片，AppConfigStore/SettingsGateways/DefaultData/FileUtils 为同形替身。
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
const CASE_ID = 'help-h3-themeconfig';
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
  ['entry/src/main/ets/help/config/ThemeConfigStore.ets', '18047e7ec86de08c42c67b8fc44764b08320f8bfb71d92cf99494fad295f2ee1'],
  ['entry/src/main/ets/help/config/ThemeConfigStoreConfig.ets', 'eba0b4456510dd2d212ee60bf5d662cc49ae16dc780d874cfa36667995b0a780'],
  ['entry/src/main/ets/model/ReadSessionState.ets', '1049b6c60c09ba4eb4f8a9f4bcca7ccd0d16a847b24ace498890f6d623df9eb9'],
  ['entry/src/main/ets/constant/PreferKey.ets', '3c4c8921c6cb2ea9b06956cfb942eeb306bbffe3b4a220d93f02c3f6fc24640c'],
  ['entry/src/main/ets/ui/common/theme/ColorUtils.ets', '371fbf9aca870884051232f8a185260cc238455cd161a1ec27a703628597a322'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/config/ThemeConfigStore.kt',
  'app/src/main/java/io/legado/app/constant/PreferKey.kt',
  'app/src/main/java/io/legado/app/constant/Theme.kt',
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
  if (rel.endsWith('help/config/ThemeConfigStore.ets')) {
    out = out
      .replace("from '@kit.AbilityKit'", "from '../../kit/AbilityKit.ts'")
      .replace("from '@kit.ImageKit'", "from '../../kit/ImageKit.ts'")
      .replace("from '@kit.ArkGraphics2D'", "from '../../kit/ArkGraphics2D.ts'")
      .replace("from '@kit.CoreFileKit'", "from '../../kit/CoreFileKit.ts'");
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
  ['entry/src/main/ets/help/config/AppConfigStore.ts', '../_shared-stubs/help-h3/replay/AppConfigStore.ts'],
  ['entry/src/main/ets/help/config/ConfigPrefs.ts', '../_shared-stubs/help-h3/replay/ConfigPrefs.ts'],
  ['entry/src/main/ets/help/config/settings/SettingsGateways.ts', 'replay/SettingsGateways.ts'],
  ['entry/src/main/ets/help/DefaultData.ts', 'replay/DefaultData.ts'],
  ['entry/src/main/ets/utils/FileUtils.ts', 'replay/FileUtils.ts'],
  ['entry/src/main/ets/utils/ConvertExtensions.ts', 'replay/ConvertExtensions.ts'],
  ['entry/src/main/ets/di/AppModule.ts', 'replay/AppModule.ts'],
  ['entry/src/main/ets/kit/ImageKit.ts', 'replay/kit/ImageKit.ts'],
  ['entry/src/main/ets/kit/ArkGraphics2D.ts', 'replay/kit/ArkGraphics2D.ts'],
  ['entry/src/main/ets/kit/CoreFileKit.ts', 'replay/kit/CoreFileKit.ts'],
  ['entry/src/main/ets/kit/AbilityKit.ts', 'replay/kit/AbilityKit.ts'],
];
for (const [srel, local] of REPLAY_STUBS) {
  const p = resolve(tree, srel);
  mkdirSync(dirname(p), { recursive: true });
  const src = local.startsWith('../_shared-stubs/') ? resolve(CASE_DIR, local) : resolve(CASE_DIR, local);
  writeFileSync(p, readFileSync(src, 'utf8'), 'utf8');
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