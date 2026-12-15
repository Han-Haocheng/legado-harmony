#!/usr/bin/env node
// cases/engine-registry-wiring/prepare.mjs —— #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 是朗读引擎通道接线卡（不产 golden），判据是源级接线契约断言；
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { resolve } from "node:path";

const caseDir = resolve(import.meta.dirname, ".");
function fail(msg) { process.stderr.write("prepare(engine-registry-wiring): " + msg + "\n"); process.exit(2); }

assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/service/audio/TTSReadAloudService.ets',
     'd9e8d56b2625720a21bc123ae9546e152355318b0e3f10274564ed917977372a'],
    ['entry/src/main/ets/help/audio/TTS.ets',
     'c27721c679c3b5bcf922c354c4f1e09b1691d52498b53997b321073dccad77e0'],
    ['entry/src/main/ets/help/audio/SystemTtsEngine.ets',
     '42493ca984bba272c8157dcaaeb34eba466f7a30301b91d3b4c7579ffd983419'],
    ['entry/src/main/ets/help/audio/TtsEnginePort.ets',
     '02f6aab8313c3ef1c80bbc30e775cb71c56d87d0b8d24a60976ee61d1558b7c7'],
    ['entry/src/main/ets/entryability/EntryAbility.ets',
     '693ec6a57fd20e6d2335220b70920bbc1282a58dd76bd365f303ce2ab9cc031e'],
  ],
});
