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
     'b48c0513f96dc598aa96bd7edc81d0b98cf7bb35335ff1eec06f3f3aa66ea44a'],
    ['entry/src/main/ets/data/repository/HttpTtsRepository.ets',
     'd0b63e2f404279e346e59db1a121924c0d41f46d38c5e665c1974997c6184681'],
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
  ],
});
