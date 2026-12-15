import { cpSync, existsSync, mkdirSync, rmSync } from "node:fs";
import { resolve } from "node:path";
import { caseRefs } from "../../scripts/case-refs.mjs";
import { assertProductPins } from "../../scripts/case-product-pin.mjs";

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, ".");
const closure = resolve(refs, "b2/help-bubble-svg-policy/closure-min");
if (!existsSync(closure)) {
  console.error("closure 缺失：" + closure);
  process.exit(2);
}
mkdirSync(closure, { recursive: true });
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));
console.log(JSON.stringify({ ok: true, closure, harness: "Main.kt", stubsInClosure: false }));

// #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，
// 判据与 scripts/check-case-pin-drift.mjs 头部注释同源识别）。产品漂移即本 case 需复跑，
// prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
function failPins(msg) { process.stderr.write("prepare(help-bubble-svg-policy): " + msg + "\n"); process.exit(2); }
assertProductPins({
  selfRoot: resolve(caseDir, "../.."),
  caseDir,
  fail: failPins,
  pins: [
    ['entry/src/main/ets/help/config/BubbleSvgPolicy.ets',
     '72d6d7438f6fbfc7b1c977a31f03009c79430a9a47225ee0fa2f265c2f73b8d8'],
    ['entry/src/main/ets/help/config/PackageResource.ets',
     'c9b2f994edb2724f71d17b02322830425e7fe76b6690d0edf5a7d38768245b0d'],
  ],
});
