#!/usr/bin/env node
// cases/help-bubble-package-manager/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是气泡包管理降级人写移植卡（不产 golden），判据是
// 状态/文件树/回滚可断言；产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(help-bubble-package-manager): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/ui/config/bubbleConfig/BubbleConfigScreen.ets',
     '29b6111e68ca3ac4d75add5a6793ee35fae91baea256b71b8f52466db6c45f5b'],
    ['entry/src/main/ets/help/config/BubblePackageManager.ets',
     'f66cfbabed71d28bc699a93cdfe4cb5c2ebfaeb2ae7940d4a63cf1042557b2e7'],
    ['entry/src/main/ets/help/config/BubbleSvgPolicy.ets',
     '72d6d7438f6fbfc7b1c977a31f03009c79430a9a47225ee0fa2f265c2f73b8d8'],
    ['entry/src/main/ets/help/config/BubbleDirectoryTransaction.ets',
     '6e8499420bf100a298120d5fe365096708d39227f1c58fb81fa5aa5819b1828c'],
  ],
});
