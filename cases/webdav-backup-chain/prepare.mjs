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
     'f4364b35716df153f11904eb8c408b2af40eca1e66c42f175c634f88b2e03c06'],
    ['entry/src/main/ets/help/storage/Backup.ets',
     '7d33c4fb81d121d664e5d4313392115202fb3a366f1509e6e4da55a19328f124'],
    ['entry/src/main/ets/data/repository/WebDavBackupRepository.ets',
     '51d8aea7097da10d38f59f58d523abf6337c27959e7f193479bb30baa68779fb'],
    ['entry/src/main/ets/ui/main/routes/BackupRouteScreen.ets',
     '5a97282eb68897e73024b76fe29a6729bc45f43e610e7854c6edeba7492f7d61'],
    ['entry/src/main/ets/help/storage/BackupRestoreLock.ets',
     'c5f936d0be4f3cc49f9a7d268f06c3e52485a90009c301ab0d3c6145aa42895e'],
    ['entry/src/main/ets/help/storage/BackupNaming.ets',
     '7526d2d17d8afdce18d22c90651829bd29b3d3d9315e4912e21fff4409c0a448'],
    ['entry/src/main/ets/help/webdav/WebDavUtils.ets',
     '6399fb65505c910cf8453df47126f016a61b8c36e3089903d6d84675035edfdf'],
  ],
});
