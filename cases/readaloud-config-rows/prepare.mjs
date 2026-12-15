#!/usr/bin/env node
// cases/readaloud-config-rows/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是朗读设置行视图卡（不产 golden），判据是行/字段源级断言；
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(readaloud-config-rows): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/ui/book/readaloud/config/ReadAloudConfigContent.ets',
     'c34121641c9e9bc23ccea4be06dc2ede21ec510d8700358debdadf451b4a9633'],
    ['entry/src/main/ets/help/config/settings/ReadAloudSettings.ets',
     'a49310405896e8ffcbb349016dc476008fb3789c08b0da80341d7e71620b6a36'],
    ['entry/src/main/ets/help/config/settings/SettingsGateways.ets',
     '8beb4cae47318b1d43c5e5332c8b97e68c2c0da88fc056660514ba386801bc19'],
  ],
});
