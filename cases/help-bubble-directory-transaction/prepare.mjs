import { cpSync, existsSync, mkdirSync, rmSync } from "node:fs";
import { resolve } from "node:path";
import { caseRefs } from "../../scripts/case-refs.mjs";
import { assertProductPins } from "../../scripts/case-product-pin.mjs";

// #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，判据与
// scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的 golden 与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
function fail(msg) { process.stderr.write('prepare(help-bubble-directory-transaction): ' + msg + '\n'); process.exit(2); }
assertProductPins({
  selfRoot: resolve(import.meta.dirname, '../..'),
  caseDir: import.meta.dirname,
  fail,
  pins: [
    ['entry/src/main/ets/help/config/BubbleDirectoryTransaction.ets',
     '6e8499420bf100a298120d5fe365096708d39227f1c58fb81fa5aa5819b1828c'],
    ['entry/src/main/ets/help/config/AtomicTextFileStore.ets',
     '27e39f71e0fd6ba09d81bd104e58c36a5c0decef737e782c3b7a983bc6c6ef4d'],
  ],
});

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, ".");
const closure = resolve(refs, "b2/help-bubble-directory-transaction/closure-min");
if (!existsSync(closure)) {
  console.error("closure 缺失：" + closure);
  process.exit(2);
}
mkdirSync(closure, { recursive: true });
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));
console.log(JSON.stringify({ ok: true, closure, harness: "Main.kt", stubsInClosure: false }));
