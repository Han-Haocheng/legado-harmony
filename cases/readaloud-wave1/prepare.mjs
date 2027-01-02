#!/usr/bin/env node
// cases/readaloud-wave1/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是朗读起播接线卡（不产 golden），判据是源级接线断言；
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(readaloud-wave1): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/help/audio/ReadAloudEngineCatalog.ets',
     '29aa923cef961c997b7aec10f8b640e0c774246dadee8b63bc8bc73aaae58a97'],
    ['entry/src/main/ets/service/audio/ReadAloudWiring.ets',
     '1ccbbc0b58e5693310fe8e204f980a8d6336dc8de21326c7acaf6a6d547bf5fa'],
    ['entry/src/main/ets/service/audio/BaseReadAloudService.ets',
     '2303c8e911129759bbf4bf41b3910b1e4482bcaada88c5af128c213700cd320e'],
    ['entry/src/main/ets/di/AppModule.ets',
     '2ca0aa5ea29631c52019d3295085f49c828089b2a30ce8a55e900612d34f6540'],
    ['entry/src/main/ets/view/ReaderView.ets',
     '6438f2d6c15ef7d0d3a5590bfe01696bcfb98a9fb384cec275d8637407297d7e'],
  ],
});
