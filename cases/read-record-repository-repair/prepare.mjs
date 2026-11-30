#!/usr/bin/env node
// 生成 read-record-repository-repair 的闭包（gen-golden 的 --src）。
// 闭包 = 上游 ReadRecordRepository.kt（990 行单类）的「修复 / 巡检 / 报表重建」方法族行区间子集
//        （17 块 / 376 行，逐字节照抄，块 sha 由本文件断言）
//        + data/entities/readRecord 下 6 个实体文件（整文件照抄）
//        + 边界桩（AppDatabase / ReadRecordDao / androidx.room.withTransaction / kotlinx.datetime）+ 内存 DAO 桩 + harness。
// fail-closed：上游全文 sha、逐块 sha、实体文件数与行数、桩文件缺失任一漂移即 exit 2。
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { dirname, join, resolve } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";

const CASE_ID = "read-record-repository-repair";
const args = process.argv.slice(2);
const refsIdx = args.indexOf("--refs");
const refs = refsIdx >= 0
  ? args[refsIdx + 1]
  : (process.env.ARKTS_PORT_CASE_REFS ?? "/mnt/d/Project/legado-with-MD3/.refs");
const caseDir = resolve(import.meta.dirname, ".");
// 独立仓（2026-11-29）：repoRoot = 上游 Android 仓（外部依赖，APK2HAP_UPSTREAM_ROOT 可重定位）
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
// 独立仓（issue #8）：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repoRoot);
// 本仓根 = 含 cases/ 的目录 = caseDir/../..（旧布局里它就是 harmony/ 子树根，语义不变）
const harmonyRoot = resolve(caseDir, "../..");
const closure = resolve(refs, "m1/" + CASE_ID + "/closure-min");

const UPSTREAM = resolve(repoRoot, "app/src/main/java/io/legado/app/data/repository/ReadRecordRepository.kt");
const ENTITY_DIR = resolve(repoRoot, "app/src/main/java/io/legado/app/data/entities/readRecord");

const EXPECTED_FILE_SHA = "b7940c6d17a19bae9b7bcfae5e657f90ce69aaec80e124eb893eedbc4736fdaa";
// 文件以换行结尾，split("\n") 会多出一个尾部空串：990 行 -> 991 个元素。
const EXPECTED_SPLIT_ELEMS = 991;

// 实体按「行数 + 1」（split 元素数）断言，防止上游实体漂移。
const ENTITIES = [
  ["ReadRecord.kt", 16],
  ["ReadRecordDetail.kt", 31],
  ["ReadRecordIdentity.kt", 25],
  ["ReadRecordRepairReport.kt", 14],
  ["ReadRecordSession.kt", 48],
  ["ReadRecordTimeTotals.kt", 11],
];

// [name, fromLine, toLine, sha256(块内容 + 行尾换行)]
const BLOCKS = [
  ["toDateString", 41, 42, "c3db55b9e94051f0ecb7580c7530f179cb1f0a909a7b369ca8168d76697e718f"],
  ["sessionDurationByDate", 44, 58, "98ff7ac14566a3db31cabaf6fe71e403a56e9b16cfbc49eaecf605c6ea4a6376"],
  ["listDurationByDate", 60, 63, "2acd8173015433573c41ac0d1feb8beaea18da4e6927f4b9bd58458efefa504c"],
  ["wordsByStartDate", 65, 67, "9eb521e6f752842cf098562dca702a30f50463eaa8583034eeccabcfb68de5d6"],
  ["boundsOnDate", 69, 76, "ab905db47bbb84527997e597f56a0b52e1bb822da58ca873aa45f0151719fcf0"],
  ["minPositive", 637, 641, "adb6314052f1311666e5fdbde2b4377dead727e6a6f4e142dd710e6b5536b8d6"],
  ["updateReadRecordTotal", 643, 678, "62e7e47edefa9a332b9a6aaa37cd835d656977db8f7ca1aa2d027d74faacc51c"],
  ["deleteReadRecord", 680, 690, "bc4ba234f1b91caf084ba78387afee577b08ec24b04163e6da087dcbd49a4cc1"],
  ["clearReadRecords", 692, 700, "db60ba41ec7d3b7d9a954e685bfc6958832a9e3c2d465235954ce8a1fc193571"],
  ["mergeIndependentReadRecordsInto", 702, 707, "bc34d572d9d79ee9dbc605538fef8f9031da708730e1599449b182f907a0c3a9"],
  ["mergeFamily", 709, 746, "1666a6dba78bab27e43b1f358387dad580199f0e8f76f54978225e605cc584b1"],
  ["rebuildMergedDetails", 748, 789, "c473ef830c26dba22f24aea2787285fc4d3f6958d34818b424d38481d5871483"],
  ["repairDuplicateSessions", 790, 819, "d4bcdb63f96467d851eccdb2cdbc0480895a4dd0e9e50884d0087c05b2e24a29"],
  ["rebuildDetailsAfterSessionRepair", 821, 866, "1cf09ffb190ae3cbac2c662c3d145c9cb0cf3832259154f7109ce078f6283192"],
  ["repairReadRecordIdentities", 868, 927, "b3cf2a61c4af1fddbf6951d8e150b15e951d0089c5e6e2b306903cc919ec9a24"],
  ["scanReadRecordIssues", 929, 952, "b3d3f551dbf00b61490ebea54afaf4c87930a69b8238412a3f02910c4839dbdf"],
  ["reconcileRestoredReadRecordTotals", 954, 990, "06f92ab2169e28366c113af9d692e07ca78e046f31ebbdd795edeb704f519d19"],
];

// 子集里出现的上游 import，逐条断言上游确有（防闭包缺符号）。
const IMPORTS = [
  "import androidx.room.withTransaction",
  "import io.legado.app.data.AppDatabase",
  "import io.legado.app.data.dao.ReadRecordDao",
  "import io.legado.app.data.entities.readRecord.ReadRecord",
  "import io.legado.app.data.entities.readRecord.ReadRecordDetail",
  "import io.legado.app.data.entities.readRecord.ReadRecordIdentity",
  "import io.legado.app.data.entities.readRecord.ReadRecordRepairReport",
  "import io.legado.app.data.entities.readRecord.ReadRecordSession",
  "import io.legado.app.data.entities.readRecord.ReadRecordTimeTotals",
  "import kotlinx.datetime.Instant",
  "import kotlinx.datetime.TimeZone",
  "import kotlinx.datetime.toLocalDateTime",
  "import java.time.LocalDate",
  "import java.time.ZoneId",
  "import kotlin.math.max",
  "import kotlin.math.min",
];

// 唯一的结构性删减：本片正文不碰设置仓库，故类头去掉 localPreferencesRepository（见 README「转写面（重要）」）。
const CLASS_DECL = [
  "class ReadRecordRepository(",
  "    private val dao: ReadRecordDao,",
  "    private val database: AppDatabase,",
  ") {",
  "",
];

// [case 内相对路径, 闭包内相对路径]
const STUBS = [
  ["stubs/boundary/AppDatabase.kt", "src/main/java/io/legado/app/data/AppDatabase.kt"],
  ["stubs/boundary/ReadRecordDao.kt", "src/main/java/io/legado/app/data/dao/ReadRecordDao.kt"],
  ["stubs/boundary/androidx/room/Transaction.kt", "src/main/java/androidx/room/Transaction.kt"],
  ["stubs/boundary/kotlinx/DateTime.kt", "src/main/java/kotlinx/datetime/DateTime.kt"],
  ["stubs/readrecord/ReadRecordDaoStub.kt", "src/main/java/io/legado/app/stub/readrecord/ReadRecordDaoStub.kt"],
];

// 共享桩：只取本片真正需要的子目录文件（禁止 --src cases/_shared-stubs 整目录）。
const SHARED = [
  ["cases/_shared-stubs/room/Annotations.kt", "src/main/java/androidx/room/Annotations.kt"],
  ["cases/_shared-stubs/coroutines/Scheduler.kt", "src/main/java/kotlinx/coroutines/Scheduler.kt"],
];

function fail(message) {
  console.error("prepare(" + CASE_ID + "): " + message);
  process.exit(2);
}

function sha256(text) {
  return createHash("sha256").update(text).digest("hex");
}

if (!existsSync(UPSTREAM)) fail("上游源码缺失：" + UPSTREAM);
const text = readFileSync(UPSTREAM, "utf8");
const lines = text.split("\n");
if (lines.length !== EXPECTED_SPLIT_ELEMS) {
  fail("上游行数（含尾部空串）必须是 " + EXPECTED_SPLIT_ELEMS + "，实际 " + lines.length);
}
const fileSha = sha256(text);
if (fileSha !== EXPECTED_FILE_SHA) {
  fail("上游全文 sha 漂移：期望 " + EXPECTED_FILE_SHA + "，实际 " + fileSha);
}
if (lines[0] !== "package io.legado.app.data.repository") {
  fail("上游第 1 行不是仓库包名：" + lines[0]);
}
for (const imp of IMPORTS) {
  if (!lines.includes(imp)) fail("import 不在上游：" + imp);
}

const blocks = [];
for (const [name, fromLine, toLine, expectedSha] of BLOCKS) {
  // 块内容 = 行区间原文 + 行尾换行，与上游逐字节一致。
  const block = lines.slice(fromLine - 1, toLine).join("\n") + "\n";
  const actualSha = sha256(block);
  if (actualSha !== expectedSha) {
    fail("块 " + name + "（" + fromLine + "-" + toLine + "）sha 漂移：期望 " + expectedSha + "，实际 " + actualSha);
  }
  blocks.push(block);
}

const head = [
  "package io.legado.app.data.repository",
  "",
  ...IMPORTS,
  "",
  "// 闭包子集：本片转写「修复 / 巡检 / 报表重建」方法族；未转写行区间逐一列在",
  "// cases/read-record-repository-repair/README.md 的「转写面（重要）」中。",
  ...CLASS_DECL,
];
// 上游 L990 的类结束花括号已随最后一个块带入；仅当尾块未带时才补一个，避免重复闭合。
const raw = head.concat(blocks.flatMap((b) => [b, ""])).join("\n").trimEnd();
const subset = (raw.endsWith("}") ? raw : raw + "\n}") + "\n";
if (subset.includes("override ")) fail("子集里不应出现 override");
for (let i = 0; i < blocks.length; i += 1) {
  if (!subset.includes(blocks[i])) fail("子集缺少方法块：" + BLOCKS[i][0]);
}

if (!existsSync(ENTITY_DIR)) fail("实体目录缺失：" + ENTITY_DIR);
const entityNames = ENTITIES.map(([name]) => name);
const actualEntities = readdirSync(ENTITY_DIR).filter((n) => n.endsWith(".kt")).sort();
if (actualEntities.length !== 9) fail("上游实体文件数必须是 9，实际 " + actualEntities.length);
let entityLines = 0;
for (const [name, expectedSplitElems] of ENTITIES) {
  if (!actualEntities.includes(name)) fail("实体文件缺失：" + name);
  const entityText = readFileSync(join(ENTITY_DIR, name), "utf8");
  const count = entityText.split("\n").length;
  if (count !== expectedSplitElems) fail("实体 " + name + " split 元素数必须是 " + expectedSplitElems + "，实际 " + count);
  entityLines += count - 1;
}

rmSync(closure, { recursive: true, force: true });
const entryRel = "src/main/java/io/legado/app/data/repository/ReadRecordRepository.kt";
mkdirSync(dirname(resolve(closure, entryRel)), { recursive: true });
writeFileSync(resolve(closure, entryRel), subset);

const entOut = resolve(closure, "src/main/java/io/legado/app/data/entities/readRecord");
mkdirSync(entOut, { recursive: true });
for (const name of entityNames) cpSync(join(ENTITY_DIR, name), join(entOut, name));

for (const [rel, dstRel] of SHARED) {
  const src = resolve(harmonyRoot, rel);
  if (!existsSync(src)) fail("共享桩缺失：" + src);
  mkdirSync(dirname(resolve(closure, dstRel)), { recursive: true });
  cpSync(src, resolve(closure, dstRel));
}
for (const [rel, dstRel] of STUBS) {
  const src = resolve(caseDir, rel);
  if (!existsSync(src)) fail("边界桩缺失：" + src);
  mkdirSync(dirname(resolve(closure, dstRel)), { recursive: true });
  cpSync(src, resolve(closure, dstRel));
}
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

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

function walk(dir, out) {
  for (const name of readdirSync(dir)) {
    const abs = join(dir, name);
    if (statSync(abs).isDirectory()) walk(abs, out);
    else if (name.endsWith(".kt")) out.push(abs.slice(dir.length + 1));
  }
  return out;
}
const ktFiles = walk(closure, []).sort();

console.log(JSON.stringify({
  ok: true, closure, entry: entryRel, fileSha,
  upstreamLines: lines.length - 1,
  subsetLines: subset.split("\n").length - 1,
  blockCount: blocks.length,
  blockLines: blocks.reduce((total, b) => total + (b.split("\n").length - 1), 0),
  entityFiles: ENTITIES.length, entityLines,
  ktFiles, storeOnly,
}, null, 2));
