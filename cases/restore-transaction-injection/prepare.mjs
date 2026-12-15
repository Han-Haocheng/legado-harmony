#!/usr/bin/env node
// cases/restore-transaction-injection/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(restore-transaction-injection): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/help/storage/Restore.ets',
     'ccd8c840558d8a63112ab71f27774f1468adb14717a1bf250043e8c388ae6630'],
    ['entry/src/main/ets/service/backup/BackupSupport.ets',
     'da76f17680131cc3954274f938614cb8746a77102f3de92225661dd2c89fca33'],
  ],
});
