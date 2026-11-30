import { cpSync, mkdirSync, readFileSync, writeFileSync, rmSync, existsSync, readdirSync, statSync } from "node:fs";
import { resolve, dirname, join } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";

// read-settings-repository-writes 的 prepare：从上游 ReadSettingsRepository.kt 按行切片出「写路径子集入口」。
//
// 为什么是子集入口而不是整文件闭包（实测结论，见 README「闭包与切片」）：
//   1) 整文件闭包 8 文件 / 2098 行，超过 s-tier 尺寸上限（10 文件 / 1500 行）；
//   2) 按方法族 stub 读路径编译不过：读路径（compatDs* + ReadSettings 90 字段映射）与 97 个 setter 在同一个
//      编译单元，实测 stub 后 115 处类型错误（Preferences.Key<T> vs String / too many arguments / T 无法推断）。
//   因此入口是上游文件的行区间副本：97 个 setter 逐行照抄（不改一字），闭包里没有读路径代码。
//
// fail-closed：上游缺失、set 方法数不是 97、子集里出现 override → exit 2。

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = refsIdx >= 0 ? args[refsIdx + 1] : (process.env.ARKTS_PORT_CASE_REFS ?? "/mnt/d/Project/legado-with-MD3/.refs");
const caseDir = resolve(import.meta.dirname, ".");
// 独立仓（2026-11-29）：repoRoot = 上游 Android 仓（外部依赖，APK2HAP_UPSTREAM_ROOT 可重定位）
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
// 独立仓（issue #8）：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repoRoot);
const upstream = resolve(repoRoot, "app/src/main/java/io/legado/app/data/repository/ReadSettingsRepository.kt");
const closure = resolve(refs, "m1/read-settings-repository-writes/closure-min");
const entryRel = "src/main/java/io/legado/app/data/repository/ReadSettingsRepository.kt";
const EXPECTED_SETTERS = 97;

function fail(message) {
  console.error("prepare(read-settings-repository-writes): " + message);
  process.exit(2);
}

function count(text, ch) {
  return text.split(ch).length - 1;
}

if (!existsSync(upstream)) fail("上游源码缺失：" + upstream);
const lines = readFileSync(upstream, "utf8").split("\n");
const blocks = [];
let i = 0;
while (i < lines.length) {
  if (!lines[i].trim().startsWith("suspend fun set")) {
    i++;
    continue;
  }
  const start = i;
  let depth = count(lines[i], "{") - count(lines[i], "}");
  i++;
  if (depth <= 0) {
    while (i < lines.length && !lines[i].trim().endsWith(")")) i++;
    i++;
  } else {
    while (i < lines.length && depth > 0) {
      depth += count(lines[i], "{") - count(lines[i], "}");
      i++;
    }
  }
  blocks.push(lines.slice(start, i));
}
if (blocks.length !== EXPECTED_SETTERS) fail("上游应含 " + EXPECTED_SETTERS + " 个 set 方法，实际 " + blocks.length);

const head = [
  "package io.legado.app.data.repository",
  "",
  "import io.legado.app.constant.PreferKey",
  "",
  "/** 上游 ReadSettingsRepository.kt 的写路径子集（97 个 setter 逐行照抄）。 */",
  "class ReadSettingsRepository(",
  "    private val settingsRepository: SettingsRepository,",
  ") {",
];
const body = [];
for (const block of blocks) {
  body.push(...block);
  body.push("");
}
const boundary = [
  "",
  "/** 边界声明：真实 SettingsRepository 是上游同文件的 datastore / 迁移实现（平台面），",
  " *  本 case 只保留写入口，语义见 README「边界 stub」。 */",
  "interface SettingsRepository {",
  "    suspend fun putString(key: String, value: String)",
  "    suspend fun putStrings(values: Map<String, String>)",
  "    suspend fun putInt(key: String, value: Int)",
  "    suspend fun putBoolean(key: String, value: Boolean)",
  "    suspend fun putFloat(key: String, value: Float)",
  "}",
];
const subset = head.concat(body, ["}"], boundary, [""]).join("\n");
if (subset.includes("override ")) fail("子集里不应出现 override（读路径成员必须排除在外）");

rmSync(closure, { recursive: true, force: true });
mkdirSync(dirname(resolve(closure, entryRel)), { recursive: true });
writeFileSync(resolve(closure, entryRel), subset);
const preferKey = resolve(repoRoot, "app/src/main/java/io/legado/app/constant/PreferKey.kt");
if (!existsSync(preferKey)) fail("上游 PreferKey.kt 缺失：" + preferKey);
const preferRel = "src/main/java/io/legado/app/constant/PreferKey.kt";
mkdirSync(dirname(resolve(closure, preferRel)), { recursive: true });
cpSync(preferKey, resolve(closure, preferRel));
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

function walk(dir, out) {
  for (const name of readdirSync(dir)) {
    const abs = join(dir, name);
    if (statSync(abs).isDirectory()) walk(abs, out);
    else if (name.endsWith(".kt")) out.push(abs);
  }
  return out;
}
const ktFiles = walk(closure, []).map((p) => p.slice(closure.length + 1)).sort();
const setters = (subset.match(/suspend fun set/g) ?? []).length;

mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
const storeOnly = [];
for (const name of ["store.ts"]) {
  const from = resolve(caseDir, "src", name);
  if (!existsSync(from)) continue;
  cpSync(from, resolve(caseDir, "src/store-only", name));
  storeOnly.push(name);
}

console.log(JSON.stringify({ ok: true, closure, entry: entryRel, setters,
  subsetLines: subset.split("\n").length, ktFiles, storeOnly }));
