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
     '29a9ff2a1b8fb439270480952ea66d326935072fb700b1acabb0233515cdfc1e'],
    ['entry/src/main/ets/help/book/BookExtensions.ets',
     '2102ce3c762a73a5601d249cb43c847f44ce8feae41e609886140e7b6d70b02b'],
  ],
});
