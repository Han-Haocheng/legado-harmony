import { cpSync, mkdirSync, readFileSync, writeFileSync, rmSync, existsSync, readdirSync, statSync } from "node:fs";
import { createHash } from "node:crypto";
import { resolve, dirname, join } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";

// read-record-repository-delete 的 prepare：闭包 = 上游 ReadRecordRepository.kt 的「delete 方法族」行区间子集
// （9 个方法块逐字节照抄）+ delete 链真正用到的 4 个 readRecord 实体 + 共享 room 桩 + 边界桩 + harness。
//
// 与 save 切片同属一份 990 行真文件的方法族子集；两切片共享的块（toDateString / durationByDate / wordsByStartDate /
// boundsOnDate / updateReadRecordTotal）在各自 README 里都点名，完成度按「各自驱动面」计，不重复计。
// 本 prepare 只做机械切片，不改一行上游源码；任何一块抽错（sha/行数不符）就 exit 2。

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
const closure = resolve(refs, "m1/read-record-repository-delete/closure-min");

const UPSTREAM = resolve(repoRoot, "app/src/main/java/io/legado/app/data/repository/ReadRecordRepository.kt");
const ENTITY_DIR = resolve(repoRoot, "app/src/main/java/io/legado/app/data/entities/readRecord");

// 与 save 切片同一份上游真文件（990 行 / sha 相同），上游一改就必须重测两条切片。
const EXPECTED_FILE_SHA = "b7940c6d17a19bae9b7bcfae5e657f90ce69aaec80e124eb893eedbc4736fdaa";
// 文件以换行结尾，split("\n") 会多出一个尾部空串：990 行 -> 991 个元素。
const EXPECTED_SPLIT_ELEMS = 991;

// delete 链用到的实体（ReadRecordIdentity/AliasDecision 不参与删除路径；TimelineDay/RepairReport/HomeRecentBookRow 更不在）
const ENTITIES = [
  ["ReadRecord.kt", 16],
  ["ReadRecordDetail.kt", 31],
  ["ReadRecordSession.kt", 48],
  ["ReadRecordTimeTotals.kt", 11],
];

// delete 方法族：9 个块（按上游行号升序；sha 是块内容的指纹，含 KDoc）
const BLOCKS = [
  ["toDateString", 41, 42, "cc134028c7c3e985165d4e9eadce815393dd7337ca2a403f40474b23f574460a"],
  ["sessionDurationByDate", 44, 58, "f929992bebfd6df0e4423c664120809ea698d6017a0e5410d02ee0aeecf4c370"],
  ["listDurationByDate", 60, 63, "f49158d6f008a19bcd5848c01f619313c8e58724979a5f2d98866b6745cca3a8"],
  ["wordsByStartDate", 65, 67, "f0ebc282017dd61a4d0624cf73da955abda2fae3c2134715751e3dd3ada7a9a0"],
  ["boundsOnDate", 69, 76, "e6ef20a8d009dc36533524b65424b04f7c09f0522b2357a5fe9d9d9a35927bdd"],
  ["deleteDetail", 490, 524, "f06b6f8b6fd13e190942470836aa0f3e97aa913ad439faaef77d17b8225e7305"],
  ["deleteSession", 526, 601, "98e34d71da6050d28aa37eca019e943711aebee28adef1e2e085b76f44ab7b73"],
  ["rebuildDetailsAfterSessionMutation", 603, 635, "b6fb8953ed81964f5521efaf74002fd8836e6046c596667d082d398669440469"],
  ["updateReadRecordTotal", 643, 678, "0c5936d268fcd7f7311a4f167fff5ea3623fc9f13a9cd8e7751d6c4d3397bf89"],
];

const IMPORTS = [
  "import io.legado.app.data.AppDatabase",
  "import io.legado.app.data.dao.ReadRecordDao",
  "import io.legado.app.data.entities.readRecord.ReadRecord",
  "import io.legado.app.data.entities.readRecord.ReadRecordDetail",
  "import io.legado.app.data.entities.readRecord.ReadRecordSession",
  "import io.legado.app.data.entities.readRecord.ReadRecordTimeTotals",
  "import io.legado.app.data.entities.readRecord.CONTINUOUS_READ_SESSION_GAP_MILLIS",
  "import kotlinx.datetime.Instant",
  "import kotlinx.datetime.TimeZone",
  "import kotlinx.datetime.toLocalDateTime",
  "import java.time.LocalDate",
  "import java.time.ZoneId",
];

const CLASS_DECL = [
  "class ReadRecordRepository(",
  "    private val dao: ReadRecordDao,",
  "    private val database: AppDatabase,",
  ") {",
];

const STUBS = [
  ["stubs/boundary/AppDatabase.kt", "src/main/java/io/legado/app/data/AppDatabase.kt"],
  ["stubs/boundary/ReadRecordDao.kt", "src/main/java/io/legado/app/data/dao/ReadRecordDao.kt"],
  ["stubs/boundary/kotlinx/DateTime.kt", "src/main/java/kotlinx/datetime/DateTime.kt"],
  ["stubs/readrecord/ReadRecordDaoStub.kt", "src/main/java/io/legado/app/stub/readrecord/ReadRecordDaoStub.kt"],
];

const SHARED = [
  ["cases/_shared-stubs/room/Annotations.kt", "src/main/java/androidx/room/Annotations.kt"],
  ["cases/_shared-stubs/room/Runtime.kt", "src/main/java/io/legado/app/stub/room/Runtime.kt"],
];

function fail(message) {
  console.error("prepare(read-record-repository-delete): " + message);
  process.exit(2);
}

function sha256(text) {
  return createHash("sha256").update(text, "utf8").digest("hex");
}

if (!existsSync(UPSTREAM)) fail("上游源码缺失：" + UPSTREAM);
const text = readFileSync(UPSTREAM, "utf8");
const lines = text.split("\n");
if (lines.length !== EXPECTED_SPLIT_ELEMS) fail("上游行数（含尾部空串）必须是 " + EXPECTED_SPLIT_ELEMS + "，实际 " + lines.length);
const fileSha = sha256(text);
if (fileSha !== EXPECTED_FILE_SHA) fail("上游全文 sha 漂移：期望 " + EXPECTED_FILE_SHA + "，实际 " + fileSha);

for (const imp of IMPORTS) {
  if (!lines.includes(imp)) fail("import 不在上游：" + imp);
}

const blocks = [];
for (const [name, fromLine, toLine, expectedSha] of BLOCKS) {
  const block = lines.slice(fromLine - 1, toLine).join("\n");
  const actualSha = sha256(block);
  if (actualSha !== expectedSha) {
    fail("块 " + name + "（L" + fromLine + "-" + toLine + "）sha 不符：期望 " + expectedSha + "，实际 " + actualSha);
  }
  blocks.push(block);
}

const head = [
  "package io.legado.app.data.repository",
  "",
  ...IMPORTS,
  "",
  "// 本文件由 cases/read-record-repository-delete/prepare.mjs 生成。",
  "// 内容 = 上游 ReadRecordRepository.kt 的 delete 方法族（9 个方法块）逐字节切片，未重写任何一行上游代码；",
  "// 未包含的方法族见 case README「未覆盖」。",
  "",
  ...CLASS_DECL,
];
const subset = head.concat(blocks.flatMap((b) => [b, ""]), ["}", ""]).join("\n");
if (subset.includes("override ")) fail("子集里不应出现 override");
blocks.forEach((block, i) => {
  if (!subset.includes(block)) fail("子集缺少方法块：" + BLOCKS[i][0]);
});

if (!existsSync(ENTITY_DIR)) fail("实体目录缺失：" + ENTITY_DIR);
let entityLines = 0;
const entityNames = ENTITIES.map(([name]) => name);
const actualEntities = readdirSync(ENTITY_DIR).filter((n) => n.endsWith(".kt")).sort();
if (actualEntities.length !== 9) fail("上游实体文件数必须是 9，实际 " + actualEntities.length);
for (const [name, expectedLines] of ENTITIES) {
  if (!actualEntities.includes(name)) fail("实体文件缺失：" + name);
  const count = readFileSync(join(ENTITY_DIR, name), "utf8").split("\n").length;
  if (count !== expectedLines) fail("实体 " + name + " 行数必须是 " + expectedLines + "，实际 " + count);
  entityLines += expectedLines;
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

// 只把转写面（store.ts）给 adapt：harness/replay 不进 adapt（PIPELINE 已知坑「harness 不要喂 adapt」）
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
  upstreamLines: lines.length, subsetLines: subset.split("\n").length,
  blockLines: blocks.reduce((total, b) => total + b.split("\n").length, 0),
  entityFiles: entityNames.length, entityLines, ktFiles, storeOnly,
}));
