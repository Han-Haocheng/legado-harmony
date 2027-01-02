#!/usr/bin/env node
// cases/flutter-contract-784b/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>']）。
// 本 case 是 #793（#784-b）阅读器数据点契约扩展卡（不产 golden），判据是源级契约/接线/生成物/文档同步断言；
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from '../../scripts/case-product-pin.mjs';
import { resolve } from 'node:path';

const caseDir = resolve(import.meta.dirname, '.');
function fail(msg) { process.stderr.write('prepare(flutter-contract-784b): ' + msg + '\n'); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, '../..'),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/bridge/methods/ReaderMethods.ets',
     '754d484f8e1741b719761b8b506126b220e05f06d42eeb39c5ac4d607a99c2de'],
    ['entry/src/main/ets/di/AppModule.ets',
     '5fb5f85ab8ed564e70588bfaf08945f919e545a2452e487b7706c0cf0443ece4'],
    ['entry/src/main/ets/feature/reader/core/style/ReaderCharacterStyle.ets',
     '7494de221153de3b2c94286423ced4425fb169365ba4943a1518062dc7311770'],
    ['entry/src/main/ets/data/repository/ReadStyleHighlightProducer.ets',
     'f49d6310b4da71015f277276a06cb8bbb939f01a8bcc047037a2dfa8dc315ff5'],
    ['flutter_module/lib/bus/bus_registry.g.dart',
     '7b66830e2faf3556bc6d55e632bbe901dde11d6e99aaf9936f068b2b4aeccb36'],
    ['flutter_module/lib/bus/bus_typed.g.dart',
     '619296e8fc52e196a8c253cdbe22a2596485bacc92b60e2e23508a032558a8ec'],
  ],
});
