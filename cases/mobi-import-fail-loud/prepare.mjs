#!/usr/bin/env node
// cases/mobi-import-fail-loud/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(mobi-import-fail-loud): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/service/ImportService.ets',
     '28befcccccc87e23ecd2c2a25bf0d1d589e2ed401fbee272350180105dbfd2dd'],
    ['entry/src/main/ets/help/book/BookExtensions.ets',
     '300f2597ff5ef85dc16827f4fb4b3d8a4605cd0108e49a31a6be456fe81ee92b'],
    ['entry/src/main/ets/service/localBook/import/Models.ets',
     'c9defba5dd561d661098f4f9d1dae73c89b906f8654f644b4965b7600a67bd80'],
    ['entry/src/main/ets/exception/NoStackTraceException.ets',
     '8e7ef9ea1b6b970d140c47842efc348fe3d2117e3af057c2965343ed8684a15b'],
    ['entry/src/main/ets/service/localBook/import/Utils.ets',
     'ff3e4a65939addedf35a3288db68ba8b9652692d837dd2b1fecc4cc8e9b9777d'],
  ],
});
