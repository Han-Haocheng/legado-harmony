#!/usr/bin/env node
// 生成 read-record-repository-stats 的闭包（--src 供 gen-golden 使用）。
// 闭包 = 上游 ReadRecordRepository.kt（990 行单类）统计方法族 8 个方法块 + toTimelineDays 的逐字节行区间子集
//        + readRecord 实体 5 文件 + BookMatchKey/ShelfBookSummary 两个真身文件 + 边界桩。
// 本文件是 fail-closed 的：上游全文 sha、逐块 sha、实体行数、照抄文件 sha 任一漂移都 exit 2。
import { createHash } from "node:crypto";
import { cpSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

const CASE_ID = "read-record-repository-stats";
const caseDir = resolve(import.meta.dirname, ".");
// 本仓根 = 含 cases/ 的目录 = caseDir/../..（旧布局里它就是 harmony/ 子树根，语义不变）
const harmonyRoot = resolve(caseDir, "../..");
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
// 独立仓（issue #8）：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repoRoot);
const appRoot = join(repoRoot, "app/src/main/java/io/legado/app");
const SRC = join(appRoot, "data/repository/ReadRecordRepository.kt");
const ENTITY_DIR = join(appRoot, "data/entities/readRecord");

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

if (!existsSync(SRC)) fail("上游文件缺失：" + SRC);
const raw = readFileSync(SRC, "utf8");
const fileSha = sha256(raw);
if (fileSha !== "b7940c6d17a19bae9b7bcfae5e657f90ce69aaec80e124eb893eedbc4736fdaa") {
  fail("上游全文 sha 漂移：期望 b7940c6d…fdaa，实际 " + fileSha);
}
const lines = raw.split("\n");
if (lines.length !== 991) fail("上游行数（split 元素）必须是 991，实际 " + lines.length);
if (lines[0] !== "package io.legado.app.data.repository") fail("上游首行必须是包声明，实际：" + lines[0]);

// 方法块：名字 / 起行 / 止行 / 逐字节 sha（= sed -n 'a,bp' | sha256sum）
const BLOCKS = [
  ["toDateString", 41, 42, "c3db55b9e94051f0ecb7580c7530f179cb1f0a909a7b369ca8168d76697e718f"],
  ["getLatestReadRecords", 99, 121, "c228a2e92438ee0d39247845d52cb7917dfcd9a04cf66945f4cd13f8969abbc0"],
  ["getAllRecordDetails", 123, 149, "b298adb27ae3ef576f204d6dc32477df6d337d1804f08b2774c79d52d5f02aff"],
  ["getBookSessions", 160, 178, "6f571bdb22efadc3d2e16668aeb8084af6fa6bfed72312c0a28af7633bd98235"],
  ["getBookCopySessions", 180, 212, "3f7040ffa94ee1b7315b293b7575950f4b55d46d81533a889efa380b409052ea"],
  ["countShelfCopies", 214, 231, "d0a8ed5ea3d6b427180b553c44590550251bd1b4f2fcc38b95a561b6556f30d0"],
  ["getBookCopyTimelineDays", 241, 247, "4d18f8a43027ae5715f1bc27be33c6bbc993552b80bdc341a7fd0dd8a495e902"],
  ["getBookReadTime", 249, 253, "94eb11c1189b91e3df72cdf11da04e8f75833f6b4de7216a66408271f19cb7e7"],
  ["toTimelineDays", 329, 337, "7f9e864f24d3a3ae8c8ded9101ee01a4f471b175df700b74b3a2d20011b79503"],
];

const blocks = BLOCKS.map(([name, from, to, sha]) => {
  const text = lines.slice(from - 1, to).join("\n") + "\n";
  const actual = sha256(text);
  if (actual !== sha) fail("方法块 " + name + " L" + from + "-" + to + " sha 漂移：期望 " + sha.slice(0, 8) + "…，实际 " + actual.slice(0, 8) + "…");
  return text.replace(/\n$/, "");
});

// 只保留本方法族真正用到的 import（上游 L1-32 的成员），断言逐个都在上游出现过。
const IMPORTS = [
  "import io.legado.app.data.AppDatabase",
  "import io.legado.app.data.dao.ReadRecordDao",
  "import io.legado.app.data.entities.readRecord.ReadRecord",
  "import io.legado.app.data.entities.readRecord.ReadRecordDetail",
  "import io.legado.app.data.entities.readRecord.ReadRecordSession",
  "import io.legado.app.data.entities.readRecord.ReadRecordTimelineDay",
  "import io.legado.app.domain.model.BookMatchKey",
  "import kotlinx.coroutines.Dispatchers",
  "import kotlinx.coroutines.flow.Flow",
  "import kotlinx.coroutines.flow.combine",
  "import kotlinx.coroutines.flow.flowOn",
  "import kotlinx.coroutines.flow.map",
  "import kotlinx.coroutines.withContext",
  "import kotlinx.datetime.Instant",
  "import kotlinx.datetime.TimeZone",
  "import kotlinx.datetime.toLocalDateTime",
];
for (const line of IMPORTS) {
  if (!lines.includes(line)) fail("上游缺少 import：" + line);
}

// 上游真实类声明（L34-38）。子集里把第三个构造参数 SettingsRepository 去掉（本方法族不碰设置），
// 这是唯一的结构性删减，README「转写面（重要）」逐条登记。
const CLASS_DECL_UPSTREAM = [
  "class ReadRecordRepository(",
  "    private val dao: ReadRecordDao,",
  "    private val database: AppDatabase,",
  "    private val localPreferencesRepository: SettingsRepository,",
  ") {",
];
const upstreamDecl = lines.slice(33, 38).join("\n");
if (upstreamDecl !== CLASS_DECL_UPSTREAM.join("\n")) fail("上游类声明 L34-38 漂移：" + upstreamDecl);
const CLASS_DECL = [
  "class ReadRecordRepository(",
  "    private val dao: ReadRecordDao,",
  "    private val database: AppDatabase,",
  ") {",
];

const head = [
  "/*",
  " * 由 cases/" + CASE_ID + "/prepare.mjs 从上游行区间逐字节切出，勿手改。",
  " * 只含统计方法族：getLatestReadRecords / getAllRecordDetails / getBookSessions / getBookCopySessions",
  " * / countShelfCopies / getBookCopyTimelineDays / getBookReadTime / toTimelineDays 及其驱动块 toDateString。",
  " * 未包含的方法族见 case README「未覆盖」。",
  " */",
  "",
  "package io.legado.app.data.repository",
  "",
  ...IMPORTS,
  "",
  ...CLASS_DECL,
];
const subset = head.concat(blocks.flatMap((b) => [b, ""]), ["}", ""]).join("\n");
if (subset.includes("override ")) fail("子集里不应出现 override");
BLOCKS.forEach(([name], i) => {
  if (!subset.includes(blocks[i])) fail("子集缺少方法块：" + name);
});

// 实体：上游 readRecord 目录必须恰好 9 个 .kt，本切片照抄真正用到的 5 个（全部逐字节，不裁剪）。
const ENTITIES = [
  ["ReadRecord.kt", 15],
  ["ReadRecordDetail.kt", 30],
  ["ReadRecordSession.kt", 47],
  ["ReadRecordIdentity.kt", 24],
  ["ReadRecordTimelineDay.kt", 6],
];
// 两个领域真身文件（不属于 repository，但 countShelfCopies 的等价语义靠它们），整文件照抄并校验 sha。
const COPIES = [
  ["domain/model/BookMatchKey.kt", "src/main/java/io/legado/app/domain/model/BookMatchKey.kt", 23,
    "3174173c0c365d03a2e8194c3f269bed0497f56985664e2b57e9b0a84fcd2c16"],
  ["data/entities/ShelfBookSummary.kt", "src/main/java/io/legado/app/data/entities/ShelfBookSummary.kt", 20,
    "7ea1d7d92830c902c3bbfd87010a53670d86948f0a0913c3dbba120746a7245a"],
];

if (!existsSync(ENTITY_DIR)) fail("实体目录缺失：" + ENTITY_DIR);
const actualEntities = readdirSync(ENTITY_DIR).filter((n) => n.endsWith(".kt")).sort();
if (actualEntities.length !== 9) fail("上游实体文件数必须是 9，实际 " + actualEntities.length);
let entityLines = 0;
for (const [name, expectedLines] of ENTITIES) {
  if (!actualEntities.includes(name)) fail("实体文件缺失：" + name);
  const count = readFileSync(join(ENTITY_DIR, name), "utf8").split("\n").length;
  if (count !== expectedLines + 1) fail("实体 " + name + " 行数必须是 " + expectedLines + "，实际 " + (count - 1));
  entityLines += expectedLines;
}
for (const [rel, , expectedLines, sha] of COPIES) {
  const text = readFileSync(join(appRoot, rel), "utf8");
  if (sha256(text) !== sha) fail("照抄文件 sha 漂移：" + rel);
  if (text.split("\n").length !== expectedLines + 1) fail("照抄文件行数不符：" + rel);
}

rmSync(closure, { recursive: true, force: true });
const entryRel = "src/main/java/io/legado/app/data/repository/ReadRecordRepository.kt";
mkdirSync(dirname(resolve(closure, entryRel)), { recursive: true });
writeFileSync(resolve(closure, entryRel), subset);

const entOut = resolve(closure, "src/main/java/io/legado/app/data/entities/readRecord");
mkdirSync(entOut, { recursive: true });
for (const [name] of ENTITIES) cpSync(join(ENTITY_DIR, name), join(entOut, name));
for (const [rel, dstRel] of COPIES) {
  const dst = resolve(closure, dstRel);
  mkdirSync(dirname(dst), { recursive: true });
  cpSync(join(appRoot, rel), dst);
}

// 共享桩只取本切片真用得上的三份（入口在 cases/_shared-stubs，不在这里复制内容、不改它们）。
const SHARED = [
  ["cases/_shared-stubs/room/Annotations.kt", "src/main/java/androidx/room/Annotations.kt"],
  ["cases/_shared-stubs/coroutines/Flow.kt", "src/main/java/kotlinx/coroutines/flow/Flow.kt"],
  ["cases/_shared-stubs/coroutines/Scheduler.kt", "src/main/java/kotlinx/coroutines/Scheduler.kt"],
];
// 本切片自己的边界桩。combine / flowOn 不在共享 Flow.kt 里，单独一份 FlowExtras.kt（不扩共享桩，理由见 README）。
const STUBS = [
  ["stubs/boundary/AppDatabase.kt", "src/main/java/io/legado/app/data/AppDatabase.kt"],
  ["stubs/boundary/ReadRecordDao.kt", "src/main/java/io/legado/app/data/dao/ReadRecordDao.kt"],
  ["stubs/boundary/BookDao.kt", "src/main/java/io/legado/app/data/dao/BookDao.kt"],
  ["stubs/boundary/kotlinx/DateTime.kt", "src/main/java/kotlinx/datetime/DateTime.kt"],
  ["stubs/boundary/kotlinx/FlowExtras.kt", "src/main/java/kotlinx/coroutines/flow/FlowExtras.kt"],
  ["stubs/readrecord/ReadRecordDaoStub.kt", "src/main/java/io/legado/app/stub/readrecord/ReadRecordDaoStub.kt"],
];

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

// gen-golden 的 --main 必须在 --src 里：harness 落到闭包根。
cpSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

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

function walk(dir, out) {
  for (const name of readdirSync(dir)) {
    const abs = join(dir, name);
    if (existsSync(abs) && statSync(abs).isDirectory()) walk(abs, out);
    else if (name.endsWith(".kt")) out.push(abs.slice(dir.length + 1));
  }
  return out;
}
const ktFiles = walk(closure, []).sort();

console.log(JSON.stringify({
  ok: true, closure, entry: entryRel, fileSha,
  upstreamLines: lines.length, subsetLines: subset.split("\n").length,
  blockLines: blocks.reduce((total, b) => total + b.split("\n").length, 0),
  entityFiles: ENTITIES.length, entityLines, ktFiles, storeOnly,
}));
