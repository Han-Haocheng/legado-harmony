#!/usr/bin/env node
// cases/manga-data-gateway-wiring/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是控制层接线卡（不产 golden），判据是源级接线断言；
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(manga-data-gateway-wiring): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/data/repository/manga/MangaReaderDataRepository.ets',
     '2c33a5f5af71c6662bc1f6a62714231c01f6c6028a2a37025cc28502228e2b57'],
    ['entry/src/main/ets/domain/gateway/MangaReaderDataGateway.ets',
     '1e89e7be747567bee40fef5230e2f10e008e7acf47a34ee8e492c68734431651'],
    ['entry/src/main/ets/ui/book/manga/MangaReaderModel.ets',
     '717c15116f5e1d801dfac7f618ca871dd84a3d4a3507e6a4218a6ca499c855d8'],
    ['entry/src/main/ets/ui/book/manga/MangaReaderView.ets',
     '8b31804af58ea326b60113704e561a1d9257ac65ed8e1313e0c888b827f13b19'],
  ],
});
