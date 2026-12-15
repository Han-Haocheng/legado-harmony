#!/usr/bin/env node
// cases/webdav-multistatus/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(webdav-multistatus): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/help/http/OhosHttpMethod.ets',
     'f457a2f686d27895510fc44c365b599b8331eda4aae904340b69c88e9b2fa022'],
    ['entry/src/main/ets/help/webdav/WebDavXml.ets',
     '7649a564f9032b215c670bc5c98b50ff12e586c5342e6f57e954d5f60b7e0d67'],
    ['entry/src/main/ets/utils/AlphanumComparator.ets',
     'd9ae96cd07dc725934cf1e4ab9703c6feb8ab12402441f3ea776966e0374c0fe'],
  ],
});
