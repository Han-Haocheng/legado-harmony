#!/usr/bin/env node
// cases/pdf-book-parser/prepare.mjs —— PDF 分章数据面切片的闭包就位脚本。
// 做法同 cases/read-record-repository-delete/prepare.mjs：上游 PdfFile.kt 按行区间逐字节切片，
// 整文件 sha256 与每个块 sha256 都对着真上游断言；类壳与边界 glue 手写并逐行标注 [case-glue]。
// 边界替身（Book / BookChapter / PageSource）不入转写面，理由见 case README「转写面（重要）」。

import { createHash } from "node:crypto";
import { copyFileSync, existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

const caseDir = resolve(import.meta.dirname, ".");
// 独立仓（2026-11-29）：repoRoot = 上游 Android 仓（外部依赖，APK2HAP_UPSTREAM_ROOT 可重定位）
const repoRoot = process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3";
// 独立仓（issue #8）：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repoRoot);
// 本仓根 = 含 cases/ 的目录 = caseDir/../..（旧布局里它就是 harmony/ 子树根，语义不变）
const harmonyRoot = resolve(caseDir, "../..");

function opt(name, fallback) {
  const i = process.argv.indexOf("--" + name);
  if (i >= 0 && i + 1 < process.argv.length) return process.argv[i + 1];
  return fallback;
}

const refs = caseRefs(opt("refs", undefined));
const closure = resolve(refs, "m1/pdf-book-parser/closure-min");
const UPSTREAM = resolve(repoRoot, "app/src/main/java/io/legado/app/model/localBook/PdfFile.kt");

const EXPECTED_FILE_SHA = "93b713672c3f7924f8ca9f330d49406cb2f1bf1fd526a982d7246958afccaf94";
const EXPECTED_LINES = 229;

// [name, startLine, endLine, sha256]（1-based，闭区间；行号取自 2026-11-29 的上游真文件）
const BLOCKS = [
  ["pFileDecl", 26, 26, "71533d21f031937a7d18fad7fed9c4083a3ca143bef2cf8cabcabde2cea39dce"],
  ["pageSizeDecl", 28, 31, "b98fbf174eb88f4268a47b64b1c8038067b9b4ca027d02656b375eefcc8307ad"],
  ["getContent", 136, 153, "468d04683c19f37b66a7e5d61f2be9b4a1ea50afe2f0e45a46dbc3c4d760383d"],
  ["getChapterList", 174, 191, "b1388e6edcb3d4012bfbf3b3c57d61c0f43726a6b8cc3a6c5b495c88d49476a0"],
  ["upBookInfoPrivate", 213, 224, "5e320946ed5d0d95f656b848273ced80f7de55065f29fd28e2c890beedcc311e"],
];

// 上游头部的关键行，用来防止「行号对了但文件换了」
const IMPORTS = [
  "import android.graphics.pdf.PdfRenderer",
  "import io.legado.app.data.entities.Book",
  "import io.legado.app.data.entities.BookChapter",
  "import kotlin.math.ceil",
  "class PdfFile(var book: Book) {",
  "companion object : BaseLocalBookParse {",
];

function fail(msg) {
  console.error("prepare: " + msg);
  process.exit(2);
}
const sha256 = (s) => createHash("sha256").update(s, "utf8").digest("hex");
const sha256buf = (b) => createHash("sha256").update(b).digest("hex");

if (!existsSync(UPSTREAM)) fail("上游 PdfFile.kt 不存在：" + UPSTREAM);
const buf = readFileSync(UPSTREAM);
const fileSha = sha256buf(buf);
if (fileSha !== EXPECTED_FILE_SHA) {
  fail("上游整文件 sha 变了：实际 " + fileSha + " 期望 " + EXPECTED_FILE_SHA);
}
const text = buf.toString("utf8");
const lines = text.split("\n");
if (lines.length > 0 && lines[lines.length - 1] === "") lines.pop();
if (lines.length !== EXPECTED_LINES) {
  fail("上游行数变了：实际 " + lines.length + " 期望 " + EXPECTED_LINES);
}
for (const want of IMPORTS) {
  if (!lines.some((l) => l.trim() === want)) fail("上游找不到预期行：" + want);
}

const blocks = new Map();
let blockLines = 0;
for (const [name, start, end, expect] of BLOCKS) {
  if (start < 1 || end > lines.length || start > end) fail(name + " 行区间越界：" + start + "-" + end);
  const piece = lines.slice(start - 1, end).join("\n");
  if (piece.split("\n").length !== end - start + 1) fail(name + " 取行数不符");
  const got = sha256(piece);
  if (got !== expect) fail(name + " 块 sha 变了：实际 " + got + " 期望 " + expect);
  blocks.set(name, piece);
  blockLines += end - start + 1;
}

// ---------------------------------------------------------------- 生成闭包
// 类壳：只保留「pageCount 可注入 + 4 个切片块」所需的最小结构。
// 原类 shell 的差异（逐条记在 README「转写面（重要）」）：
//   1) PdfFile(var book: Book) 的构造与 getPFile(book) 走 ParcelFileDescriptor + PdfRenderer 打开流程（:33-41），
//      渲染耦合，不转录；这里改成注入 PageSource?（可能为 null = 打不开）。
//   2) companion object : BaseLocalBookParse 的接口被去掉，因为 public 入口 upBookInfo(book)（:44-45）本身依赖 getPFile。
const GLUE = [
  "    // ---------- 以下为 [case-glue]：case 胶水，不是上游代码 ----------",
  "    var coverCalls: Int = 0",
  "",
  "    // [case-glue] 边界替身：上游 upBookCover()（PdfFile.kt:193-211）走 Bitmap / BitmapUtils / 封面渲染，不在转写面内。",
  '    @Suppress("UNUSED_PARAMETER")',
  "    private fun upBookCover(fastCheck: Boolean = false) {",
  "        coverCalls += 1",
  "    }",
  "",
  "    // [case-glue] 导出入口：上游这几个方法都是 private，产品里由 public 重载调用；harness 需要直接触达。",
  "    fun exportChapterList(): ArrayList<BookChapter> = getChapterList()",
  "",
  "    fun exportContent(chapter: BookChapter): String? = getContent(chapter)",
  "",
  "    fun exportUpBookInfo(): Int {",
  "        upBookInfo()",
  "        return coverCalls",
  "    }",
];

const head = [
  "package io.legado.app.model.localBook",
  "",
  "import io.legado.app.data.entities.Book",
  "import io.legado.app.data.entities.BookChapter",
  "import io.legado.app.stub.pdf.PageSource",
  "import kotlin.math.ceil",
  "",
  "// 本文件由 cases/pdf-book-parser/prepare.mjs 生成，请勿手改。",
  "// 上游 io/legado/app/model/localBook/PdfFile.kt 的 4 个行区间逐字节照抄（prepare 断言过块 sha256）；",
  "// 类壳与 [case-glue] 为手写胶水，不计入转写面，见 cases/pdf-book-parser/README.md「转写面（重要）」。",
  "class PdfFile(var book: Book, private val pdfRenderer: PageSource?) {",
  "    companion object {",
];

const entry = head
  .concat([
    blocks.get("pFileDecl"),
    "",
    blocks.get("pageSizeDecl"),
    "    }",
    "",
    blocks.get("getContent"),
    "",
    blocks.get("getChapterList"),
    "",
    blocks.get("upBookInfoPrivate"),
    "",
  ], GLUE, ["}", ""])
  .join("\n");

for (const must of ["const val PAGE_SIZE = 10", "ceil(", 'book.originName.replace(".pdf", "")', '"书籍导入异常"']) {
  if (!entry.includes(must)) fail("生成的入口缺关键片段：" + must);
}
if (entry.includes("override ")) fail("生成的入口不应包含 override（接口已去掉）");

// ---------------------------------------------------------------- 边界替身
const STUBS = [
  [
    "src/main/java/io/legado/app/data/entities/Book.kt",
    [
      "package io.legado.app.data.entities",
      "",
      "// [case-glue] 边界替身：上游 Book 是 Room 实体（数十字段 + @Entity）。",
      "// 本切片只用到 bookUrl / name / originName / intro 四个字段，字段名与可空性照上游。",
      "class Book {",
      '    var bookUrl: String = ""',
      '    var name: String = ""',
      '    var originName: String = ""',
      "    var intro: String? = null",
      "}",
      "",
    ].join("\n"),
  ],
  [
    "src/main/java/io/legado/app/data/entities/BookChapter.kt",
    [
      "package io.legado.app.data.entities",
      "",
      "// [case-glue] 边界替身：上游 BookChapter 是 Room 实体。",
      "// PdfFile.getChapterList() 只写 index / bookUrl / title / url 四个字段（PdfFile.kt:180-190）。",
      "class BookChapter {",
      "    var index: Int = 0",
      '    var bookUrl: String = ""',
      '    var title: String = ""',
      '    var url: String = ""',
      "}",
      "",
    ].join("\n"),
  ],
  [
    "src/main/java/io/legado/app/stub/pdf/PageSource.kt",
    [
      "package io.legado.app.stub.pdf",
      "",
      "// [case-glue] 边界替身：替代 android.graphics.pdf.PdfRenderer。",
      "// 转录的 3 个方法块只读它的 pageCount（PdfFile.kt:150 / :176 / :177）；",
      "// openPage / getPageCount 之后的渲染、closePdf 全在转写面之外。",
      "class PageSource(val pageCount: Int)",
      "",
    ].join("\n"),
  ],
];

rmSync(closure, { recursive: true, force: true });
mkdirSync(closure, { recursive: true });
const write = (rel, body) => {
  const abs = resolve(closure, rel);
  mkdirSync(resolve(abs, ".."), { recursive: true });
  writeFileSync(abs, body);
  return abs;
};
const entryPath = write("src/main/java/io/legado/app/model/localBook/PdfFile.kt", entry);
for (const [rel, body] of STUBS) write(rel, body);
copyFileSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

// 边界符号表：本切片的边界全是「手写替身文件」，没有 inline 内容；
// 之所以仍产出这份文件，是为了和 case.json 的 --manual-extractions 契约一致。
writeFileSync(
  resolve(caseDir, "manual-extractions.json"),
  JSON.stringify({ version: 1, boundarySymbols: [], stubs: [] }, null, 2) + "\n",
);

// store-only：adapt-arkts 只吃这份（harness / replay 不进 adapt）
const storeSrc = resolve(caseDir, "src/pdfFile.ts");
if (!existsSync(storeSrc)) fail("缺少 src/pdfFile.ts");
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
copyFileSync(storeSrc, resolve(caseDir, "src/store-only/pdfFile.ts"));

function walk(dir) {
  const out = [];
  for (const name of readdirSync(dir)) {
    const abs = resolve(dir, name);
    if (statSync(abs).isDirectory()) out.push(...walk(abs));
    else out.push(abs);
  }
  return out;
}

const ktFiles = walk(resolve(closure, "src")).length;
console.log(
  JSON.stringify({
    ok: true,
    closure,
    entry: entryPath,
    fileSha,
    upstreamLines: lines.length,
    subsetLines: entry.split("\n").length - 1,
    blockLines,
    blockCount: BLOCKS.length,
    entrySha: sha256(entry),
    stubFiles: STUBS.length,
    ktFiles: ktFiles + 1,
    storeOnly: resolve(caseDir, "src/store-only/pdfFile.ts"),
    harmonyRoot,
  }),
);
