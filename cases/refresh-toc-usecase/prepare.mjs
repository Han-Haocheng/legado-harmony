#!/usr/bin/env node
// cases/refresh-toc-usecase/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(refresh-toc-usecase): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/domain/usecase/RefreshTocUseCase.ets',
     'd65aebcd6f69d9bf0ffacecb7b28edc74d01eb155768f720fb2936ba29517877'],
    ['entry/src/main/ets/ui/main/bookshelf/RefreshTocPorts.ets',
     '1f2e80a1231af7402bd1c7da63a99ff746e3cd9f0fed9de27594399500177522'],
    ['entry/src/main/ets/ui/main/bookshelf/BookshelfViewModel.ets',
     '4c5186f1af2f4788b10b273187904440424671c2adb5f6e156e43a19e88bcf5c'],
    ['entry/src/main/ets/ui/main/bookshelf/BookshelfScreen.ets',
     '266eac0adb440d6f3cee84af0ae1dd65a912e5ed0c7f9a60e3738dae7dd84490'],
  ],
});
