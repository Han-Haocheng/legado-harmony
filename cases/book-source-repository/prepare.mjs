#!/usr/bin/env node
// 生成 book-source-repository 的闭包（--src 供 gen-golden 使用）。
//
// 闭包构成（README「闭包构成」表逐条对应）：
//   真身（上游逐字节照抄，sha + 行数双断言）
//     1. data/repository/BookSourceRepository.kt  216 行  ← 被测主体
//     2. data/dao/BookSourceDao.kt                419 行  ← 13 个默认方法带函数体，是 moveToEdge/topSources/
//                                                            bottomSources/moveSourceToTop 等写面语义的落点
//     3. constant/AppPattern.kt                    76 行  ← splitGroupRegex（DAO.dealGroups 消费）
//   边界桩（本 case 自备，见 README「转写面（重要）」）
//     entities/BookSource.kt / entities/BookSourcePart.kt / help/SourceHelp.kt /
//     utils/StringHelpers.kt / kotlinx/FlowExtras.kt / text/TextUtils.kt / dao/BookSourceDaoStub.kt
//   共享桩（cases/_shared-stubs，只复制不改）
//     room/Annotations.kt / coroutines/Flow.kt / coroutines/Scheduler.kt
//
// fail-closed：任一真身 sha / 行数漂移、任一桩缺失，都 exit 2。
import { createHash } from "node:crypto";
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

const CASE_ID = "book-source-repository";
const caseDir = resolve(import.meta.dirname, ".");
// 本仓根 = 含 cases/ 的目录 = caseDir/../..（旧布局里它就是 harmony/ 子树根，语义不变）
const harmonyRoot = resolve(caseDir, "../..");
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
// 独立仓（issue #8）：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repoRoot);
const appRoot = join(repoRoot, "app/src/main/java");

function fail(message) {
  process.stderr.write("prepare(" + CASE_ID + "): " + message + "\n");
  process.exit(2);
}

function sha256(text) {
  return createHash("sha256").update(text, "utf8").digest("hex");
}

function arg(name, fallback) {
  const i = process.argv.indexOf(name);
  if (i < 0) return fallback;
  const value = process.argv[i + 1];
  if (!value) fail("参数 " + name + " 缺少取值");
  return value;
}

const refs = caseRefs(arg("--refs", undefined));
const closure = resolve(refs, "m1/" + CASE_ID + "/closure-min");

/** 真身：上游相对 app/src/main/java 的路径 / 期望行数 / 期望 sha256。行数按 "wc -l" 口径。 */
const REAL = [
  ["io/legado/app/data/repository/BookSourceRepository.kt", 216,
    "f548bc771569df73ee8c07a5776809f78c015bedd0958c009b9aef74da62375f"],
  ["io/legado/app/data/dao/BookSourceDao.kt", 419,
    "64220baeb3ddffef412f514ffc15187b4a538863bc7855dea4b074f9ac98a9c9"],
  ["io/legado/app/constant/AppPattern.kt", 76,
    "71feafedd85c06c25ab8f879d7bd4277109185ee2b8862e9dd4096383ebb28e1"],
];

/** 被测主体的方法面：38 个 fun（含 2 个表达式体）。sha 已锁定全文，这里再查一次防「有人只换 sha 不换语义」。 */
const ENTRY_FUNS = 42;

/** 边界桩：case 内相对路径 → 闭包内目标路径。 */
const STUBS = [
  ["stubs/entities/BookSource.kt", "io/legado/app/data/entities/BookSource.kt"],
  ["stubs/entities/BookSourcePart.kt", "io/legado/app/data/entities/BookSourcePart.kt"],
  ["stubs/help/SourceHelp.kt", "io/legado/app/help/source/SourceHelp.kt"],
  ["stubs/utils/StringHelpers.kt", "io/legado/app/utils/StringHelpers.kt"],
  ["stubs/kotlinx/FlowExtras.kt", "kotlinx/coroutines/flow/FlowExtras.kt"],
  ["stubs/text/TextUtils.kt", "android/text/TextUtils.kt"],
  ["stubs/dao/BookSourceDaoStub.kt", "io/legado/app/stub/booksource/BookSourceDaoStub.kt"],
];

/** 共享桩（只复制，不改）。 */
const SHARED = [
  ["cases/_shared-stubs/room/Annotations.kt", "androidx/room/Annotations.kt"],
  ["cases/_shared-stubs/coroutines/Flow.kt", "kotlinx/coroutines/flow/Flow.kt"],
  ["cases/_shared-stubs/coroutines/Scheduler.kt", "kotlinx/coroutines/Scheduler.kt"],
];

// ---- 1. 真身校验 ----
let realLines = 0;
const realRows = [];
for (const [rel, expectedLines, sha] of REAL) {
  const from = join(appRoot, rel);
  if (!existsSync(from)) fail("上游真身缺失：" + from);
  const text = readFileSync(from, "utf8");
  const actualSha = sha256(text);
  if (actualSha !== sha) {
    fail("上游真身 sha 漂移：" + rel + " 期望 " + sha.slice(0, 12) + "… 实际 " + actualSha.slice(0, 12) + "…");
  }
  const lines = text.split("\n").length - 1;
  if (lines !== expectedLines) fail("上游真身行数漂移：" + rel + " 期望 " + expectedLines + " 实际 " + lines);
  realLines += lines;
  realRows.push({ rel, lines, sha });
}
const entryText = readFileSync(join(appRoot, REAL[0][0]), "utf8");
const entryFuns = entryText.split("\n").filter((line) => line.trim().startsWith("fun ") || line.trim().startsWith("suspend fun ")).length;
if (entryFuns !== ENTRY_FUNS) fail("被测主体方法面漂移：期望 " + ENTRY_FUNS + " 个 fun，实际 " + entryFuns);

// ---- 2. 桩存在性校验（先查后写，避免半成品闭包） ----
for (const [rel] of STUBS) {
  const from = resolve(caseDir, rel);
  if (!existsSync(from)) fail("边界桩缺失：" + from);
}
for (const [rel] of SHARED) {
  const from = resolve(harmonyRoot, rel);
  if (!existsSync(from)) fail("共享桩缺失：" + from);
}
const harness = resolve(caseDir, "harness/Main.kt");
if (!existsSync(harness)) fail("harness 缺失：" + harness);

// ---- 3. 重建闭包 ----
rmSync(closure, { recursive: true, force: true });
mkdirSync(closure, { recursive: true });
for (const [rel] of REAL) {
  const dst = resolve(closure, "src/main/java", rel);
  mkdirSync(dirname(dst), { recursive: true });
  cpSync(join(appRoot, rel), dst);
}
for (const [rel, dstRel] of STUBS) {
  const dst = resolve(closure, "src/main/java", dstRel);
  mkdirSync(dirname(dst), { recursive: true });
  cpSync(resolve(caseDir, rel), dst);
}
for (const [rel, dstRel] of SHARED) {
  const dst = resolve(closure, "src/main/java", dstRel);
  mkdirSync(dirname(dst), { recursive: true });
  cpSync(resolve(harmonyRoot, rel), dst);
}
// gen-golden 的 --main 必须在 --src 里：harness 落到闭包根。
cpSync(harness, resolve(closure, "Main.kt"));

// 本切片没有需要 gen-golden 内联的 boundary 符号（桩都是闭包内的真文件），仍写一份空清单保持契约一致。
writeFileSync(resolve(caseDir, "manual-extractions.json"),
  JSON.stringify({ version: 1, boundarySymbols: [], stubs: [] }, null, 2) + "\n");

// 只把转写面（store.ts）给 adapt：harness 与 replay 不进 adapt。
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
const storeOnly = [];
for (const name of ["store.ts"]) {
  const from = resolve(caseDir, "src", name);
  if (!existsSync(from)) continue;
  cpSync(from, resolve(caseDir, "src/store-only", name));
  storeOnly.push(name);
}

// ---- 4. 体检 ----
function walk(dir, out) {
  for (const name of readdirSync(dir)) {
    const abs = join(dir, name);
    if (existsSync(abs) && statSync(abs).isDirectory()) walk(abs, out);
    else if (name.endsWith(".kt")) out.push(abs.slice(closure.length + 1));
  }
  return out;
}
const ktFiles = walk(closure, []).sort();
const stubLines = ktFiles
  .filter((rel) => !REAL.some(([real]) => rel === "src/main/java/" + real))
  .reduce((total, rel) => total + readFileSync(resolve(closure, rel), "utf8").split("\n").length - 1, 0);
const realInClosure = ktFiles.filter((rel) => REAL.some(([real]) => rel === "src/main/java/" + real));

if (realInClosure.length !== REAL.length) fail("闭包内真身数量不符：期望 " + REAL.length + " 实际 " + realInClosure.length);

console.log(JSON.stringify({
  ok: true,
  closure,
  realFiles: realRows,
  realInClosure,
  realLines,
  stubFiles: ktFiles.length - realInClosure.length,
  stubLines,
  ktFiles,
  entryFuns,
  storeOnly,
}, null, 2));
