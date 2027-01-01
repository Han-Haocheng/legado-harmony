#!/usr/bin/env node
/**
 * ai-message-parts 的 prepare 阶段（fail-closed）：
 *
 *  1) 闭包自举：在**全新空 refs 目录**下，若 refs/b2/<id>/closure-min 里没有入口文件，就地跑
 *     extract-closure（--root <repo>/app，缩根避免把工具自己的 cases/* 收进闭包）；抽取失败即
 *     非 0 退出，不往下走（不许拿半成品闭包去产 golden）。
 *  2) 闭包保持干净：删掉闭包内的 stubs/（stub 只允许经 --manual-extractions 内联）。
 *  3) PATH shim 就位：kotlinc / kotlin 两个 shim + deps.cp 生成到 out/case/<id>/bin，把上游同版本
 *     的 kotlinx.serialization jar 注入编译与运行期。jar 按 CASE_GRADLE_CACHE → ~/.gradle
 *     → /opt/android-sdk/gradle 的缓存根顺序解析，缺任何一个即 fail-closed。
 *  4) harness 就位：cases/<id>/harness/Main.kt → 闭包根。
 *  5) store-only 产物：cases/<id>/src/*.ts（除 replay.ts）→ src/store-only/（adapt-arkts 只吃这一层）。
 *
 * 用法：node cases/ai-message-parts/prepare.mjs --refs <refs>
 */
import { chmodSync, cpSync, existsSync, mkdirSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, isAbsolute, join, resolve } from "node:path";
import { spawnSync } from "node:child_process";
import { assertUpstreamPin, assertUpstreamPinForExtraction } from "../../scripts/upstream-pin.mjs";

const CASE_ID = "ai-message-parts";
const ENTRY_REL = "src/main/java/io/legado/app/domain/model/AiMessageParts.kt";
const SERIALIZATION_VERSION = "1.11.0";
const ANNOTATION_HINT = "1.10.0";

const caseDir = resolve(import.meta.dirname, ".");
// 独立仓（2026-11-29）：repoRoot = 上游 Android 仓（外部依赖，APK2HAP_UPSTREAM_ROOT 可重定位）
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
// 本仓根 = 含 cases/ 的目录 = caseDir/../..（binDir 落在本仓 out/）
const harmonyRoot = resolve(caseDir, "../..");
const APK2HAP_BIN = process.env.APK2HAP_BIN ?? resolve(process.env.HOME ?? "", ".local/bin/apk2hap");
if (!existsSync(APK2HAP_BIN)) {
  console.error("prepare(" + CASE_ID + "): 找不到 apk2hap CLI：" + APK2HAP_BIN + "（安装 npm i -g apk2hap-cli，或设 APK2HAP_BIN）");
  process.exit(2);
}

function fail(message) {
  console.error("prepare(" + CASE_ID + "): " + message);
  process.exit(2);
}

const argv = process.argv.slice(2);
const refsIndex = argv.indexOf("--refs");
const envRefs = process.env.ARKTS_PORT_CASE_REFS;
const rawRefs = refsIndex >= 0 ? argv[refsIndex + 1] : envRefs;
if (refsIndex >= 0 && (rawRefs === undefined || rawRefs.startsWith("--"))) fail("--refs 需要一个值");
const refs = rawRefs !== undefined && rawRefs !== ""
  ? (isAbsolute(rawRefs) ? rawRefs : resolve(process.cwd(), rawRefs))
  : join(harmonyRoot, "refs");

const closure = join(refs, "b2", CASE_ID, "closure-min");
const entryAbs = join(closure, ENTRY_REL);

// 0) 上游 pin gate（issue #8 / gh#21）：必须在**本文件第一个写操作之前**。
//    旧位置在 mkdirSync/cpSync 之后：脏 upstream 时会先覆写 refs 产物再 rc=3（save-marking 实测脏标记被抹掉）。
//    这里用只校「UPSTREAM.lock files: 清单」的静态校验（无 HEAD 要求）：上游 HEAD 漂移但被读文件逐字节一致时仍放行；
//    把 HEAD 严格的 ForExtraction 提前到无条件位置会让 9 个 case 在缓存闭包路径上误红（实测），故分工如上。
assertUpstreamPin(repoRoot);


// ---- 1) 闭包自举 -----------------------------------------------------------
if (!existsSync(entryAbs)) {
  // 独立仓（issue #8）：extract-closure 按整棵上游树重抽闭包，文件清单管不住 → 必须核对上游 HEAD == pin。
  // gh#21：HEAD 严格校验留在自举路径内，但要先于本分支第一个写操作（mkdirSync）。
  assertUpstreamPinForExtraction(repoRoot, ENTRY_REL);
  mkdirSync(dirname(closure), { recursive: true });
  const extract = spawnSync(
    APK2HAP_BIN,
    [
      "extract-closure",
      "--root", join(repoRoot, "app"),
      "--entry", ENTRY_REL,
      "--out", closure,
      "--report", join(refs, "logs", CASE_ID, "closure.json"),
      "--json",
    ],
    { cwd: repoRoot, encoding: "utf8" },
  );
  if (extract.status !== 0) {
    const tail = String(extract.stderr ?? extract.error?.message ?? "").trim().split("\n").slice(-4).join(" | ");
    fail("闭包自举失败（extract-closure exit " + String(extract.status) + "）：" + tail);
  }
  if (!existsSync(entryAbs)) fail("闭包自举后仍缺入口文件：" + entryAbs);
}

// ---- 2) 闭包保持干净 -------------------------------------------------------
rmSync(join(closure, "stubs"), { recursive: true, force: true });

// ---- 3) PATH shim ---------------------------------------------------------
const cacheCandidates = [];
if (process.env.CASE_GRADLE_CACHE !== undefined && process.env.CASE_GRADLE_CACHE !== "") {
  cacheCandidates.push(process.env.CASE_GRADLE_CACHE);
}
// 本机既有缓存位置：用户 gradle 缓存与 Android SDK 自带的 gradle 缓存（CASE_GRADLE_CACHE 优先）
cacheCandidates.push(join(homedir(), ".gradle", "caches", "modules-2", "files-2.1"));
cacheCandidates.push("/opt/android-sdk/gradle/caches/modules-2/files-2.1");
const cacheRoots = cacheCandidates.filter((dir) => existsSync(dir));
const cacheRootDesc = (cacheRoots.length > 0 ? cacheRoots : cacheCandidates).join(", ");

function pickJar(groupDir, artifact, version) {
  for (const cacheRoot of cacheRoots) {
    const versionDir = join(cacheRoot, groupDir, artifact, version);
    if (!existsSync(versionDir)) continue;
    for (const hash of readdirSync(versionDir)) {
      const dir = join(versionDir, hash);
      if (!statSync(dir).isDirectory()) continue;
      for (const file of readdirSync(dir)) {
        if (file.endsWith(".jar") && !file.endsWith("-sources.jar")) return join(dir, file);
      }
    }
  }
  return null;
}

function pickAnyVersionJar(groupDir, artifact) {
  for (const cacheRoot of cacheRoots) {
    const artifactDir = join(cacheRoot, groupDir, artifact);
    if (!existsSync(artifactDir)) continue;
    const versions = readdirSync(artifactDir).sort().reverse();
    for (const version of versions) {
      const jar = pickJar(groupDir, artifact, version);
      if (jar !== null) return jar;
    }
  }
  return null;
}

const jsonJar = pickJar("org.jetbrains.kotlinx", "kotlinx-serialization-json-jvm", SERIALIZATION_VERSION);
const coreJar = pickJar("org.jetbrains.kotlinx", "kotlinx-serialization-core-jvm", SERIALIZATION_VERSION);
const annotationJar = pickJar("androidx.annotation", "annotation-jvm", ANNOTATION_HINT) !== null
  ? pickJar("androidx.annotation", "annotation-jvm", ANNOTATION_HINT)
  : (pickAnyVersionJar("androidx.annotation", "annotation-jvm") !== null
    ? pickAnyVersionJar("androidx.annotation", "annotation-jvm")
    : pickAnyVersionJar("androidx.annotation", "annotation"));
if (jsonJar === null) fail("gradle 缓存里找不到 kotlinx-serialization-json-jvm:" + SERIALIZATION_VERSION + "（" + cacheRootDesc + "）");
if (coreJar === null) fail("gradle 缓存里找不到 kotlinx-serialization-core-jvm:" + SERIALIZATION_VERSION + "（" + cacheRootDesc + "）");
if (annotationJar === null) fail("gradle 缓存里找不到 androidx.annotation（" + cacheRootDesc + "）");

const pluginCandidates = [
  "/usr/share/kotlin/lib/kotlinx-serialization-compiler-plugin.jar",
  "/usr/lib/kotlin/lib/kotlinx-serialization-compiler-plugin.jar",
];
let pluginJar = null;
for (const candidate of pluginCandidates) {
  if (existsSync(candidate)) {
    pluginJar = candidate;
    break;
  }
}
if (pluginJar === null) fail("缺 kotlinx-serialization 编译器插件（" + pluginCandidates.join(" / ") + "）");

const deps = [jsonJar, coreJar, annotationJar].join(":");
const binDir = join(harmonyRoot, "out", "case", CASE_ID, "bin");
mkdirSync(binDir, { recursive: true });
writeFileSync(join(binDir, "deps.cp"), deps + "\n");

const kotlincShim = [
  "#!/bin/bash",
  "# 由 cases/" + CASE_ID + "/prepare.mjs 生成：给 gen-golden 的 kotlinc 注入串行化插件与依赖",
  "exec /usr/bin/kotlinc -Xplugin=" + pluginJar + " -cp \"$(cat \"$(dirname \"$0\")/deps.cp\")\" \"$@\"",
  "",
].join("\n");

const kotlinShim = [
  "#!/usr/bin/env node",
  "// 由 cases/" + CASE_ID + "/prepare.mjs 生成：给 gen-golden 的 kotlin 运行器把串行化运行时补进 -cp",
  "import { spawnSync } from \"node:child_process\";",
  "import { readFileSync } from \"node:fs\";",
  "import { dirname, join } from \"node:path\";",
  "import { fileURLToPath } from \"node:url\";",
  "const deps = readFileSync(join(dirname(fileURLToPath(import.meta.url)), \"deps.cp\"), \"utf8\").trim();",
  "const argv = process.argv.slice(2);",
  "const out = [];",
  "for (let i = 0; i < argv.length; i += 1) {",
  "  if ((argv[i] === \"-cp\" || argv[i] === \"-classpath\") && i + 1 < argv.length) {",
  "    out.push(argv[i], argv[i + 1] + \":\" + deps);",
  "    i += 1;",
  "    continue;",
  "  }",
  "  out.push(argv[i]);",
  "}",
  "const result = spawnSync(\"/usr/bin/kotlin\", out, { stdio: \"inherit\" });",
  "process.exit(result.status === null ? 1 : result.status);",
  "",
].join("\n");

writeFileSync(join(binDir, "kotlinc"), kotlincShim);
writeFileSync(join(binDir, "kotlin"), kotlinShim);
chmodSync(join(binDir, "kotlinc"), 0o755);
chmodSync(join(binDir, "kotlin"), 0o755);

// ---- 4) harness 就位 ------------------------------------------------------
const harness = join(caseDir, "harness", "Main.kt");
if (!existsSync(harness)) fail("缺 harness：" + harness);
cpSync(harness, join(closure, "Main.kt"));

// ---- 5) store-only 产物 ---------------------------------------------------
const srcDir = join(caseDir, "src");
const storeOnly = join(srcDir, "store-only");
mkdirSync(storeOnly, { recursive: true });
const copied = [];
for (const file of readdirSync(srcDir)) {
  if (!file.endsWith(".ts") || file === "replay.ts") continue;
  cpSync(join(srcDir, file), join(storeOnly, file));
  copied.push(file);
}
if (copied.length === 0) fail("src/ 下没有可适配的 .ts 生产文件（replay.ts 不算）");

console.log(JSON.stringify({
  ok: true,
  caseId: CASE_ID,
  refs,
  closure,
  harness: "harness/Main.kt",
  stubsInClosure: existsSync(join(closure, "stubs")),
  shimDir: binDir,
  jars: { json: jsonJar, core: coreJar, annotation: annotationJar, plugin: pluginJar },
  storeOnly: copied,
}));
