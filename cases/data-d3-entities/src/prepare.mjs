#!/usr/bin/env node
// cases/data-d3-entities/src/prepare.mjs —— data 层批 D3（#697，实体收口 5 件：BgmPoolEntities /
// BookKnowledge / ReadAloudSpeech / VoicePoolEntities / LocalPreferences）准备阶段：
//   1) 产品依赖显式钉（#459 钉形①：成对 ['<产品路径>', '<64 位 sha256>']）；
//   2) 上游闭包 = pin 2e2c63c3 的 5 个目标 Kotlin 文件（从 pin commit 用 git show 读 blob，
//      就位到 ${refs}/data-d3-entities/closure）+ harness/Main.kt；
//   3) 产品 19 个 .ets（16 实体 + LocalPreferences.ets + 其依赖 ConfigPrefs.ets + 键表 LocalPreferenceKeys.ets）按原目录树转成 .ts
//      放进 cases/data-d3-entities/.tmp/tree，供 src/scenarios.ts 直接跑产品真身。
// fail-closed：产品钉漂移、pin commit 读不到、被测文件缺失都 exit 2。
import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { spawnSync } from 'node:child_process';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { assertProductPins } from '../../../scripts/case-product-pin.mjs';
import { assertUpstreamPin } from '../../../scripts/upstream-pin.mjs';
import { caseRefs } from '../../../scripts/case-refs.mjs';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const SELF_ROOT = resolve(CASE_DIR, '../..');
const args = process.argv.slice(2);
const refsIdx = args.indexOf('--refs');
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const UPSTREAM = process.env.APK2HAP_UPSTREAM_ROOT ?? '/mnt/d/Project/legado-with-MD3';
const UPSTREAM_PIN = '2e2c63c3a7d2786719919fd0b11a197af9cf29bd';

function fail(message) {
  process.stderr.write('prepare(data-d3-entities): ' + message + '\n');
  process.exit(2);
}

const PINS = [
  ['entry/src/main/ets/data/entities/BgmPoolGroupEntity.ets', 'e2970946211129aa58b77288c2aca27b190485193af373b3ea9d5086b104f0ab'],
  ['entry/src/main/ets/data/entities/BgmPoolEntity.ets', 'e8b4b0b6f8315eeced072d97d59d489ca226e318bc1723b12d2d72767c051ba2'],
  ['entry/src/main/ets/data/entities/BgmPoolMember.ets', 'c7a2377704946165eea2d1f8d89ab4e81de31e7813767ebd5adab97cf49f4d51'],
  ['entry/src/main/ets/data/entities/BgmTrackEntity.ets', '05c90bec7f45c56f0ae0cb40e7336b8bf0e02d855bfba533d38d124b1a3e94d1'],
  ['entry/src/main/ets/data/entities/VoicePoolGroupEntity.ets', '5b583a404976d0f631c2e7a38ec8d951c5cf2d40881622821065cf28331836c8'],
  ['entry/src/main/ets/data/entities/VoicePoolEntity.ets', 'd21c4d250ae4ab746d4489c44eb90001daf08ed49d41f6b54778d9a88464d2bc'],
  ['entry/src/main/ets/data/entities/VoicePoolMember.ets', 'be7b665c08a078c972bb8ce4a6ee2b652373e2f7ca7f28d0bf90f3a058df03e7'],
  ['entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ets', '9060371d151b20cc33c7da25743fcfdafb3986639413ce0b656c315eb225e235'],
  ['entry/src/main/ets/data/entities/BookVoiceBindingEntity.ets', 'ab6ba22cd0b15fb6bdc7ab6dc464f32d1f54199e0e3d0558829f170757fbf994'],
  ['entry/src/main/ets/data/entities/ChapterSpeechAnalysisEntity.ets', '7fc1314678f91cac448e582865b7c9b4abadbb4017f58b373b159a8a9819fe45'],
  ['entry/src/main/ets/data/entities/ChapterSpeechSegmentEntity.ets', '250d78c592372d0a3c95117c94ee31f7bcb1b839eba2d9b7c26c5c3f33d70ddf'],
  ['entry/src/main/ets/data/entities/BookCharacterProfile.ets', '34b20d28300476dd091713b65a21d6b203230e828f88e19d8f9d7bbaee7292a4'],
  ['entry/src/main/ets/data/entities/BookCharacterEvent.ets', 'e6679c56cb5c176ed7639a68d190e0c97de48da74f1e003cf52d70ff5e7a52d4'],
  ['entry/src/main/ets/data/entities/BookCharacterRelation.ets', 'a09792d2667e87c18e6fd7f4f889920ca7209462e42c896380cd1400fe8209ef'],
  ['entry/src/main/ets/data/entities/BookKnowledgeEntry.ets', 'b3411912c9391e6e2b29e865beb37d4d3876f4e3a6bc37285a3849899d44694a'],
  ['entry/src/main/ets/data/entities/BookOutlineNode.ets', '576b1a05248fd9bb613458d08892721ad0739f186376c421f2e85f26d886f268'],
  ['entry/src/main/ets/data/local/preferences/LocalPreferences.ets', 'a0aabd3ff28b6d38365686e8c89d9fd396b4dd681fb7ddc53902dae0b94dd8c7'],
  ['entry/src/main/ets/constant/LocalPreferenceKeys.ets', '0e4d68f1e58a94362c43dfe39ad70861aa76e7ecb5260685828694a59db066fb'],
  ['entry/src/main/ets/help/config/ConfigPrefs.ets', '820ef6bd61211a37dbdd7048832221958aad037da58c10175bf3e24a1dffa02d'],
];

assertProductPins({ selfRoot: SELF_ROOT, caseDir: CASE_DIR, fail, pins: PINS });
assertUpstreamPin(UPSTREAM);

const ENTRIES = [
  'data/entities/BgmPoolEntities.kt',
  'data/entities/BookKnowledge.kt',
  'data/entities/ReadAloudSpeech.kt',
  'data/entities/VoicePoolEntities.kt',
  'data/local/preferences/LocalPreferences.kt',
];
const refsRoot = resolve(refs);
const closure = resolve(refsRoot, 'data-d3-entities/closure');
if (!closure.startsWith(refsRoot + '/') || !closure.endsWith('/data-d3-entities/closure')) {
  fail('闭包路径不在 refs 下或不含 data-d3-entities/closure: ' + closure);
}
rmSync(closure, { recursive: true, force: true });
for (const entry of ENTRIES) {
  const upstreamRel = 'app/src/main/java/io/legado/app/' + entry;
  const blob = spawnSync('git', ['-C', UPSTREAM, 'show', UPSTREAM_PIN + ':' + upstreamRel], { encoding: 'utf8', maxBuffer: 16 * 1024 * 1024 });
  if (blob.status !== 0) {
    fail('无法从 pin commit 读取上游文件：' + upstreamRel + '（' + String(blob.stderr || '').split('\n')[0] + '）');
  }
  const target = resolve(closure, upstreamRel);
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, blob.stdout, 'utf8');
}
copyFileSync(resolve(CASE_DIR, 'harness/Main.kt'), resolve(closure, 'Main.kt'));

const tree = resolve(CASE_DIR, '.tmp/tree');
rmSync(resolve(CASE_DIR, '.tmp'), { recursive: true, force: true });
const treeFile = (rel) => resolve(tree, rel.replace(/\.ets$/, '.ts'));
function rewriteImports(text) {
  return text.replace(/(from\s+)(['"])(\.\.?\/[^'"]+)\2/g, (m, pre, q, spec) => {
    let next = spec;
    if (next.endsWith('.ets')) next = next.slice(0, -4) + '.ts';
    else if (next.endsWith('.js')) next = next.slice(0, -3) + '.ts';
    else if (!next.endsWith('.ts')) next += '.ts';
    return pre + q + next + q;
  });
}
for (const [rel] of PINS) {
  const from = resolve(SELF_ROOT, rel);
  if (!existsSync(from)) fail('产品文件缺失：' + rel);
  const text = readFileSync(from, 'utf8');
  const to = treeFile(rel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, rewriteImports(text), 'utf8');
}
process.stdout.write(JSON.stringify({ ok: true, pins: PINS.length, closure, tree }) + '\n');
