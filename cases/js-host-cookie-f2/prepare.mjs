#!/usr/bin/env node
// cases/js-host-cookie-f2/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(js-host-cookie-f2): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/help/http/CookieStore.ets',
     '49daf578c4e8708159b38af43319ee35bb7468dc7e18cfd0aa56c9e20bfa302d'],
    ['entry/src/main/ets/data/entities/Cookie.ets',
     '79dadaa6cb4edc91a81497b1f6cfc36345085bc18a174316bdcdae882b7bf377'],
    ['entry/src/main/ets/help/http/api/CookieManagerInterface.ets',
     '16789d5cabd129b904e9000163e1f222974330e8885d8b9729eed4f3f9dc388a'],
  ],
});
