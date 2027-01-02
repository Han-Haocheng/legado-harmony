#!/usr/bin/env node
// cases/help-h4-crypto/src/prepare.mjs —— help 批 H4（加解密 5 件）准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 5 个目标 Kotlin 文件 + 上游 utils/MD5Utils.kt（BackupAES 真依赖），
//      从 pin commit 用 git show 读 blob，就位到 ${refs}/help-h4-crypto/closure；
//   3) harness/Main.kt 拷进闭包；边界 stub 不进闭包，只经 manual-extractions.json 注入
//      （androidx.annotation.Keep / cn.hutool 共享 Base64 stub / io.legado.app.utils.isHex / LocalConfig.password）；
//   4) 把 12 个产品 .ets 转成 .ts 放进 cases/help-h4-crypto/.tmp/tree；@kit.ArkTS / @kit.CryptoArchitectureKit
//      / LocalConfig 在重放树里换成 Node 同形替身（cases/_shared-stubs/help-h4/replay/）。
// fail-closed：产品钉漂移 / pin blob 读不到 / 产品文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, relative, resolve, sep } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const CASE_ID = 'help-h4-crypto';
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
  ['entry/src/main/ets/help/crypto/CryptoUtils.ets', 'b5d5b0fd84ecbf97c3dbf3291c584b3f2dc016648e124af34e0064db5475b700'],
  ['entry/src/main/ets/help/crypto/CryptoKeySupport.ets', '5e03b5a29922f1c111d1cb070a2bbb89be359f3611cfd1a0b2481a62651c3bfe'],
  ['entry/src/main/ets/help/crypto/SymmetricCryptoAndroid.ets', '79e59414865e38b5bb9550884f5551cf769c1a12711f4e68df03c01f446e0524'],
  ['entry/src/main/ets/help/crypto/AsymmetricCrypto.ets', '64d006eca581f2fdab7d7362c28837abe71c30154cf303efb1f3c898107852f5'],
  ['entry/src/main/ets/help/crypto/Sign.ets', '7f67de4a89643020d43d457a7cc2bdf36fb602fd09ba3d75301064c130543355'],
  ['entry/src/main/ets/help/storage/BackupAES.ets', 'dbd45426ba394e9057e7bddd185e7048d4ccb234b27f0ba9dbcbfe35b13e064a'],
  ['entry/src/main/ets/utils/Crypto.ets', 'e9b124057f29658374045a4985bdc35e2c6d18a0dd0feb15660e527c8939bfac'],
  ['entry/src/main/ets/utils/Charsets.ets', 'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
  ['entry/src/main/ets/utils/EncoderUtils.ets', 'b48b281ee4d778c311bd069e6bb8c57ea1d19318a3ed452c3698c414d5fbadaf'],
  ['entry/src/main/ets/utils/StringExtensions.ets', 'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
  ['entry/src/main/ets/utils/kt/KtText.ets', '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
  ['entry/src/main/ets/utils/MD5Utils.ets', 'a667366a33d6e0f7f8eb6d8e5b49e2b6fa15dd138f68944bcfead98bf5e6ca54'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const UPSTREAM_FILES = [
  'app/src/main/java/io/legado/app/help/crypto/AsymmetricCrypto.kt',
  'app/src/main/java/io/legado/app/help/crypto/CryptoUtils.kt',
  'app/src/main/java/io/legado/app/help/crypto/Sign.kt',
  'app/src/main/java/io/legado/app/help/crypto/SymmetricCryptoAndroid.kt',
  'app/src/main/java/io/legado/app/help/storage/BackupAES.kt',
  'app/src/main/java/io/legado/app/utils/MD5Utils.kt',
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
const STUB_ARKTS = 'entry/src/main/ets/__stubs/KitArkTs.ts';
const STUB_CRYPTO = 'entry/src/main/ets/__stubs/KitCrypto.ts';
function relSpec(fromRel, targetRel) {
  const fromDir = dirname(fromRel);
  let rel = relative(fromDir, targetRel).split(sep).join('/');
  if (!rel.startsWith('.')) rel = './' + rel;
  return rel;
}
function toRunnable(rel, text) {
  let out = text.replace(/(from\s+|import\s*)(['"])@kit\.ArkTS\2/g, (m, pre, q) => pre + q + relSpec(rel, STUB_ARKTS) + q);
  out = out.replace(/(from\s+|import\s*)(['"])@kit\.CryptoArchitectureKit\2/g, (m, pre, q) => pre + q + relSpec(rel, STUB_CRYPTO) + q);
  out = out.replace(/(from\s+|import\s*)(['"])(\.\.?\/[^'"]+)\2/g, (whole, pre, quote, spec) => {
    if (/\.(ts|js)$/.test(spec)) return whole;
    return pre + quote + spec + '.ts' + quote;
  });
  return out;
}
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('被测产品文件缺失：' + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, '.ts'));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(rel, readFileSync(from, 'utf8')), 'utf8');
}
const STUBS = [
  [STUB_ARKTS, '../_shared-stubs/help-h4/replay/KitArkTs.ts'],
  [STUB_CRYPTO, '../_shared-stubs/help-h4/replay/KitCrypto.ts'],
  ['entry/src/main/ets/help/config/LocalConfig.ts', '../_shared-stubs/help-h4/replay/LocalConfig.ts'],
];
for (const [srel, shared] of STUBS) {
  const p = resolve(tree, srel);
  mkdirSync(dirname(p), { recursive: true });
  writeFileSync(p, readFileSync(resolve(CASE_DIR, shared), 'utf8'), 'utf8');
}

process.stdout.write(JSON.stringify({
  ok: true,
  closure,
  closureFiles: copied.length,
  closureBytes: copied.reduce((n, c) => n + c.bytes, 0),
  productPins: PINS.length,
  tree,
  treeFiles: PINS.length + STUBS.length,
}) + '\n');
