#!/usr/bin/env node
// cases/backup-restore-repository/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(backup-restore-repository): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/data/repository/BackupRestoreRepository.ets',
     '50a8596fa6267c52469066e66807c095cebc401693fd3ad689677aea060e29a9'],
    ['entry/src/main/ets/domain/gateway/BackupRestoreGateway.ets',
     '984417a95dbe061af683376ffa871582a569609cb81930d52eff6dc114a687c0'],
    ['entry/src/main/ets/di/AppModule.ets',
     '039a27f66d632500685edc13b7ca9c466644599eb3901cc59c7da268fb321df1'],
    ['entry/src/main/ets/help/storage/Restore.ets',
     'ccd8c840558d8a63112ab71f27774f1468adb14717a1bf250043e8c388ae6630'],
  ],
});
