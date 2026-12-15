#!/usr/bin/env node
// 前置检查 + fixture 物化：源头是 `fixtures/**/*.yaml.fixture`（带 .fixture 后缀是有意的，见 fixtures.mjs 注释）。
// 不做任何网络与上游访问；缺件显式退 2。
import { existsSync } from 'node:fs';
import { join } from 'node:path';
import { materializeFixtures, SRC_ROOT } from './fixtures.mjs';
import { assertProductPins } from "../../scripts/case-product-pin.mjs";

// #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，判据与
// scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的 golden 与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
function fail(msg) { process.stderr.write('prepare(multitts-voicepack): ' + msg + '\n'); process.exit(2); }
assertProductPins({
  selfRoot: join(import.meta.dirname, '../..'),
  caseDir: import.meta.dirname,
  fail,
  pins: [
    ['entry/src/main/ets/help/tts/MultiTtsVoicePack.ets',
     'e729b3bd67883776d65a572663cd0b7849b7a5755c53a4be00b3a19b8aaa3173'],
    ['entry/src/main/ets/help/tts/MultiTtsYaml.ets',
     '47198e6f502f45475bae7b7ad067b25c28f980f446a88ead3ddef08e3119e4fd'],
    ['entry/src/main/ets/model/tts/MultiTtsModels.ets',
     'e96097314e6e2d289607664ef4bb8a1fe46c16633d5af4c192389a8bbe15aafe'],
    ['entry/src/main/ets/data/entities/HttpTTS.ets',
     '6a7ac9628dcace059e7f42546e47113faf598eefc710b7db165f55a0ebc8636e'],
    ['entry/src/main/ets/help/tts/MultiTtsHttpSourceMapper.ets',
     '76b2fa4a1bfbb5d070fe1684625c6772125526b4a136cc813d60a90568303f56'],
  ],
});

const need = [
  'real-structure/engines.yaml.fixture', 'real-structure/config.yaml.fixture', 'real-structure/voice_pool.yaml.fixture', 'real-structure/roles.yaml.fixture',
  'synthetic/engines.yaml.fixture', 'synthetic/config.yaml.fixture', 'synthetic/voice_pool.yaml.fixture', 'synthetic/roles.yaml.fixture',
  'zip/nested.zip', 'zip/nested.entries.txt', 'zip/missing-roles.zip', 'zip/missing-roles.entries.txt',
  'bad-missing-engines/config.yaml.fixture',
  'bad-unknown-tag/engines.yaml.fixture',
  'bad-unknown-engine/engines.yaml.fixture', 'bad-unknown-engine/config.yaml.fixture',
  'bad-empty-engines/engines.yaml.fixture',
];
const missing = need.filter((rel) => !existsSync(join(SRC_ROOT, rel)));
if (missing.length > 0) {
  console.error('fixture 缺件：' + missing.join(', '));
  process.exit(2);
}
const materialized = materializeFixtures();
process.stdout.write(JSON.stringify({ ok: true, fixtures: need.length, materialized: materialized.copied, root: materialized.root }) + '\n');
