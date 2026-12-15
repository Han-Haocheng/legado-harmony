#!/usr/bin/env node
// cases/manga-reader-sheets/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是漫画换源/缓存 sheet 接线卡（不产 golden），判据是源级接线断言；
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(manga-reader-sheets): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/ui/book/manga/MangaReaderContract.ets',
     '505b7c40badafc9bf4bdacb3eb420ad89b76f433f8c7d8626b373ffdd532bc3b'],
    ['entry/src/main/ets/ui/book/manga/MangaReaderModel.ets',
     '717c15116f5e1d801dfac7f618ca871dd84a3d4a3507e6a4218a6ca499c855d8'],
    ['entry/src/main/ets/ui/book/manga/MangaReaderView.ets',
     '8b31804af58ea326b60113704e561a1d9257ac65ed8e1313e0c888b827f13b19'],
    ['entry/src/main/ets/ui/book/manga/MangaSourceActionsView.ets',
     'a5e0a2c85063f4fc44fecfd3c9ab5815e3a92bda1f409c8b8fa6c5fe06f6189e'],
    ['entry/src/main/ets/ui/book/manga/MangaCacheActionsView.ets',
     'bb5f0672aa83a591bf55c9176133e283b6987aa1003a46d8bcefe1514f14204a'],
    ['entry/src/main/ets/data/repository/manga/MangaReaderActionRepository.ets',
     '0527284946e62a7b4e6146c1d674acec160497ad8769d34e3150c7b671d2c039'],
    ['entry/src/main/ets/data/repository/CacheBookDownloadRepository.ets',
     'c8700cec213f4682ae4c97f152ce32527da11f6d9544cbefdda8d6b713abd9df'],
  ],
});
