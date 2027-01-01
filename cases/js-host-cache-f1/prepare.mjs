#!/usr/bin/env node
// cases/js-host-cache-f1/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(js-host-cache-f1): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/help/CacheManager.ets',
     '06e320f637a19df25a9d682362b9840ed1a9b4ba7409ee99ffc3284edab07e7f'],
    ['entry/src/main/ets/utils/ACache.ets',
     'c0feca2804bb4d3fb0bd68e37e486e8bf4c28b3f9693858cfd89349b251df89a'],
    ['entry/src/main/ets/data/entities/Cache.ets',
     '96ab8670d81d1ee08cff9ba3e126b5dd521310f2e5816466ab57a03f5503750c'],
    ['entry/src/main/ets/data/dao/CacheDao.ets',
     'cce04aaa719b0215ed24eefe98065d650f02c3424f511c63630af247923c2472'],
    ['entry/src/main/ets/utils/AppLog.ets',
     '0b6d9853306690e82390bf74da99458f3519d6bf93b9a5a8dfa090e0a174a382'],
  ],
});
