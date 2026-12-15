import { createHash } from "node:crypto";
import { cpSync, mkdirSync, rmSync, writeFileSync, readFileSync, existsSync } from "node:fs";
import { resolve } from "node:path";
import { caseRefs } from "../../scripts/case-refs.mjs";

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, ".");
const repoRoot = resolve(caseDir, "../..");
// #459 产品依赖显式钉（钉形① pair，跨行写法；check-case-pin-drift 同源识别）。
// 本 case 的金标准与下列产品文件同源：产品漂移即本 case 需复跑，prepare 直接 fail-closed 退 2。
const PRODUCTS = [
  ["entry/src/main/ets/model/cache/CacheDownloadRepository.ets",
   "d5639ce30813bdcb7ba3d7cccec5c2c3dbbd2d4eb438df7a30d6f4e73eda9d79"],
];
const sha256Hex = (buf) => createHash("sha256").update(buf).digest("hex");
for (const [rel, want] of PRODUCTS) {
  const abs = resolve(repoRoot, rel);
  if (!existsSync(abs)) { console.error("prepare(cache-download-repository): 产品文件缺失: " + rel); process.exit(2); }
  const got = sha256Hex(readFileSync(abs));
  if (got !== want) { console.error("prepare(cache-download-repository): 产品文件已变: " + rel + " 实际 " + got + " 期望 " + want); process.exit(2); }
}
const closure = resolve(refs, "b2/cache-download-repository/closure-min");

if (!existsSync(closure)) {
  console.error("closure 缺失：" + closure + "（先跑 extract-closure --minimal-closure）");
  process.exit(2);
}
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
// 闭包保持干净：stub 只经 --manual-extractions 内联 content 落到 .src-manual
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));
const srcTs = resolve(caseDir, "src/cacheDownloadRepository.ts");
let storeOnly = false;
if (existsSync(srcTs)) {
  writeFileSync(resolve(caseDir, "src/store-only/cacheDownloadRepository.ts"), readFileSync(srcTs, "utf8"));
  storeOnly = true;
} else {
  console.log(JSON.stringify({ ok: true, warn: "src/cacheDownloadRepository.ts 尚未落盘；store-only 暂不可用" }));
}
console.log(JSON.stringify({ ok: true, closure, harness: "Main.kt", stubsInClosure: false, storeOnly }));
