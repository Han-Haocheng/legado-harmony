#!/usr/bin/env node
// cases/http-tts-request/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(http-tts-request): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/model/tts/HttpTtsRequest.ets',
     'e75db484062590b581765a9f83d9123de905472a0cf524dc6ece3d1536375f53'],
    ['entry/src/main/ets/data/entities/HttpTTS.ets',
     '6a7ac9628dcace059e7f42546e47113faf598eefc710b7db165f55a0ebc8636e'],
    ['entry/src/main/ets/service/jsengine/JsEngineProtocol.ets',
     'fbbcaf9e695efb8debc0e8c6c2f97cc5ab4fb3cea14264eb16d77efefa8b8b6a'],
  ],
});
