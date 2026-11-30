import { cpSync, mkdirSync, readFileSync, writeFileSync, rmSync, existsSync, readdirSync, statSync } from "node:fs";
import { createHash } from "node:crypto";
import { resolve, dirname, join } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";

// read-record-repository-progress-save 的 prepare：闭包 = 上游 ReadRecordRepository.kt 的「save 方法族」行区间子集
// （15 个方法块逐字节照抄）+ save 路径真正用到的 6 个 readRecord 实体 + 共享 room/coroutines 桩 + 边界桩 + harness。
//
// 为什么是行区间子集而不是整文件闭包（实测结论，见 README「闭包与切片」）：
//   1) 上游 ReadRecordRepository.kt 是 990 行单类，整文件闭包会拖进 delete/repair/reassign/stats 等 20+ 个方法族；
//   2) 按「方法族」拆子 case 是尺寸上限内唯一可行的切法（s-tier 循环：超限按方法族拆，逐条声明未覆盖）。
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
const closure = resolve(refs, "m1/read-record-repository-progress-save/closure-min");

const UPSTREAM = resolve(repoRoot, "app/src/main/java/io/legado/app/data/repository/ReadRecordRepository.kt");
const ENTITY_DIR = resolve(repoRoot, "app/src/main/java/io/legado/app/data/entities/readRecord");

// 上游全文指纹：只有上游真的改动时才需要重测（改了就重跑本 prepare 拿新 sha，不许放宽）。
const EXPECTED_FILE_SHA = "b7940c6d17a19bae9b7bcfae5e657f90ce69aaec80e124eb893eedbc4736fdaa";
// 文件以换行结尾，split("\n") 会多出一个尾部空串：990 行 -> 991 个元素。
const EXPECTED_SPLIT_ELEMS = 991;

// save 路径用到的实体（其余 3 个：HomeRecentBookRow / ReadRecordRepairReport / ReadRecordTimelineDay 不在本切片内）
// 行数 = split("\n") 后的元素数（文件都以换行结尾，比 wc -l 多 1）。
const ENTITIES = [
  ["ReadRecord.kt", 16],
  ["ReadRecordDetail.kt", 31],
  ["ReadRecordSession.kt", 48],
  ["ReadRecordIdentity.kt", 25],
  ["ReadRecordAliasDecision.kt", 34],
  ["ReadRecordTimeTotals.kt", 11],
];

// save 方法族：15 个块（按上游行号升序，逐字节照抄；sha 是块内同的指纹，含 KDoc）
const BLOCKS = [
  ["toDateString", 41, 42, "cc134028c7c3e985165d4e9eadce815393dd7337ca2a403f40474b23f574460a"],
  ["sessionDurationByDate", 44, 58, "f929992bebfd6df0e4423c664120809ea698d6017a0e5410d02ee0aeecf4c370"],
  ["listDurationByDate", 60, 63, "f49158d6f008a19bcd5848c01f619313c8e58724979a5f2d98866b6745cca3a8"],
  ["wordsByStartDate", 65, 67, "f0ebc282017dd61a4d0624cf73da955abda2fae3c2134715751e3dd3ada7a9a0"],
  ["boundsOnDate", 69, 76, "e6ef20a8d009dc36533524b65424b04f7c09f0522b2357a5fe9d9d9a35927bdd"],
  ["readRecordEnabled", 78, 79, "33f8255086a2a333d3520b2f44f15c11914c3dfe982df11956d768b6b2f5adb0"],
  ["saveReadSession", 356, 418, "f3c892309a635648af8289d0d5a46394b4baa2a31ff14fb79723fccd09f0fc79"],
  ["hasKeepAliasDecision", 420, 429, "838b4524347183f0ad8fe4c7e51c4762be2625142cae9b9944d507c1f6603638"],
  ["updateReadRecord", 431, 452, "cca7082fcb736198611befa9a942132d0751ff04ec92838227160c22527c0f55"],
  ["updateReadRecordDetail", 454, 488, "4d76e52ccfdc3957dd2eb20801e75be95b27eee16077998b1e2b3e03079d3a3d"],
  ["minPositive", 637, 641, "f04f3f4d134f8cf9572a73ee80d7bdf5b5be6373d70f7ae969901c660ad670b4"],
  ["updateReadRecordTotal", 643, 678, "0c5936d268fcd7f7311a4f167fff5ea3623fc9f13a9cd8e7751d6c4d3397bf89"],
  ["mergeSingleReadRecordInto", 709, 710, "bf5b34ecc3d7c686f324c4bbaa81c2621368904458f9fee445093d830c9932a2"],
  ["mergeIndependentReadRecords", 712, 746, "95cd855d707e3837b7add25d556ebc924365e5c3ed19b92315183be1ba4fab94"],
  ["rebuildMergedDetails", 748, 789, "d11862d0b2a8ddf749102e8e2843bbd75225e64e54cd32992f894aa72afa3ddb"],
];

const IMPORTS = [
  "import io.legado.app.data.AppDatabase",
  "import io.legado.app.data.dao.ReadRecordDao",
  "import io.legado.app.data.entities.readRecord.ReadRecord",
  "import io.legado.app.data.entities.readRecord.ReadRecordAliasAction",
  "import io.legado.app.data.entities.readRecord.ReadRecordAliasDecision",
  "import io.legado.app.data.entities.readRecord.ReadRecordDetail",
  "import io.legado.app.data.entities.readRecord.ReadRecordIdentity",
  "import io.legado.app.data.entities.readRecord.ReadRecordSession",
  "import io.legado.app.data.entities.readRecord.ReadRecordTimeTotals",
  "import io.legado.app.data.local.preferences.LocalPreferencesKeys",
  "import kotlinx.coroutines.Dispatchers",
  "import kotlinx.coroutines.flow.Flow",
  "import kotlinx.coroutines.flow.first",
  "import kotlinx.coroutines.withContext",
  "import kotlinx.datetime.Instant",
  "import kotlinx.datetime.TimeZone",
  "import kotlinx.datetime.toLocalDateTime",
  "import java.time.LocalDate",
  "import java.time.ZoneId",
  "import kotlin.math.max",
  "import kotlin.math.min",
];

const CLASS_DECL = [
  "class ReadRecordRepository(",
  "    private val dao: ReadRecordDao,",
  "    private val database: AppDatabase,",
  "    private val localPreferencesRepository: SettingsRepository,",
  ") {",
];

// 边界桩：case 目录 -> 闭包内包路径（一一列出，不做通配复制）
const STUBS = [
  ["stubs/boundary/AppDatabase.kt", "src/main/java/io/legado/app/data/AppDatabase.kt"],
  ["stubs/boundary/Book.kt", "src/main/java/io/legado/app/data/entities/Book.kt"],
  ["stubs/boundary/BookDao.kt", "src/main/java/io/legado/app/data/dao/BookDao.kt"],
  ["stubs/boundary/ReadRecordDao.kt", "src/main/java/io/legado/app/data/dao/ReadRecordDao.kt"],
  ["stubs/boundary/SettingsRepository.kt", "src/main/java/io/legado/app/data/repository/SettingsRepository.kt"],
  ["stubs/boundary/LocalPreferencesKeys.kt", "src/main/java/io/legado/app/data/local/preferences/LocalPreferencesKeys.kt"],
  ["stubs/boundary/kotlinx/Preferences.kt", "src/main/java/androidx/datastore/preferences/core/Preferences.kt"],
  ["stubs/boundary/kotlinx/Coroutines.kt", "src/main/java/kotlinx/coroutines/Coroutines.kt"],
  ["stubs/boundary/kotlinx/DateTime.kt", "src/main/java/kotlinx/datetime/DateTime.kt"],
  ["stubs/readrecord/ReadRecordDaoStub.kt", "src/main/java/io/legado/app/stub/readrecord/ReadRecordDaoStub.kt"],
];

// 共享桩（唯一真身 = cases/_shared-stubs，复制不改源）
const SHARED = [
  ["cases/_shared-stubs/room/Annotations.kt", "src/main/java/androidx/room/Annotations.kt"],
  ["cases/_shared-stubs/room/Runtime.kt", "src/main/java/io/legado/app/stub/room/Runtime.kt"],
  ["cases/_shared-stubs/coroutines/Flow.kt", "src/main/java/kotlinx/coroutines/flow/Flow.kt"],
];

function fail(message) {
  console.error("prepare(read-record-repository-progress-save): " + message);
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

// 类声明与 import 必须逐字出现在上游（子集头不是重写，是照抄）
for (let i = 0; i < CLASS_DECL.length; i++) {
  if (lines[33 + i] !== CLASS_DECL[i]) fail("类声明第 " + (i + 1) + " 行与上游不一致：" + lines[33 + i]);
}
for (const imp of IMPORTS) {
  if (!lines.includes(imp)) fail("import 不在上游：" + imp);
}

// 逐块按行区间取内容并断言 sha（行是 1-based 闭区间）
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
  "// 本文件由 cases/read-record-repository-progress-save/prepare.mjs 生成。",
  "// 内容 = 上游 ReadRecordRepository.kt 的 save 方法族（15 个方法块）逐字节切片，未重写任何一行上游代码；",
  "// 类声明与 import 也逐字取自上游（prepare 已断言）。未包含的方法族见 case README「未覆盖」。",
  "",
  ...CLASS_DECL,
];
const subset = head.concat(blocks.flatMap((b) => [b, ""]), ["}", ""]).join("\n");
if (subset.includes("override ")) fail("子集里不应出现 override（本切片没有任何 override 成员）");
blocks.forEach((block, i) => {
  if (!subset.includes(block)) fail("子集缺少方法块：" + BLOCKS[i][0]);
});

// 实体文件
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

mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
const storeOnly = [];
// 只把转写面（store.ts）给 adapt：harness/replay 不进 adapt（PIPELINE 已知坑「harness 不要喂 adapt」）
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
