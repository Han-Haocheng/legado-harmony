import { cpSync, mkdirSync, readFileSync, rmSync, existsSync, readdirSync } from "node:fs";
import { resolve, join } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";

// read-record-repository-codec 的 prepare：整目录闭包（不做 extract-closure、不做行区间子集）。
// 上游 data/entities/readRecord/*.kt 9 文件 / 201 行原样复制；唯一外部依赖 androidx.room 由注解桩替代。
// fail-closed：上游目录缺失、.kt 文件数 != 9、总行数 != 201 → exit 2。

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = refsIdx >= 0 ? args[refsIdx + 1] : (process.env.ARKTS_PORT_CASE_REFS ?? "/mnt/d/Project/legado-with-MD3/.refs");
const caseDir = resolve(import.meta.dirname, ".");
// 独立仓（2026-11-29）：repoRoot = 上游 Android 仓（外部依赖，APK2HAP_UPSTREAM_ROOT 可重定位）
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
// 独立仓（issue #8）：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repoRoot);
const upstreamDir = resolve(repoRoot, "app/src/main/java/io/legado/app/data/entities/readRecord");
const closure = resolve(refs, "m1/read-record-repository-codec/closure-min");
const relDir = "src/main/java/io/legado/app/data/entities/readRecord";
const EXPECTED_FILES = 9;
const EXPECTED_LINES = 201;

function fail(message) {
  console.error("prepare(read-record-repository-codec): " + message);
  process.exit(2);
}

if (!existsSync(upstreamDir)) fail("上游目录缺失：" + upstreamDir);
const names = readdirSync(upstreamDir).filter((n) => n.endsWith(".kt")).sort();
if (names.length !== EXPECTED_FILES) fail(".kt 文件数必须是 " + EXPECTED_FILES + "，实际 " + names.length);
let totalLines = 0;
for (const n of names) totalLines += readFileSync(join(upstreamDir, n), "utf8").split("\n").length;
if (totalLines !== EXPECTED_LINES) fail("总行数必须是 " + EXPECTED_LINES + "，实际 " + totalLines);

rmSync(closure, { recursive: true, force: true });
mkdirSync(resolve(closure, relDir), { recursive: true });
for (const n of names) cpSync(join(upstreamDir, n), resolve(closure, relDir, n));
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
const storeOnly = [];
for (const name of ["store.ts"]) {
  const from = resolve(caseDir, "src", name);
  if (!existsSync(from)) continue;
  cpSync(from, resolve(caseDir, "src/store-only", name));
  storeOnly.push(name);
}

console.log(JSON.stringify({ ok: true, closure, files: names.length, totalLines, storeOnly }));
