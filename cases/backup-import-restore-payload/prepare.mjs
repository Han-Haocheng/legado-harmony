#!/usr/bin/env node
// cases/backup-import-restore-payload/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>']）。
// 本 case 是 #804 的 backup.import 回传 RestorePayload 契约卡（不产 golden），判据是源级接线/形状/失败兜底/注册表与文档同步断言；
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from '../../scripts/case-product-pin.mjs';
import { resolve } from 'node:path';

const caseDir = resolve(import.meta.dirname, '.');
function fail(msg) { process.stderr.write('prepare(backup-import-restore-payload): ' + msg + '\n'); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, '../..'),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/bridge/methods/BackupMethods.ets',
     '991719b68c1c37ae3412f98d7f4b035e3a1b1e06301e99d34b44adc572c95b4c'],
  ],
});
