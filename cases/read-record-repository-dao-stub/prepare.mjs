import { cpSync, mkdirSync, readFileSync, writeFileSync, rmSync, existsSync, readdirSync } from "node:fs";
import { resolve, join } from "node:path";

// read-record-repository-dao-stub 的 prepare：闭包 = 上游真文件（DAO 接口 + 9 实体）+ 共享 room/coroutines 桩 + 本 case 的替身 + harness。
// 共享桩从 cases/_shared-stubs 复制进闭包（只读复制，不改源目录）。fail-closed：上游缺文件/行数不符 → exit 2。

const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = refsIdx >= 0 ? args[refsIdx + 1] : (process.env.ARKTS_PORT_CASE_REFS ?? "/mnt/d/Project/legado-with-MD3/.refs");
const caseDir = resolve(import.meta.dirname, ".");
const repoRoot = resolve(caseDir, "../../..");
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
// 注意：不复制 sharedRoom/Annotations.kt —— 它缺 @Entity(primaryKeys=)，本 case 用 manual-extractions 提供
for (const [src, dstRel] of [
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

// manual-extractions 由 stubs/androidx_room.kt 生成（单一来源，避免「改了桩但错误不变」）
const roomStubContent = readFileSync(resolve(caseDir, "stubs/androidx_room.kt"), "utf8");
writeFileSync(resolve(caseDir, "manual-extractions.json"),
  JSON.stringify({ version: 1, boundarySymbols: ["androidx.room"],
    stubs: [{ symbol: "androidx.room", path: "stubs/androidx_room.kt", content: roomStubContent }] }, null, 2) + "\n");

mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
const storeOnly = [];
for (const name of ["store.ts"]) {
  const from = resolve(caseDir, "src", name);
  if (!existsSync(from)) continue;
  cpSync(from, resolve(caseDir, "src/store-only", name));
  storeOnly.push(name);
}

console.log(JSON.stringify({ ok: true, closure, entityFiles: entityNames.length, upstreamLines, storeOnly }));
