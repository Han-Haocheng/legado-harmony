import { cpSync, mkdirSync, readFileSync, writeFileSync, rmSync, existsSync, readdirSync } from "node:fs";
import { resolve, join } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";

// read-record-repository-dao-stub 的 prepare：闭包 = 上游真文件（DAO 接口 + 9 实体）+ 共享 room/coroutines 桩 + 本 case 的替身 + harness。
// 共享桩从 cases/_shared-stubs 复制进闭包（只读复制，不改源目录）。fail-closed：上游缺文件/行数不符 → exit 2。

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = refsIdx >= 0 ? args[refsIdx + 1] : (process.env.ARKTS_PORT_CASE_REFS ?? "/mnt/d/Project/legado-with-MD3/.refs");
const caseDir = resolve(import.meta.dirname, ".");
// 独立仓（2026-11-29）：repoRoot = 上游 Android 仓（外部依赖，APK2HAP_UPSTREAM_ROOT 可重定位）
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
// 独立仓（issue #8）：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repoRoot);
// 本仓根 = 含 cases/ 的目录 = caseDir/../..（旧布局里它就是 harmony/ 子树根，语义不变）
const harmonyRoot = resolve(caseDir, "../..");
const closure = resolve(refs, "m1/read-record-repository-dao-stub/closure-min");
const EXPECTED_UPSTREAM_LINES = 594;

function fail(message) {
  console.error("prepare(read-record-repository-dao-stub): " + message);
  process.exit(2);
}

const daoRel = "app/src/main/java/io/legado/app/data/dao/ReadRecordDao.kt";
const entitiesRel = "app/src/main/java/io/legado/app/data/entities/readRecord";
const daoAbs = resolve(repoRoot, daoRel);
const entitiesAbs = resolve(repoRoot, entitiesRel);
if (!existsSync(daoAbs)) fail("上游 DAO 缺失：" + daoAbs);
if (!existsSync(entitiesAbs)) fail("上游实体目录缺失：" + entitiesAbs);

const entityNames = readdirSync(entitiesAbs).filter((n) => n.endsWith(".kt")).sort();
if (entityNames.length !== 9) fail("实体文件数必须是 9，实际 " + entityNames.length);
let upstreamLines = readFileSync(daoAbs, "utf8").split("\n").length;
for (const n of entityNames) upstreamLines += readFileSync(join(entitiesAbs, n), "utf8").split("\n").length;
if (upstreamLines !== EXPECTED_UPSTREAM_LINES) fail("上游总行数必须是 " + EXPECTED_UPSTREAM_LINES + "，实际 " + upstreamLines);

rmSync(closure, { recursive: true, force: true });
const daoDir = resolve(closure, "src/main/java/io/legado/app/data/dao");
const entDir = resolve(closure, "src/main/java/io/legado/app/data/entities/readRecord");
mkdirSync(daoDir, { recursive: true });
mkdirSync(entDir, { recursive: true });
cpSync(daoAbs, resolve(daoDir, "ReadRecordDao.kt"));
for (const n of entityNames) cpSync(join(entitiesAbs, n), resolve(entDir, n));

// 共享桩（复制，不改源）
const sharedRoom = resolve(harmonyRoot, "cases/_shared-stubs/room");
const sharedCoroutines = resolve(harmonyRoot, "cases/_shared-stubs/coroutines");
for (const [src, dstRel] of [
  [resolve(sharedRoom, "Annotations.kt"), "src/main/java/androidx/room/Annotations.kt"],
  [resolve(sharedRoom, "Runtime.kt"), "src/main/java/io/legado/app/stub/room/Runtime.kt"],
  [resolve(sharedCoroutines, "Flow.kt"), "src/main/java/kotlinx/coroutines/flow/Flow.kt"],
]) {
  if (!existsSync(src)) fail("共享桩缺失：" + src);
  mkdirSync(resolve(closure, dstRel, ".."), { recursive: true });
  cpSync(src, resolve(closure, dstRel));
}

// 替身 + harness
const stubDst = resolve(closure, "src/main/java/io/legado/app/stub/readrecord");
mkdirSync(stubDst, { recursive: true });
cpSync(resolve(caseDir, "stubs/readrecord/ReadRecordDaoStub.kt"), resolve(stubDst, "ReadRecordDaoStub.kt"));
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

// 注解唯一来源 = cases/_shared-stubs/room/Annotations.kt（复制进闭包）；本 case 不再自带注解桩
writeFileSync(resolve(caseDir, "manual-extractions.json"),
  JSON.stringify({ version: 1, boundarySymbols: [], stubs: [] }, null, 2) + "\n");

mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
const storeOnly = [];
for (const name of ["store.ts"]) {
  const from = resolve(caseDir, "src", name);
  if (!existsSync(from)) continue;
  cpSync(from, resolve(caseDir, "src/store-only", name));
  storeOnly.push(name);
}

console.log(JSON.stringify({ ok: true, closure, entityFiles: entityNames.length, upstreamLines, storeOnly }));
