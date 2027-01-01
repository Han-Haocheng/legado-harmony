#!/usr/bin/env node
// cases/webdav-backup-chain/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(webdav-backup-chain): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/help/AppWebDav.ets',
     '12f9a7d95a8f395b4d001656598bd77d9281598684a9c902ef659d0fac749e70'],
    ['entry/src/main/ets/help/storage/Backup.ets',
     '7d33c4fb81d121d664e5d4313392115202fb3a366f1509e6e4da55a19328f124'],
    ['entry/src/main/ets/data/repository/WebDavBackupRepository.ets',
     '66facee2f6324a9f5981d2b45c04a993f4192b0f8b8cdf1b729a54902215c2d1'],
    ['entry/src/main/ets/ui/main/routes/BackupRouteScreen.ets',
     '5a97282eb68897e73024b76fe29a6729bc45f43e610e7854c6edeba7492f7d61'],
    ['entry/src/main/ets/help/storage/BackupRestoreLock.ets',
     'c5f936d0be4f3cc49f9a7d268f06c3e52485a90009c301ab0d3c6145aa42895e'],
    ['entry/src/main/ets/help/storage/BackupNaming.ets',
     '04f68775752e648de61d84ceece8d293f4ad791d8b9dde7f557012dfdb279d11'],
    ['entry/src/main/ets/utils/StringExtensions.ets',
     'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
    ['entry/src/main/ets/utils/Charsets.ets',
     'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
    ['entry/src/main/ets/utils/kt/KtText.ets',
     '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
    ['entry/src/main/ets/help/webdav/WebDavUtils.ets',
     'fca78b78d8a461f3e9e8041cf660d70d18a569937897b0fb009d8e1df2d9dd8f'],
  ],
});
