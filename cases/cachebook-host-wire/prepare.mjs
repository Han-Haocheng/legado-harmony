#!/usr/bin/env node
// cases/cachebook-host-wire/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是 Card A 的 CacheBookService 平台宿主接线卡（不产 golden），
// 判据是源级接线断言 + 宿主编排 Node 回放；产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from '../../scripts/case-product-pin.mjs';
import { resolve } from 'node:path';

const caseDir = resolve(import.meta.dirname, '.');
function fail(msg) { process.stderr.write('prepare(cachebook-host-wire): ' + msg + '\n'); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, '../..'),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/service/cachebook/CacheBookServicePlatform.ets',
     'c297b66e92b84d915db8d9e588f5b5f63325d7add6b81b994ee9e9dc74939172'],
    ['entry/src/main/ets/service/CacheBookService.ets',
     'ad3404b1aebd8d840a39d71c2f2d0e1042611de546f754eae3f5d4361b342393'],
    ['entry/src/main/ets/di/AppModule.ets',
     'e2026e416688d950110dd19d46c964ce1ecfcd0a71182813544b3cd0bf4a7283'],
    ['entry/src/main/ets/entryability/EntryAbility.ets',
     '2c959780bbb75228a742ad5b963efffae7ef4f798bb659dd4767f81cdb7a1ea6'],
    ['entry/src/main/ets/pages/FlutterHostPage.ets',
     '18540f988d36374a1dd3cc624b7696f46344d6a64cbc8d89f2ed5a6b5508f093'],
    ['entry/src/main/ets/pages/Index.ets',
     '77738ab812277a18f308731a73b3a40c7207445d9661e97fade9cfcc1ceab0ef'],
    ['entry/src/main/resources/base/element/string.json',
     '06839ea4ca975031fdba9f0c5d50c8cacaf7f860d801d73a3e00f177e4c42b12'],
    ['entry/src/main/module.json5',
     '043778e69b5d31610b7df1fbe09a0ac3ebebdcc4b5d19e892f7f553d197ef772'],
    ['entry/src/main/ets/data/dao/BookChapterDao.ets',
     'fbe61ea49f4c8c05c9bfae1fc119d8d369196cfa93845af4f5fa0fcee1e335dd'],
    ['entry/src/main/ets/data/dao/BookDao.ets',
     'e576b4b446a8e5881fa2acc46ea7e52b9c5daaabdf2dad57d253ac98f616c65b'],
    ['entry/src/main/ets/data/entities/BookChapter.ets',
     '97f6740671f8326c20e50cb6316784f8dc380e263619b5d7074d7e199cf52e80'],
    ['entry/src/main/ets/data/entities/Book.ets',
     'a5a847b4596133f08fa0cd8ecd3897d47e1514a695619b40308fb3bdb11a3581'],
  ],
});
