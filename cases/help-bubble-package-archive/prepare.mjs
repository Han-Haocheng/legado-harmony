import { cpSync, existsSync, mkdirSync, readdirSync, rmSync } from "node:fs";
import { resolve } from "node:path";
import { caseRefs } from "../../scripts/case-refs.mjs";
import { assertProductPins } from "../../scripts/case-product-pin.mjs";

// #459 产品依赖显式钉（钉形①：成对 ['<产品路径>', '<64 位 sha>'] 的跨行写法，判据与
// scripts/check-case-pin-drift.mjs 头部注释同源识别）。本 case 的 golden 与下列产品文件同源：
// 产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2（不因「看起来等价」放行）。
function fail(msg) { process.stderr.write('prepare(help-bubble-package-archive): ' + msg + '\n'); process.exit(2); }
assertProductPins({
  selfRoot: resolve(import.meta.dirname, '../..'),
  caseDir: import.meta.dirname,
  fail,
  pins: [
    ['entry/src/main/ets/help/config/BubblePackageArchive.ets',
     'eb67e4fbaf495f342eee625b9b8635d6c6b02e07d20749e44a015315cc1c5519'],
    ['entry/src/main/ets/help/http/Zlib.ets',
     '54118a96ba255b4ab815c1c918603b53b8818020a1ad96790dff29be88f19e3f'],
  ],
});

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, ".");
const closure = resolve(refs, "b2/help-bubble-package-archive/closure-min");
if (!existsSync(closure)) {
  console.error("closure 缺失：" + closure);
  process.exit(2);
}
const fixturesDir = resolve(caseDir, "fixtures");
const fixtures = readdirSync(fixturesDir).filter((name) => name.endsWith(".zip"));
if (fixtures.length === 0) {
  console.error("fixtures 缺失：" + fixturesDir);
  process.exit(2);
}
mkdirSync(closure, { recursive: true });
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));
console.log(JSON.stringify({ ok: true, closure, fixtures: fixtures.length }));
