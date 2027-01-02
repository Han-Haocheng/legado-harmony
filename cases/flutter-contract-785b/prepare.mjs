#!/usr/bin/env node
// cases/flutter-contract-785b/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>']）。
// 本 case 是 #789（#785-b）Flutter 契约投影扩展卡（不产 golden），判据是源级字段/派生口径/注册表与文档同步断言；
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from '../../scripts/case-product-pin.mjs';
import { resolve } from 'node:path';

const caseDir = resolve(import.meta.dirname, '.');
function fail(msg) { process.stderr.write('prepare(flutter-contract-785b): ' + msg + '\n'); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, '../..'),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/bridge/methods/ShelfMethods.ets',
     '246d2b2862a11396590dd914c0559dbb4c519d9859f38b6b0180576a5f536ddf'],
    ['entry/src/main/ets/bridge/methods/AppMethods.ets',
     '5df031fcaad4f2ccf2a55d2f81ea16b5eb18575bc64d766bed35e7cd260517ee'],
    ['entry/src/main/ets/bridge/methods/CacheMethods.ets',
     'fe504873f092fe41a7d699f52f89977a53fd8fffe476eef05dfc0ac22f8abcd9'],
    ['entry/src/main/ets/data/repository/BookCacheMaintenanceRepository.ets',
     'c420c9691b3506783617fa757d956ed5be962138cdbfee26d42aa0b632501701'],
    ['entry/src/main/ets/data/repository/BookCacheMaintenanceRepositoryImpl.ets',
     '4306e53a533028082f4443db30c2c76c907815a7d3273f98d3d40b77b6906d06'],
  ],
});
