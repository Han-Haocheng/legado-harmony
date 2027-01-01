#!/usr/bin/env node
// 生成 book-detail-wave2-models 的闭包（--src 供 gen-golden 使用）。
// 闭包 = 上游 BaseBook.kt / RuleDataInterface.kt / RuleData.kt 整文件 + BaseSource.kt 变量方法族块
//        + BookSource.kt getDisplayVariableComment 块 + ReadRecordRepository.kt getBookCopyReadTime 块
//        + Book.kt variableMap 懒建块（L155-157）+ 边界桩。
// 本文件是 fail-closed 的：上游全文 sha、逐块 sha、行数任一漂移都 exit 2。
import { createHash } from "node:crypto";
import { cpSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";
import { assertProductPins } from "../../scripts/case-product-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

const CASE_ID = "book-detail-wave2-models";
const caseDir = resolve(import.meta.dirname, ".");
const harmonyRoot = resolve(caseDir, "../..");
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
assertUpstreamPin(repoRoot);
const appRoot = join(repoRoot, "app/src/main/java/io/legado/app");

function fail(message) {
  process.stderr.write("prepare(" + CASE_ID + "): " + message + "\n");
  process.exit(2);
}

function sha256(text) {
  return createHash("sha256").update(text, "utf8").digest("hex");
}

// model 批 M-2（#642）：RuleData 从 AnalyzeRule.ets 内联收口为 canonical 产品文件；
// 本 case 的 s10–s12 直接重放这两份产品 .ets（复制为 .ts），先钉 sha 防漂移。
assertProductPins({
  selfRoot: harmonyRoot,
  caseDir,
  fail,
  pins: [
    ['entry/src/main/ets/model/analyzeRule/RuleDataInterface.ets', 'c840f0a5df5bb8f10e68a0631883d3cf66b77aec0e611c9796692e6dd24a7753'],
    ['entry/src/main/ets/model/analyzeRule/RuleData.ets', 'aeac210db8551ea2b708df4dd75a8ec1c09eb7ab5db5986bb1e3e1431abfd195'],
  ],
});

function arg(name, fallback) {
  const i = process.argv.indexOf(name);
  if (i < 0) return fallback;
  const value = process.argv[i + 1];
  if (!value) fail("参数 " + name + " 缺少取值");
  return value;
}

const refs = caseRefs(arg("--refs", undefined));
const closure = resolve(refs, "m1/" + CASE_ID + "/closure-min");
rmSync(closure, { recursive: true, force: true });

// 整文件闭包：BaseBook（变量协议宿主）+ RuleDataInterface（variableMap 语义）
const WHOLE = [
  ["data/entities/BaseBook.kt", "a27896e273ec222f1bfa626067e8827632868e5182022c18d179749bb87448b2", 53],
  ["model/analyzeRule/RuleDataInterface.kt", "4cec4e15b2769f9e1daf03e933a8198d5650a6053f023d499bee3e856ad4db56", 38],
  ["model/analyzeRule/RuleData.kt", "ff9a0782fb27dfa69f8e914d2738afd6a14cbe77b6fe0d646c4c091f652fd311", 30],
];

// 方法块闭包：[名字, 文件, 起行, 止行, sha]
const BLOCKS = [
  ["BaseSource.variable-family", "data/entities/BaseSource.kt", 232, 278,
    "34767d0e415cb5ded70093de7393ed83cb70e3ea78c389a1b83f72c766279f46"],
  ["BookSource.getDisplayVariableComment", "data/entities/BookSource.kt", 246, 252,
    "81bd5397aaab7b67ef5f3507a0fe9f3964d7787e655721bdb242e1110575a451"],
  ["ReadRecordRepository.getBookCopyReadTime", "data/repository/ReadRecordRepository.kt", 232, 239,
    "77cc06d61d8c610619a3b86ba5bd5952e752522f1eacf3fc809228ecaa23d8fb"],
  ["Book.variableMap-lazy", "data/entities/Book.kt", 155, 157,
    "37801b3b96a4135e3c3d98bc9f483d4d730a2f21755660440c20f23f789e8e0a"],
];

// Book.kt 全文 sha（只断言漂移，不整体进闭包——515 行实体类超出本方法族）
const BOOK_FULL_SHA = "7f251b5bcb09cd35802936872d8ca318e57cc40d733706b2b450c0842be1cd0c";

for (const [rel, sha] of [["data/entities/Book.kt", BOOK_FULL_SHA]]) {
  const raw = readFileSync(join(appRoot, rel), "utf8");
  if (sha256(raw) !== sha) fail(rel + " 全文 sha 漂移");
}

let subsetLines = [
  "/*",
  " * 由 cases/" + CASE_ID + "/prepare.mjs 从上游行区间逐字节切出，勿手改。",
  " * 未包含的文件/方法族见 case README「未覆盖」。",
  " */",
  "",
];

function blockText(file, from, to, expectSha, name) {
  const raw = readFileSync(join(appRoot, file), "utf8");
  const lines = raw.split("\n");
  if (lines.length < to) fail(file + " 行数不足 " + to);
  const text = lines.slice(from - 1, to).join("\n") + "\n";
  const actual = sha256(text);
  if (actual !== expectSha) {
    fail("方法块 " + name + " " + file + " L" + from + "-" + to + " sha 漂移：期望 " + expectSha.slice(0, 8) + "…，实际 " + actual.slice(0, 8) + "…");
  }
  return text;
}

const written = [];
for (const [rel, sha, lineCount] of WHOLE) {
  const raw = readFileSync(join(appRoot, rel), "utf8");
  if (sha256(raw) !== sha) fail(rel + " 整文件 sha 漂移");
  const lines = raw.split("\n");
  if (lines.length !== lineCount) fail(rel + " 行数漂移：期望 " + lineCount + "，实际 " + lines.length);
  const dst = join(closure, "src/main/java/io/legado/app", rel);
  mkdirSync(dirname(dst), { recursive: true });
  cpSync(join(appRoot, rel), dst);
  written.push(rel);
  subsetLines.push(rel + "（整文件 " + lineCount + " 行）");
}

// 各方法块的编译上下文：gen-golden 需要 kotlinc 可编译单元，块外符号用最小接收者上下文补齐
// （splitNotBlank 扩展、getKey/variableComment 宿主接口、Flow/getBookCopySessions 链、GSON 桩、
//   JavascriptInterface 注解桩）。上下文只声明符号，不改变块内逐字节内容。
const BLOCK_CONTEXT = {
  "BaseSource.variable-family": [
    "package io.legado.app.data.entities",
    "",
    "import android.webkit.JavascriptInterface",
    "import io.legado.app.help.CacheManager",
    "",
    "interface BaseSourceLike {",
    "    fun getKey(): String",
    "}",
    "",
    "interface BaseSourceBlockHost : BaseSourceLike",
    "",
    "// 块内容挂到宿主类（块原文自带 setTemporaryVariable/getTemporaryVariable 默认实现）",
    "abstract class BaseSourceVariableFamily : BaseSourceBlockHost {",
  ],
  "BookSource.getDisplayVariableComment": [
    "package io.legado.app.data.entities",
    "",
    "class BookSourceDisplayHost(var variableComment: String?) {",
  ],
  "ReadRecordRepository.getBookCopyReadTime": [
    "package io.legado.app.data.repository",
    "",
    "import kotlinx.coroutines.flow.Flow",
    "import kotlinx.coroutines.flow.map",
    "",
    "class ReadRecordSessionBlock(val startTime: Long, val endTime: Long)",
    "",
    "class ReadRecordRepositoryBlockHost(private val dao: ReadRecordDaoBlock) {",
    "    fun getBookCopySessions(bookUrl: String, bookName: String, bookAuthor: String): Flow<List<ReadRecordSessionBlock>> = dao.getBookCopySessions()",
  ],
  "Book.variableMap-lazy": [
    "package io.legado.app.data.entities",
    "",
    "import io.legado.app.model.analyzeRule.RuleDataInterface",
    "import io.legado.app.utils.GSON",
    "",
    "class BookVariableMapHost(private var variableFieldValue: String? = null) : RuleDataInterface {",
    "    var variable: String?",
    "        get() = variableFieldValue",
    "        set(value) {",
    "            variableFieldValue = value",
    "            variableMapOverride = null",
    "        }",
    "    // 桩语义：块内的 lazy variableMap 在 variable 每次变更后重算（上游 Book 由 GSON 反序列化逐次生效）",
    "    var variableMapOverride: HashMap<String, String>? = null",
    "    override fun putBigVariable(key: String, value: String?) {",
    "    }",
    "    override fun getBigVariable(key: String): String? = null",
  ],
}
const BLOCK_FOOTER = {
  "BaseSource.variable-family": ["", "}"],
  "BookSource.getDisplayVariableComment": ["", "}"],
  "ReadRecordRepository.getBookCopyReadTime": ["", "", "    fun sumFlow(flow: Flow<List<ReadRecordSessionBlock>>): Flow<Long> =", "        flow.map { sessions -> sessions.sumOf { it.endTime - it.startTime } }", "}"],
  "Book.variableMap-lazy": ["", "}"],
}

for (const [name, file, from, to, sha] of BLOCKS) {
  const text = blockText(file, from, to, sha, name);
  // 每个方法块落成独立文件：包声明 + 上下文头 + 逐字节块 + 收尾（gen-golden 需要 kotlinc 可编译单元）
  const ctx = BLOCK_CONTEXT[name] ?? [];
  const footer = BLOCK_FOOTER[name] ?? [];
  const pkgLine = ctx.length > 0 ? null : ("package io.legado.app." + file.split("/")[0]);
  const body = (pkgLine !== null ? [pkgLine, ""] : ctx).concat([text.replace(/\n$/, "")]).concat(footer).join("\n") + "\n";
  const dst = join(closure, "src/main/java/io/legado/app", file.replace(/\.kt$/, "-" + name.replace(/.*\./, "") + ".kt"));
  mkdirSync(dirname(dst), { recursive: true });
  writeFileSync(dst, body);
  written.push(file + "#" + name);
  subsetLines.push(file + " L" + from + "-" + to + "（" + name + "，含编译上下文头）");
}

// 边界桩：CacheManager（BaseSource 变量缓存宿主）+ GSON + RuleBigDataHelp（BaseBook 大变量）
const STUBS = [
  ["stubs/boundary/CacheManager.kt", "src/main/java/io/legado/app/help/CacheManager.kt"],
  ["stubs/boundary/Gson.kt", "src/main/java/io/legado/app/utils/Gson.kt"],
  ["stubs/boundary/RuleBigDataHelp.kt", "src/main/java/io/legado/app/help/RuleBigDataHelp.kt"],
  ["stubs/boundary/SplitNotBlank.kt", "src/main/java/io/legado/app/utils/SplitNotBlank.kt"],
  ["stubs/boundary/ReadRecordDaoBlock.kt", "src/main/java/io/legado/app/data/repository/ReadRecordDaoBlock.kt"],
  ["../../cases/_shared-stubs/coroutines/Flow.kt", "src/main/java/kotlinx/coroutines/flow/Flow.kt"],
  ["stubs/boundary/JavascriptInterface.kt", "src/main/java/android/webkit/JavascriptInterface.kt"],
];
for (const [rel, dstRel] of STUBS) {
  const src = resolve(caseDir, rel);
  if (!existsSync(src)) fail("边界桩缺失：" + src);
  const dst = join(closure, dstRel);
  mkdirSync(dirname(dst), { recursive: true });
  cpSync(src, dst);
}

// gen-golden 的 --main 必须在 --src 里
cpSync(resolve(caseDir, "harness/Main.kt"), join(closure, "Main.kt"));

writeFileSync(resolve(caseDir, "manual-extractions.json"),
  JSON.stringify({ version: 1, boundarySymbols: [], stubs: [] }, null, 2) + "\n");

// 只把转写面（store.ts）给 adapt：harness 与 replay 不进 adapt
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
cpSync(resolve(caseDir, "src/store.ts"), resolve(caseDir, "src/store-only/store.ts"));

// M-2（#642）：RuleDataInterface / RuleData 产品 .ets → .ts 重放树（cases/.../.tmp/tree，gitignored）
const tree = resolve(caseDir, ".tmp/tree");
rmSync(resolve(caseDir, ".tmp"), { recursive: true, force: true });
const PRODUCT_FILES = [
  "entry/src/main/ets/model/analyzeRule/RuleDataInterface.ets",
  "entry/src/main/ets/model/analyzeRule/RuleData.ets",
];
const TYPE_ONLY = new Set(["RuleDataInterface"]);
function toRunnable(text) {
  return text.replace(/^import \{([^}]+)\} from '([^']+)';$/gm, (line, names, spec) => {
    const list = names.split(",").map((s) => s.trim()).filter(Boolean);
    const types = list.filter((n) => TYPE_ONLY.has(n));
    const values = list.filter((n) => !TYPE_ONLY.has(n));
    const next = spec.endsWith(".ets") ? spec.replace(/\.ets$/, ".ts") : (spec.startsWith(".") ? spec + ".ts" : spec);
    const parts = [];
    if (types.length > 0) parts.push("import type { " + types.join(", ") + " } from " + JSON.stringify(next) + ";");
    if (values.length > 0) parts.push("import { " + values.join(", ") + " } from " + JSON.stringify(next) + ";");
    return parts.join("\n");
  });
}
for (const rel of PRODUCT_FILES) {
  const from = resolve(harmonyRoot, rel);
  if (!existsSync(from)) fail("被测产品文件缺失：" + rel);
  const to = resolve(tree, rel.replace(/\.ets$/, ".ts"));
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, toRunnable(readFileSync(from, "utf8")), "utf8");
}

console.log(JSON.stringify({
  ok: true, closure, written,
  wholeFiles: WHOLE.length, blocks: BLOCKS.length,
}));
