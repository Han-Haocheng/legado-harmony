#!/usr/bin/env node
// cases/js-host-cookie-f2/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的判据与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(js-host-cookie-f2): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/help/http/CookieStore.ets',
     '4a2d4a19df2a70980d5893b2a1a61be240d2978896b2cfd7f02a71259f8039f2'],
    ['entry/src/main/ets/data/entities/Cookie.ets',
     '79dadaa6cb4edc91a81497b1f6cfc36345085bc18a174316bdcdae882b7bf377'],
    ['entry/src/main/ets/help/http/api/CookieManagerInterface.ets',
     '16789d5cabd129b904e9000163e1f222974330e8885d8b9729eed4f3f9dc388a'],
    ['entry/src/main/ets/help/http/MemoryCache.ets',
     'a30cb14497aa1f99145c89e9f61cdb8cfd89c1245cc1ab14b345031dc53178c6'],
    ['entry/src/main/ets/utils/NetworkUtils.ets',
     '84f28964c618c22aed21c2ba04fca4cd69f11b71f226fbbcd43497c4bce0d5ba'],
    ['entry/src/main/ets/utils/StringExtensions.ets',
     'cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4'],
    ['entry/src/main/ets/utils/Charsets.ets',
     'ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a'],
    ['entry/src/main/ets/utils/kt/KtText.ets',
     '05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3'],
    ['entry/src/main/ets/utils/AppLog.ets',
     '0b6d9853306690e82390bf74da99458f3519d6bf93b9a5a8dfa090e0a174a382'],
  ],
});
