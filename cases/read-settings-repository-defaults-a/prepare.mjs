import { cpSync, mkdirSync, readFileSync, writeFileSync, rmSync, existsSync, readdirSync, statSync } from "node:fs";
import { resolve, dirname, join } from "node:path";
import { spawnSync } from "node:child_process";
import { assertUpstreamPin, assertUpstreamPinForExtraction } from "../../scripts/upstream-pin.mjs";

// read-settings-repository-defaults-a 的 prepare：闭包自举 + 剪枝 + 边界声明。
// ReadSettings.kt 是**语义本体**，必须真文件在场（不许 stub，否则 golden 变成自证）。
// coupled 5 文件（SettingsRepository / AppConfigStore / PreferencesDsCompat / ReadSettingsGateway /
// BookExportSettingsRepository）全部剪掉，由 manual-extractions 内联桩 + 边界声明替代。
// fail-closed：入口或 ReadSettings 缺失、internal 未解析、.kt 文件 >10、总行数 >1500 → exit 2。

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = refsIdx >= 0 ? args[refsIdx + 1] : (process.env.ARKTS_PORT_CASE_REFS ?? "/mnt/d/Project/legado-with-MD3/.refs");
const caseDir = resolve(import.meta.dirname, ".");
// 独立仓（2026-11-29）：repoRoot = 上游 Android 仓（外部依赖，APK2HAP_UPSTREAM_ROOT 可重定位）
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
// 独立仓（issue #8）：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repoRoot);
const APK2HAP_BIN = process.env.APK2HAP_BIN ?? resolve(process.env.HOME ?? "", ".local/bin/apk2hap");
const appRoot = resolve(repoRoot, "app");
const closure = resolve(refs, "m1/read-settings-repository-defaults-a/closure-min");
const closureReport = resolve(refs, "m1/read-settings-repository-defaults-a/closure.json");
const entryRel = "src/main/java/io/legado/app/data/repository/ReadSettingsRepository.kt";
const modelRel = "src/main/java/io/legado/app/domain/model/settings/ReadSettings.kt";
const PRUNE = [
  "src/main/java/io/legado/app/data/repository/SettingsRepository.kt",
  "src/main/java/io/legado/app/data/repository/BookExportSettingsRepository.kt",
  "src/main/java/io/legado/app/domain/gateway/ReadSettingsGateway.kt",
  "src/main/java/io/legado/app/help/config/AppConfigStore.kt",
  "src/main/java/io/legado/app/help/config/PreferencesDsCompat.kt",
];
const KEEP_EXTRA = [
  "src/main/java/io/legado/app/constant/PreferKey.kt",
  "src/main/java/io/legado/app/constant/ReadMenuBlurStyle.kt",
  "src/main/java/io/legado/app/constant/ReadMenuBlurMode.kt",
];

function fail(message) {
  console.error("prepare(read-settings-repository-defaults-a): " + message);
  process.exit(2);
}

let closureSource = "reused";
if (!existsSync(resolve(closure, entryRel))) {
  if (!existsSync(appRoot)) fail("上游源码缺失：" + appRoot);
  if (!existsSync(APK2HAP_BIN)) fail("找不到 apk2hap CLI：" + APK2HAP_BIN);
  mkdirSync(dirname(closure), { recursive: true });
  // 独立仓（issue #8）：extract-closure 按整棵上游树重抽闭包，文件清单管不住 → 先核对上游 HEAD == pin。
  assertUpstreamPinForExtraction(repoRoot, entryRel);
  const bootstrap = spawnSync(APK2HAP_BIN, ["extract-closure", "--root", appRoot, "--entry", entryRel,
    "--out", closure, "--report", closureReport, "--json"], { cwd: repoRoot, encoding: "utf8" });
  if (bootstrap.status !== 0) fail("extract-closure 自举失败：rc=" + bootstrap.status);
  closureSource = "extracted";
}
if (!existsSync(closureReport)) fail("闭包报告缺失：" + closureReport);
const report = JSON.parse(readFileSync(closureReport, "utf8"));
if ((report.closureMode ?? "<missing>") !== "minimal") fail("闭包口径必须是 minimal");
const internal = (report.unresolved ?? []).filter((item) => item.kind === "internal");
if (internal.length !== 0) fail("闭包有 internal 未解析符号 " + internal.length + " 个");
if (!existsSync(resolve(closure, modelRel))) fail("ReadSettings.kt 未落在闭包内（语义本体必须真文件）：" + modelRel);

for (const rel of PRUNE) rmSync(resolve(closure, rel), { force: true });
rmSync(resolve(closure, "stubs"), { recursive: true, force: true });
for (const rel of KEEP_EXTRA) {
  const from = resolve(appRoot, rel);
  if (!existsSync(from)) continue;
  mkdirSync(dirname(resolve(closure, rel)), { recursive: true });
  cpSync(from, resolve(closure, rel));
}
mkdirSync(dirname(resolve(closure, "src/main/java/io/legado/app/data/repository/SettingsRepository.kt")), { recursive: true });
cpSync(resolve(caseDir, "boundary/SettingsRepository.kt"),
  resolve(closure, "src/main/java/io/legado/app/data/repository/SettingsRepository.kt"));
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

function walk(dir, out) {
  for (const name of readdirSync(dir)) {
    const abs = join(dir, name);
    if (statSync(abs).isDirectory()) walk(abs, out);
    else if (name.endsWith(".kt")) out.push(abs);
  }
  return out;
}
// 尺寸上限只数上游源码（src/ 下），harness（Main.kt）不算闭包
const ktFiles = walk(closure, []).map((p) => p.slice(closure.length + 1)).filter((rel) => rel.startsWith("src/")).sort();
let totalLines = 0;
for (const rel of ktFiles) totalLines += readFileSync(resolve(closure, rel), "utf8").split("\n").length;
if (ktFiles.length > 10) fail("闭包 .kt 文件数 " + ktFiles.length + " 超过上限 10：" + ktFiles.join(", "));
if (totalLines > 1500) fail("闭包总行数 " + totalLines + " 超过上限 1500");

mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
const storeOnly = [];
for (const name of ["store.ts"]) {
  const from = resolve(caseDir, "src", name);
  if (!existsSync(from)) continue;
  cpSync(from, resolve(caseDir, "src/store-only", name));
  storeOnly.push(name);
}

console.log(JSON.stringify({ ok: true, closure, closureSource, ktFiles, totalLines, storeOnly }));