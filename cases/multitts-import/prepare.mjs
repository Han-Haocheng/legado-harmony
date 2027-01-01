#!/usr/bin/env node
// cases/multitts-import/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(multitts-import): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/help/tts/MultiTtsVoicePackImporter.ets',
     '24f2e1b0562c37336c1c280407f64fd6918974029afd84e3a88f43d6b718fd95'],
    ['entry/src/main/ets/data/repository/HttpTtsRepository.ets',
     '9eec497445ee2b1aa921b28e0cac276761d129fa439f5f13cb138ac0a9b342c4'],
    ['entry/src/main/ets/help/tts/MultiTtsVoicePack.ets',
     'e729b3bd67883776d65a572663cd0b7849b7a5755c53a4be00b3a19b8aaa3173'],
    ['entry/src/main/ets/model/tts/MultiTtsModels.ets',
     'e96097314e6e2d289607664ef4bb8a1fe46c16633d5af4c192389a8bbe15aafe'],
    ['entry/src/main/ets/data/entities/HttpTTS.ets',
     '6a7ac9628dcace059e7f42546e47113faf598eefc710b7db165f55a0ebc8636e'],
    ['entry/src/main/ets/data/entities/ReadAloudVoiceEntity.ets',
     '9060371d151b20cc33c7da25743fcfdafb3986639413ce0b656c315eb225e235'],
    ['entry/src/main/ets/help/tts/MultiTtsHttpSourceMapper.ets',
     '76b2fa4a1bfbb5d070fe1684625c6772125526b4a136cc813d60a90568303f56'],
    ['entry/src/main/ets/help/tts/MultiTtsYaml.ets',
     '47198e6f502f45475bae7b7ad067b25c28f980f446a88ead3ddef08e3119e4fd'],
  ['entry/src/main/ets/domain/model/readaloud/HttpTtsCatalogDraft.ets', '084d5f57c07e46a56cb16eb8eb78bf52f37ca5b20b24fbc20f23d7adf9a165a4'],
  ],
});
