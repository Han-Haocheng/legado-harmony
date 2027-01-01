#!/usr/bin/env node
// cn-compare-golden 的 prepare：闭包自举 + 干净体检（模式与 chinese-line-breaker / book-group-repository 一致）。
// 参数与 case.json upstream.note 同源：
//   extract-closure --root <repo>/app --entry src/main/java/io/legado/app/utils/StringExtensions.kt
//                   --out <refs>/m1/cn-compare-golden/closure-min --report <refs>/m1/cn-compare-golden/closure.json
// 闭包实测（2026-12-26，pin 2e2c63c3）：mode=minimal、files=4、unresolved 全 external、coupled=0。
// fail-closed：非 minimal、文件数≠4、entry 不在闭包、或出现 internal 未解析，一律 exit 2。
import { existsSync, mkdirSync, rmSync, cpSync, readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { dirname, resolve } from "node:path";
import { spawnSync } from "node:child_process";
import { assertUpstreamPin, assertUpstreamPinForExtraction } from "../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = caseRefs(refsIdx >= 0 ? args[refsIdx + 1] : undefined);
const caseDir = resolve(import.meta.dirname, ".");
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
const APK2HAP_BIN = process.env.APK2HAP_BIN ?? resolve(process.env.HOME ?? "", ".local/bin/apk2hap");
if (!existsSync(APK2HAP_BIN)) {
  console.error("prepare: 找不到 apk2hap CLI：" + APK2HAP_BIN + "（设 APK2HAP_BIN 或 npm i -g apk2hap-cli）");
  process.exit(2);
}
const appRoot = resolve(repoRoot, "app");
const closure = resolve(refs, "m1/cn-compare-golden/closure-min");
const closureReport = resolve(refs, "m1/cn-compare-golden/closure.json");
const entryRel = "src/main/java/io/legado/app/utils/StringExtensions.kt";

function fail(message) {
  console.error("prepare(cn-compare-golden): " + message);
  process.exit(2);
}

// 0) 上游 pin gate：静态清单先核（HEAD 不要求），自举前再核 HEAD == pin commit。
assertUpstreamPin(repoRoot);
let closureSource = "reused";
if (!existsSync(resolve(closure, entryRel))) {
  assertUpstreamPinForExtraction(repoRoot, entryRel);
  mkdirSync(dirname(closure), { recursive: true });
  const bootstrap = spawnSync(APK2HAP_BIN, [
    "extract-closure",
    "--root", appRoot,
    "--entry", entryRel,
    "--out", closure,
    "--report", closureReport,
    "--json",
  ], { cwd: repoRoot, encoding: "utf8" });
  if (bootstrap.status !== 0) {
    fail("extract-closure 自举失败：rc=" + bootstrap.status + "\n" + (bootstrap.stdout ?? "") + (bootstrap.stderr ?? ""));
  }
  closureSource = "extracted";
}

// 1) 闭包体检（fail-closed）
let closureMode = "<missing>";
let files = -1;
let unresolved = -1;
if (!existsSync(closureReport)) fail("闭包报告缺失：" + closureReport);
const report = JSON.parse(readFileSync(closureReport, "utf8"));
closureMode = report.closureMode ?? "<missing>";
files = (report.files ?? []).length;
unresolved = (report.unresolved ?? []).length;
if (closureMode !== "minimal") fail("闭包口径必须是 minimal，实际 " + closureMode);
if (files !== 4) fail("闭包必须只含 4 个文件（StringExtensions + AppPattern + InputStreamExtensions + RegexExtensions），实际 " + files);
const entryInClosure = (report.files ?? []).some((f) => (f.path ?? "").endsWith("StringExtensions.kt"));
if (!entryInClosure) fail("entry 未进闭包");
const internal = (report.unresolved ?? []).filter((u) => u.kind === "internal");
if (internal.length > 0) {
  fail("闭包有 internal 未解析符号 " + internal.length + " 个（先做 3b 去污染）：" +
    internal.map((u) => u.symbol + "@" + u.fromFile).join("; "));
}

// 2.1) 产品 canonical cnCompare 真身（utils/StringExtensions.ets）→ .tmp/tree（replay.ts 直接 import 产品实现）
// 产品钉（#459 钉形①）随 prepare fail-closed：sha 漂移即退 2。
const sha256 = (text) => createHash("sha256").update(text).digest("hex");
const PRODUCT_PINS = [
  ["entry/src/main/ets/utils/StringExtensions.ets", "cb9e2e59d5ae29aeb47287503773897b0b02e904a51bb866b3a70c749d9b55d4"],
  ["entry/src/main/ets/utils/kt/KtText.ets", "05b469193656e4b65046a24143160b7877b553aec605ef3f220f99c7e7d815e3"],
  ["entry/src/main/ets/utils/Charsets.ets", "ee5aa622b47b5334dfb61e0b981701ec2e2d3816e31873ebe28e42eabbff287a"],
];
const productTree = resolve(caseDir, ".tmp/tree");
rmSync(resolve(caseDir, ".tmp"), { recursive: true, force: true });
for (const [rel, want] of PRODUCT_PINS) {
  const from = resolve(caseDir, "../..", rel);
  if (!existsSync(from)) fail("产品文件缺失：" + rel);
  const got = sha256(readFileSync(from, "utf8"));
  if (got !== want) fail("产品钉漂移：" + rel + " 实际 " + got + " 期望 " + want);
  let out = readFileSync(from, "utf8");
  if (rel.endsWith("/Charsets.ets")) out = out.replace("from '@kit.ArkTS'", "from './__kit_arkts'");
  out = out.replace(/^import (type )?\{ ([^}]+) \} from (['"])([^'"]+)\3;$/gm, (line, isType, names, quote, spec) => {
    let next = spec;
    if (spec.startsWith(".") && !/\.(ts|js)$/.test(spec)) next = spec + ".ts";
    return "import " + (isType ?? "") + "{ " + names + " } from " + quote + next + quote + ";";
  });
  const to = resolve(productTree, rel.replace(/\.ets$/, ".ts"));
  mkdirSync(resolve(to, ".."), { recursive: true });
  writeFileSync(to, out, "utf8");
}
writeFileSync(resolve(productTree, "entry/src/main/ets/utils/__kit_arkts.ts"), [
  "// Node 重放边界替身：@kit.ArkTS 的 util.TextDecoder（Charsets.ets 的 UTF-8 解码器）。",
  "export const util = {",
  "  TextDecoder: {",
  "    create(name, options) {",
  "      const decoder = new globalThis.TextDecoder(name, options);",
  "      return { decodeToString(bytes) { return decoder.decode(bytes); } };",
  "    },",
  "  },",
  "};",
  "",
].join("\n"), "utf8");

// 2) harness 进闭包（闭包本身必须干净：不带 stubs/）
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

// 3) adapt 输入同步（store-only 是 src 的副本，禁把 replay/harness 喂给 adapt）
let storeOnly = false;
const srcReplay = resolve(caseDir, "src/replay.ts");
if (existsSync(srcReplay)) {
  cpSync(srcReplay, resolve(caseDir, "src/store-only/replay.ts"));
  storeOnly = true;
}

console.log(JSON.stringify({
  ok: true,
  closure,
  closureSource,
  closureMode,
  files,
  unresolved,
  harness: "Main.kt",
  stubsInClosure: false,
  storeOnly,
}));
