import { copyFileSync, existsSync, mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { createHash } from "node:crypto";
import { assertUpstreamPin } from "../../scripts/upstream-pin.mjs";
import { caseRefs } from "../../scripts/case-refs.mjs";

const args = process.argv.slice(2);
function arg(name, fallback) {
  const i = args.indexOf("--" + name);
  return i >= 0 && i + 1 < args.length ? args[i + 1] : fallback;
}

const refs = caseRefs(arg("refs", undefined));
// 独立仓（2026-11-29）：上游仓可重定位（APK2HAP_UPSTREAM_ROOT），绝对路径兜底
const repo = arg("repo", process.env.APK2HAP_UPSTREAM_ROOT ?? "/mnt/d/Project/legado-with-MD3");
// 独立仓（issue #8）：读上游文件前先核对 UPSTREAM.lock 的 files: 清单，任一条漂移即 fail-closed 退 3。
assertUpstreamPin(repo);
const caseId = "epub-book-info";
const caseDir = resolve(import.meta.dirname, ".");
const closure = resolve(refs, "m1", caseId, "closure-min");

function fail(msg) {
  console.error("prepare: " + msg);
  process.exit(2);
}
const sha256 = (s) => createHash("sha256").update(s, "utf8").digest("hex");
const sha256buf = (b) => createHash("sha256").update(b).digest("hex");

// ---------------------------------------------------------------- 上游行区间（逐字节照抄）
const SLICES = [
  {
    label: "EpubFile.kt",
    path: resolve(repo, "app/src/main/java/io/legado/app/model/localBook/EpubFile.kt"),
    fileSha: "e9056901cc48eef129536e15e4f613efb68995dd666aab084fc19ea2b80485f6",
    fileLines: 433,
    blocks: [["upBookInfo", 266, 292, "ad93ce1b6025223d7ba3ee5f973357347353b47cf8a734bfcdecd22eacce4e4a"]],
    must: [
      "private fun upBookInfo() {",
      'book.intro = "书籍导入异常"',
      'book.originName.replace(".epub", "")',
      "metadata.authors[0].toString()",
      '"^, |, $".toRegex()',
      "metadata.descriptions[0]",
      "Jsoup.parse(metadata.descriptions[0]).text()",
    ],
  },
  {
    label: "StringExtensions.kt",
    path: resolve(repo, "app/src/main/java/io/legado/app/utils/StringExtensions.kt"),
    fileSha: "fc780f508e12cfeddfcd6b91ff43ddab1f03103fbee5b627b5f3edb6b8edda01",
    fileLines: 209,
    blocks: [["isXml", 69, 73, "7ac882c6ffb4193ac4bd94d5319575ed0d0198b5f2a5b93ec2b245008c0c4a6f"]],
    must: ["fun String?.isXml(): Boolean", 'str.startsWith("<") && str.endsWith(">")'],
  },
];

const pieces = new Map();
let blockLines = 0;
for (const s of SLICES) {
  if (!existsSync(s.path)) fail("上游文件不存在：" + s.path);
  const buf = readFileSync(s.path);
  const fileSha = sha256buf(buf);
  if (fileSha !== s.fileSha) fail(s.label + " 整文件 sha 变了：实际 " + fileSha + " 期望 " + s.fileSha);
  const lines = buf.toString("utf8").split("\n");
  if (lines.length > 0 && lines[lines.length - 1] === "") lines.pop();
  if (lines.length !== s.fileLines) fail(s.label + " 行数变了：实际 " + lines.length + " 期望 " + s.fileLines);
  for (const [name, start, end, expect] of s.blocks) {
    if (start < 1 || end > lines.length || start > end) fail(name + " 行区间越界：" + start + "-" + end);
    const piece = lines.slice(start - 1, end).join("\n");
    if (piece.split("\n").length !== end - start + 1) fail(name + " 取行数不符");
    const got = sha256(piece);
    if (got !== expect) fail(name + " 块 sha 变了：实际 " + got + " 期望 " + expect);
    for (const m of s.must) if (!piece.includes(m)) fail(name + " 缺关键片段：" + m);
    pieces.set(name, piece);
    blockLines += end - start + 1;
  }
}

// ---------------------------------------------------------------- 闭包
rmSync(closure, { recursive: true, force: true });
mkdirSync(closure, { recursive: true });

// 真实上游源码：upBookInfo 直接读 Metadata / Author 的 getter，故闭包必须放真实 Java 源，
// 不许在闭包里塞「Metadata 替身」——那会让 golden 变成替身自证。
// MediaType / MediaTypes / PackageDocumentBase 是 Metadata.java 与 Date.java 的编译期依赖
// （MediaTypes.EPUB、PackageDocumentBase），闭包外就没有这些真实 Java 源编译不过；
// 与 cases/epub-metadata 的闭包口径一致，全部是上游真实源码，不是 stub。
// DOMUtil + PackageDocumentMetadataReader 是 14-19 号场景的「真跑上游 reader」所需：
// harness 反射调用 readMetadata / readCreators / createAuthor（包私有类 + 私有静态方法），
// 让 golden 钉住「OPF 文本 → Author → toString」这一步，而不是手 New 一个 Author 自证。
const bookBase = "modules/book/src/main/java/me/ag2s/epublib";
const JAVA = [
  bookBase + "/domain/Metadata.java",
  bookBase + "/domain/Author.java",
  bookBase + "/domain/Relator.java",
  bookBase + "/domain/Date.java",
  bookBase + "/domain/Identifier.java",
  bookBase + "/domain/MediaType.java",
  bookBase + "/domain/MediaTypes.java",
  bookBase + "/epub/PackageDocumentBase.java",
  bookBase + "/epub/DOMUtil.java",
  bookBase + "/epub/PackageDocumentMetadataReader.java",
  bookBase + "/util/StringUtil.java",
];
const placed = [];
let upstreamLines = 0;
for (const rel of JAVA) {
  const from = resolve(repo, rel);
  if (!existsSync(from)) fail("上游文件不存在：" + from);
  const to = resolve(closure, rel);
  mkdirSync(dirname(to), { recursive: true });
  copyFileSync(from, to);
  upstreamLines += readFileSync(from, "utf8").split("\n").length;
  placed.push(rel);
}

// ---------------------------------------------------------------- 生成两种胶水
// 1) 上游 Kotlin 的行区间照抄 + 手写类壳（EpubFile / isXml）
// 2) 边界替身（Book / EpubBook / jsoup）—— 平台面，README「转写面（重要）」逐条登记
const epubHead = [
  "package io.legado.app.model.localBook",
  "",
  "import io.legado.app.data.entities.Book",
  "import io.legado.app.utils.isXml",
  "import me.ag2s.epublib.domain.EpubBook",
  "import org.jsoup.Jsoup",
  "",
  "// 本文件由 cases/epub-book-info/prepare.mjs 生成，请勿手改。",
  "// 上游 io/legado/app/model/localBook/EpubFile.kt 的 upBookInfo（266-292，27 行）逐字节照抄：",
  "// prepare 断言过整文件 sha256、行数与块 sha256；类壳与 [case-glue] 为手写胶水，不计入转写面，",
  "// 逐条见 cases/epub-book-info/README.md「转写面（重要）」。",
  "class EpubFile(var book: Book) {",
  "    companion object {",
  "        // [case-glue] 上游 private var eFile: EpubFile? = null（:34）；upBookInfo 的 null 分支会把它置 null（:268）。",
  "        var eFile: EpubFile? = null",
  "    }",
  "",
  "    // [case-glue] 上游 private var epubBook: EpubBook? 的 getter（:88-94）要读 ParcelFileDescriptor +",
  "    // AndroidZipFile + EpubReader，属 EPUB 打开链路，不在本切片转写面内；这里开放可写，",
  "    // 由 harness 注入「解析成功」与 null（解析失败）两种输入。",
  "    var epubBook: EpubBook? = null",
  "",
  "    // [case-glue] 上游 upBookCover(fastCheck)（:242-264）走 BitmapFactory / FileOutputStream / AppLog，",
  "    // 属前端面（封面写文件），不在转写面内；只记调用次数，用来证明非 null 分支确实调了取封面。",
  "    var coverCalls: Int = 0",
  "",
  '    @Suppress("UNUSED_PARAMETER")',
  "    private fun upBookCover(fastCheck: Boolean = false) {",
  "        coverCalls += 1",
  "    }",
  "",
];
const epubTail = [
  "",
  "    // [case-glue] 上游 upBookInfo() 是 private（:266），产品里由 companion 的 public 重载（:73）调用；",
  "    // harness 在别的包，需要这个导出入口。",
  "    fun exportUpBookInfo(): Int {",
  "        upBookInfo()",
  "        return coverCalls",
  "    }",
  "}",
  "",
];
const epubFile = epubHead.concat([pieces.get("upBookInfo")], epubTail).join("\n");

const sxFile = [
  "package io.legado.app.utils",
  "",
  "// 本文件由 cases/epub-book-info/prepare.mjs 生成，请勿手改。",
  "// 上游 io/legado/app/utils/StringExtensions.kt 的 isXml（69-73，5 行）逐字节照抄；",
  "// 文件壳（package 行）为胶水，原文件其余 200 行扩展函数不在本切片转写面内。",
  "",
  pieces.get("isXml"),
  "",
].join("\n");

const GLUE = {
  "src/main/java/io/legado/app/model/localBook/EpubFile.kt": epubFile,
  "src/main/java/io/legado/app/utils/StringExtensions.kt": sxFile,
  "src/main/java/io/legado/app/data/entities/Book.kt": [
    "package io.legado.app.data.entities",
    "",
    "// [case-glue] 边界替身：上游 Book 是 Room 实体（数十个字段 + @Entity + 索引）。",
    "// 本切片只用到 bookUrl / name / originName / author / intro 五个字段，字段名与可空性照上游。",
    "class Book {",
    '    var bookUrl: String = ""',
    '    var name: String = ""',
    '    var originName: String = ""',
    '    var author: String = ""',
    "    var intro: String? = null",
    "}",
    "",
  ].join("\n"),
  "src/main/java/me/ag2s/epublib/domain/EpubBook.java": [
    "package me.ag2s.epublib.domain;",
    "",
    "// [case-glue] 边界替身：上游 EpubBook.java（:43-57）还带 Resources / Spine / TableOfContents /",
    "// Guide / opfResource / ncxResource / coverImage / version，全部是 EPUB 解析链路的容器。",
    "// 本切片只用 metadata（upBookInfo 里唯一的读取点）。",
    "public class EpubBook {",
    "    private Metadata metadata = new Metadata();",
    "",
    "    public Metadata getMetadata() {",
    "        return metadata;",
    "    }",
    "",
    "    public void setMetadata(Metadata metadata) {",
    "        this.metadata = metadata;",
    "    }",
    "}",
    "",
  ].join("\n"),
  "src/main/java/org/jsoup/Jsoup.java": [
    "package org.jsoup;",
    "",
    "import org.jsoup.nodes.Element;",
    "",
    "// [case-glue] 边界替身：jsoup 不在闭包内。上游 upBookInfo 的 XML 简介分支",
    "// （Jsoup.parse(desc).text()）因此**不在转写面内**，见 README「转写面（重要）」。",
    "// 刻意抛出而不是返回近似值：任何场景误入该分支都会把 golden 直接打红，不会假绿。",
    "public class Jsoup {",
    "    public static Element parse(String html) {",
    '        throw new UnsupportedOperationException("jsoup 不在闭包内：XML 简介分支不在转写面");',
    "    }",
    "}",
    "",
  ].join("\n"),
  "src/main/java/org/jsoup/nodes/Element.java": [
    "package org.jsoup.nodes;",
    "",
    "// [case-glue] 边界替身，理由同 org/jsoup/Jsoup.java：只提供编译所需的 text() 签名，调用即抛。",
    "public class Element {",
    "    public String text() {",
    '        throw new UnsupportedOperationException("jsoup 不在闭包内：XML 简介分支不在转写面");',
    "    }",
    "}",
    "",
  ].join("\n"),
  // PackageDocumentMetadataReader.java 只把 Log.e(TAG, msg) 当日志出口（:41/:173/:203），
  // 不参与任何 author 语义。android.util.Log 是平台 API，JVM 闭包里没有，
  // 故给一个只吞参数、返回 0 的边界替身；它不会改变 golden 里的任何一条断言。
  "src/main/java/android/util/Log.java": [
    "package android.util;",
    "",
    "// [case-glue] 边界替身：android.util.Log 是平台 API，JVM 闭包内不存在。",
    "// 上游 PackageDocumentMetadataReader 仅用 Log.e(TAG, msg) 记日志（:41/:173/:203），",
    "// 日志内容不进 Metadata、不进 Author，故这里全部返回 0、不出任何输出。",
    "public class Log {",
    "    public static int e(String tag, String msg) {",
    "        return 0;",
    "    }",
    "",
    "    public static int d(String tag, String msg) {",
    "        return 0;",
    "    }",
    "",
    "    public static int i(String tag, String msg) {",
    "        return 0;",
    "    }",
    "",
    "    public static int w(String tag, String msg) {",
    "        return 0;",
    "    }",
    "}",
    "",
  ].join("\n"),
};
for (const [rel, content] of Object.entries(GLUE)) {
  const to = resolve(closure, rel);
  mkdirSync(dirname(to), { recursive: true });
  writeFileSync(to, content, "utf8");
}

copyFileSync(resolve(caseDir, "harness/Main.kt"), resolve(closure, "Main.kt"));

// adapt-arkts 只吃转写主体：replay.ts / harness 喂进去会出假红，故单独放 store-only/。
mkdirSync(resolve(caseDir, "src/store-only"), { recursive: true });
const ts = "epubBookInfo.ts";
if (existsSync(resolve(caseDir, "src", ts))) {
  copyFileSync(resolve(caseDir, "src", ts), resolve(caseDir, "src/store-only", ts));
}

for (const must of ['"书籍导入异常"', 'book.originName.replace(".epub", "")', "exportUpBookInfo"]) {
  if (!epubFile.includes(must)) fail("生成的 EpubFile.kt 缺关键片段：" + must);
}
if (epubFile.includes("override ")) fail("生成的 EpubFile.kt 不应包含 override（接口已去掉）");

console.log(JSON.stringify({
  ok: true,
  refs,
  closure,
  realJavaFiles: placed.length,
  upstreamLines,
  blockLines,
  glueFiles: Object.keys(GLUE).length,
  harness: "Main.kt",
  jsoupBranch: "not-transcribed",
}));
