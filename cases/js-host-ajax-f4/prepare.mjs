#!/usr/bin/env node
// cases/js-host-ajax-f4/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(js-host-ajax-f4): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/service/jsengine/JsPurePrelude.ets',
     'd5ef4d09d70f2d4a189f6fca98e938d539173e3195e69ae6d05682838badff17'],
    ['entry/src/main/ets/service/jsengine/JsSyncHttpClient.ets',
     '88e4ce89ee3ab586cce0dcd03dd2c8d35af955987aef871ef642104920df24a4'],
  ],
});
