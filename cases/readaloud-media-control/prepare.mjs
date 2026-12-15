#!/usr/bin/env node
// cases/readaloud-media-control/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(readaloud-media-control): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/service/audio/ReadAloudMediaControl.ets',
     'e34c9029f46fd9f752a52db7e02542dfc44d0cb13b14daa11b8134ce21522dd8'],
    ['entry/src/main/ets/service/audio/ReadAloudBackgroundTask.ets',
     'a59b88a5115c6c17d37b0b28f74f1bcd1211cf25d19520827deb5290ada11e3c'],
    ['entry/src/main/ets/help/audio/readaloud/speech/ReadAloudChapterTitleCue.ets',
     'eda18ff36aa0a6bcd0a59ad8010745eee089e5f8426f4383fb665641b057ada2'],
    ['entry/src/main/ets/model/audio/ReadAloud.ets',
     'a0c2a21743959503b4e9776faea3ed7259c28c7ee7eab78b9437ce2ec5378e4c'],
    ['entry/src/main/ets/service/audio/BaseReadAloudService.ets',
     '2303c8e911129759bbf4bf41b3910b1e4482bcaada88c5af128c213700cd320e'],
  ],
});
