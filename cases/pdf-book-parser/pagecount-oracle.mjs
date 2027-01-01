#!/usr/bin/env node
// cases/pdf-book-parser/pagecount-oracle.mjs —— parseChapters / upBookInfo / loadChapterContent 的
// 不变量 oracle（pageCount 由注入值承载）。
//
// 做法同 cases/pdf-book-parser/src/replay.ts：把产品 .ets 复制成 .ts（只换 import 与类型名），用 Node 的
// typescript 剥类型能力原样重放。**只证明 TS 语义等价，不是 ArkTS 运行时等价**（PIPELINE 硬性规则 8）。
//
// 2026-12-14（issue #270）：原「A 组：PdfPageCount 静态字节扫描替身」随替身删除撤销——页数真源改为
// pdfService（@kit.PDFKit loadDocument → PARSE_SUCCESS → getPageCount，平台 API 面无 golden），
// 真页数的行为证据改由设备侧 VM 断言给出（ADJTEST 样本：章节数 = ceil(真页数/10) + 首页非空白）。
// fixtures/（mk.mjs 自造三份极小 PDF）只服务 A 组，随 A 组一并删除。
//
// 注入 seam：把 PdfBookParser.pageCount 的最后一跳 `return PdfPageCount.pageCountFromPath(pathOf(uri));`
// 换成 `return injectedPageCount;`。Book / BookChapter / Logger / BookParser / PdfPageCount 都是
// 【边界替身】，与 D1 case 的转写面划分一致；pathOf 桩与产品同款（剥 file:// 前缀）。

import { createHash } from "node:crypto";
import { existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

const caseDir = resolve(import.meta.dirname, ".");
const productDir = resolve(caseDir, "../../entry/src/main/ets/service");
const refs = resolve(process.env.ARKTS_PORT_CASE_REFS || resolve(caseDir, "../../../.refs"));
const work = resolve(refs, "m1/pdf-book-parser/oracle");

function fail(msg) {
  console.error("oracle: " + msg);
  process.exit(2);
}

const BOOK_PARSER_SRC = resolve(productDir, "PdfBookParser.ets");
const PDF_FILE_SRC = resolve(productDir, "../model/localBook/PdfFile.ets");
if (!existsSync(BOOK_PARSER_SRC)) fail("产品文件不存在：" + BOOK_PARSER_SRC);
if (!existsSync(PDF_FILE_SRC)) fail("产品文件不存在：" + PDF_FILE_SRC);

const sha = (t) => createHash("sha256").update(t, "utf8").digest("hex");
const bookParserText = readFileSync(BOOK_PARSER_SRC, "utf8");
const pdfFileText = readFileSync(PDF_FILE_SRC, "utf8");

function replaceOnce(src, from, to, label) {
  const parts = src.split(from);
  if (parts.length !== 2) fail(label + " 命中 " + (parts.length - 1) + " 次（期望 1）：" + from);
  return parts[0] + to + parts[1];
}

// ── 重放 model/localBook/PdfFile.ets（M-3 归位后真身）+ service/PdfBookParser.ets（薄适配器）────────
// import 块剥离：PdfFile 的 import 换成本文件 PRELUDE；PdfBookParser 只留对 ./PdfFile.ts 的 import。
const importBlock = pdfFileText.split("\n").filter((l) => l.startsWith("import ")).join("\n");
let pdfFileTs = pdfFileText.split(importBlock).length === 2
  ? pdfFileText.replace(importBlock, "")
  : fail("PdfFile import 块不是连续一段");
const adapterImportBlock = bookParserText.split("\n").filter((l) => l.startsWith("import ")).join("\n");
let bookParserTs = bookParserText.split(adapterImportBlock).length === 2
  ? bookParserText.replace(adapterImportBlock, "")
  : fail("PdfBookParser import 块不是连续一段");
bookParserTs = "export * from './PdfFile.ts';\nimport { PdfFile } from './PdfFile.ts';\n" + bookParserTs;

const PRELUDE = [
  "// [oracle-prelude] 边界替身（与 D1 case 的转写面划分一致），不入转写面。",
  "export let injectedPageCount: number = -1;",
  "export function setInjectedPageCount(n: number): void { injectedPageCount = n; }",
  "export const logs: string[] = [];",
  "import { md5Encode16 } from './MD5Utils.ts';",
  "export { md5Encode16 };",
  "export class Book {",
  "  bookUrl: string = '';",
  "  name: string = '';",
  "  originName: string = '';",
  "  intro: string = '';",
  "  coverUrl: string | null = null;",
  "}",
  "export class BookChapter {",
  "  index: number = 0;",
  "  bookUrl: string = '';",
  "  title: string = '';",
  "  url: string = '';",
  "}",
  "export interface BookParser {",
  "}",
  "export const Logger = { warn: (m: string): void => { logs.push(m); } };",
  "export class LocalBook {",
  "  static cacheRoot: string = '';",
  "  static setCacheRoot(dir: string): void { LocalBook.cacheRoot = dir; }",
  "  static getCoverPath(book: { bookUrl: string }): string {",
  "    if (LocalBook.cacheRoot.length === 0) return '';",
  "    return LocalBook.cacheRoot + '/covers/' + md5Encode16(book.bookUrl) + '.jpg';",
  "  }",
  "}",
  "export const FILE_PREFIX: string = 'file://';",
  "export function pathOf(uri: string): string { return uri.indexOf(FILE_PREFIX) === 0 ? uri.substring(FILE_PREFIX.length) : uri; }",
  "export let injectedPageBytes: ArrayBuffer | null = null;",
  "export function setInjectedPageBytes(b: ArrayBuffer | null): void { injectedPageBytes = b; }",
  "export const pageByteCalls: string[] = [];",
  "export const writtenFiles: Map<string, Uint8Array> = new Map<string, Uint8Array>();",
  "export const existingFiles: Set<string> = new Set<string>();",
  "export const writeFails: Set<string> = new Set<string>();",
  "// FileUtils 是 canonical 工具（utils/FileUtils.ets），本 oracle 只替身写盘与取父目录两跳\n",
  "export const fileIo = { accessSync: (p: string): boolean => writtenFiles.has(p) || existingFiles.has(p) };",
  "export class FileUtils {",
  "  static parentOf(path: string): string { const pos: number = path.lastIndexOf('/'); return pos > 0 ? path.substring(0, pos) : ''; }",
  "  static writeBytes(filepath: string, data: Uint8Array): boolean {",
  "    if (writeFails.has(filepath)) { return false; }",
  "    writtenFiles.set(filepath, data);",
  "    return true;",
  "  }",
  "}",
  "export class PdfPageCount {",
  "  static pageCountFromPath(_path: string): number { return injectedPageCount; }",
  "  static async pageBytesFromPath(path: string, index: number): Promise<ArrayBuffer | null> {",
  "    pageByteCalls.push(path + '#' + index);",
  "    return injectedPageBytes;",
  "  }",
  "}",
  "",
].join("\n");

pdfFileTs = replaceOnce(pdfFileTs, "      return PdfPageCount.pageCountFromPath(pathOf(uri));",
  "      return injectedPageCount;", "pageCount 最后一跳注入");
pdfFileTs = PRELUDE + pdfFileTs;

if (!existsSync(work)) mkdirSync(work, { recursive: true });
writeFileSync(resolve(work, "package.json"), '{\n  "type": "module"\n}\n', "utf8");
// 封面文件名走产品 canonical 哈希 utils/MD5Utils.ets#md5Encode16（issue #388）：原样复制成 .ts 后
// 重放真实实现，避免在 oracle 里另写一份哈希口径。
const MD5_SRC = resolve(productDir, "../utils/MD5Utils.ets");
if (!existsSync(MD5_SRC)) fail("产品文件不存在：" + MD5_SRC);
const md5Text = readFileSync(MD5_SRC, "utf8");
if (md5Text.split("\n").some((l) => l.startsWith("import "))) {
  fail("MD5Utils.ets 出现 import，oracle 的 import 剥离逻辑需同步");
}
writeFileSync(resolve(work, "MD5Utils.ts"), md5Text, "utf8");
writeFileSync(resolve(work, "PdfFile.ts"), pdfFileTs, "utf8");
writeFileSync(resolve(work, "PdfBookParser.ts"), bookParserTs, "utf8");

const md5Mod = await import(pathToFileURL(resolve(work, "MD5Utils.ts")).href);
const parserMod = await import(pathToFileURL(resolve(work, "PdfBookParser.ts")).href);
const PdfBookParser = parserMod.PdfBookParser;

let seq = 0;
let failed = 0;
function ok(label, actual, expected) {
  seq++;
  const pass = actual === expected;
  if (!pass) failed++;
  console.log((pass ? "ok  " : "FAIL") + " " + String(seq).padStart(2, "0") + "  " + label
    + "  got=" + JSON.stringify(actual) + " want=" + JSON.stringify(expected));
}

// ── B 组：parseChapters 分章算式（上游 getChapterList:174-191） ───────────────────────
const parser = new PdfBookParser();
function bookFor(tag = "") {
  const b = new parserMod.Book();
  b.bookUrl = "file:///books/x" + tag + ".pdf";
  b.name = "x";
  b.originName = "x.pdf";
  return b;
}
const CASES = [[0, 0], [1, 1], [9, 1], [10, 1], [11, 2], [20, 2], [1334, 134]];
for (const pair of CASES) {
  parserMod.setInjectedPageCount(pair[0]);
  const chapters = await parser.parseChapters(bookFor("p" + pair[0]));
  ok("B pageCount=" + pair[0] + " -> 章数", chapters.length, pair[1]);
  if (chapters.length > 0) {
    ok("B pageCount=" + pair[0] + " 首章 title/url/index/bookUrl",
      chapters[0].title + "|" + chapters[0].url + "|" + chapters[0].index + "|" + chapters[0].bookUrl,
      "分段_0|pdf_0|0|file:///books/xp" + pair[0] + ".pdf");
    const last = chapters[chapters.length - 1];
    ok("B pageCount=" + pair[0] + " 末章 title/url/index",
      last.title + "|" + last.url + "|" + last.index,
      "分段_" + (pair[1] - 1) + "|pdf_" + (pair[1] - 1) + "|" + (pair[1] - 1));
  }
}

// ── C 组：upBookInfo 错误与回填路径（上游 upBookInfo:213-224） ───────────────────────
parserMod.setInjectedPageCount(-1);
const bad = new parserMod.Book();
bad.bookUrl = "file:///books/y.pdf";
bad.name = "";
bad.originName = "y.pdf";
bad.intro = "";
parserMod.logs.length = 0;
PdfBookParser.upBookInfo(bad);
ok("C1 pageCount=-1 -> intro", bad.intro, "书籍导入异常");
ok("C2 pageCount=-1 -> 书名不回填（保持空）", bad.name, "");
ok("C3 pageCount=-1 -> 0 章", (await parser.parseChapters(bad)).length, 0);
ok("C4 pageCount=-1 -> 有 warn 日志", parserMod.logs.length > 0, true);

parserMod.setInjectedPageCount(3);
const good = new parserMod.Book();
good.bookUrl = "file:///books/y.pdf";
good.name = "";
good.originName = "三体.pdf";
PdfBookParser.upBookInfo(good);
ok("C5 pageCount=3 且 name 空 -> 用 originName 去 .pdf 回填", good.name, "三体");

parserMod.setInjectedPageCount(3);
const named = new parserMod.Book();
named.bookUrl = "file:///books/y.pdf";
named.name = "已有名";
named.originName = "三体.pdf";
PdfBookParser.upBookInfo(named);
ok("C6 pageCount=3 且 name 非空 -> 不回填", named.name, "已有名");

// ── E 组：loadChapterContent（上游 getContent:136-153 1:1 byte 形态）+ resolveImagePath 归一 ──
function imgs(from, to) {
  let out = "";
  for (let page = from; page <= to; page++) {
    out += "<img src=" + '"' + page + '"' + " >" + "\n";
  }
  return out;
}
parserMod.setInjectedPageCount(11);
const segBook = bookFor("e11");
const ch0 = new parserMod.BookChapter();
ch0.index = 0;
const ch1 = new parserMod.BookChapter();
ch1.index = 1;
const ctx0 = await parser.loadChapterContent(segBook, ch0);
ok("E1 pageCount=11 章0 = 10 行页号标签（byte 形态同上游）", ctx0, imgs(0, 9));
const ctx1 = await parser.loadChapterContent(segBook, ch1);
ok("E2 pageCount=11 章1 = 1 行页号标签（末章截断）", ctx1, imgs(10, 10));

parserMod.setInjectedPageCount(-1);
const ctxMissing = await parser.loadChapterContent(bookFor("em1"), ch0);
ok("E3 pageCount=-1 -> 空串（等价上游 pdfRenderer == null）", ctxMissing, "");

// E4/E5：resolveImagePath 平台归一（页号 → pdf-page://…；非页号返回空串）
ok("E4 resolveImagePath('7') -> pdf-page URI",
  parser.resolveImagePath(segBook, ch0, "7"), "pdf-page://%2Fbooks%2Fxe11.pdf/7");
ok("E5 resolveImagePath('epub-img.png') -> 空串（非页号不归一）",
  parser.resolveImagePath(segBook, ch0, "epub-img.png"), "");

// ── F 组：封面回填（issue #388；上游 upBookCover:193-211，形态差异见 README §5 / §5.1） ──────
const JPEG_HOME = new Uint8Array([0xff, 0xd8, 0xff, 0xe0, 0x11, 0x22]);
const JPEG_JOINED = Array.from(JPEG_HOME).join(",");

function freshCoverBook(name, origin, url) {
  const b = new parserMod.Book();
  b.bookUrl = url;
  b.name = name;
  b.originName = origin;
  b.intro = "";
  b.coverUrl = null;
  return b;
}

function resetCoverStubs() {
  parserMod.pageByteCalls.length = 0;
  parserMod.writtenFiles.clear();
  parserMod.existingFiles.clear();
  parserMod.writeFails.clear();
  parserMod.logs.length = 0;
}

// F1–F6 成功路径：parseChapters 的 await 点回填 coverUrl + 首页字节落盘
PdfBookParser.setCacheRoot("/cache");
parserMod.setInjectedPageCount(25);
parserMod.setInjectedPageBytes(JPEG_HOME.buffer);
resetCoverStubs();
const fBook = freshCoverBook("三体", "三体.pdf", "file:///books/san.pdf");
const fChapters = await parser.parseChapters(fBook);
ok("F1 pageCount=25 -> 3 章（封面回填不改变分章）", fChapters.length, 3);
ok("F2 coverUrl 非空", typeof fBook.coverUrl === "string" && fBook.coverUrl.length > 0, true);
ok("F3 落点复用既有 covers 目录（不新造第二处）", fBook.coverUrl.startsWith("/cache/covers/"), true);
ok("F4 文件名 = 上游 md5Encode16(bookUrl).jpg",
  fBook.coverUrl, "/cache/covers/" + md5Mod.md5Encode16("file:///books/san.pdf") + ".jpg");
const fWritten = parserMod.writtenFiles.get(fBook.coverUrl);
ok("F5 目标文件已写盘且字节 = 首页字节",
  fWritten === undefined ? "missing" : Array.from(fWritten).join(","), JPEG_JOINED);
ok("F6 只取第 0 页字节（pathOf 已剥 file://）", parserMod.pageByteCalls.join(","), "/books/san.pdf#0");

// F7–F8 fastCheck=true：既有封面命中即跳过（与上游 init{upBookCover(true)} 同口径）
resetCoverStubs();
parserMod.existingFiles.add(fBook.coverUrl);
const fBook2 = freshCoverBook("三体", "三体.pdf", "file:///books/san.pdf");
fBook2.coverUrl = fBook.coverUrl;
await parser.parseChapters(fBook2);
ok("F7 fastCheck 命中既有封面 -> 不再取首页字节", parserMod.pageByteCalls.length, 0);
ok("F8 fastCheck 命中既有封面 -> 不重写文件", parserMod.writtenFiles.size, 0);

// F9–F11 首页无字节：失败显式（coverUrl 回退 + warn），不留悬空路径
resetCoverStubs();
parserMod.setInjectedPageBytes(null);
const fBad = freshCoverBook("坏页", "坏页.pdf", "file:///books/bad.pdf");
await parser.parseChapters(fBad);
ok("F9 首页无字节 -> coverUrl 保持空（不写悬空路径）", fBad.coverUrl, null);
ok("F10 首页无字节 -> 有 warn（失败不静默）", parserMod.logs.length > 0, true);
ok("F11 首页无字节 -> 不落文件", parserMod.writtenFiles.size, 0);

// F12–F14 加密 / 不可解析 PDF（pageCount=-1 路径）：行为明确
resetCoverStubs();
parserMod.setInjectedPageCount(-1);
const fEnc = freshCoverBook("", "enc.pdf", "file:///books/enc.pdf");
const encChapters = await parser.parseChapters(fEnc);
ok("F12 pageCount=-1（加密/不可解析）-> 0 章", encChapters.length, 0);
ok("F13 pageCount=-1 -> 不取首页字节（不做封面）", parserMod.pageByteCalls.length, 0);
PdfBookParser.upBookInfo(fEnc);
ok("F14 pageCount=-1 -> intro=书籍导入异常", fEnc.intro, "书籍导入异常");

// F15–F17 cacheRoot 未注入：显式告警、不静默落盘
PdfBookParser.setCacheRoot("");
parserMod.setInjectedPageCount(2);
parserMod.setInjectedPageBytes(JPEG_HOME.buffer);
resetCoverStubs();
const fNoRoot = freshCoverBook("无根", "无根.pdf", "file:///books/noroot.pdf");
await parser.parseChapters(fNoRoot);
ok("F15 cacheRoot 未注入 -> coverUrl 仍空", fNoRoot.coverUrl, null);
ok("F16 cacheRoot 未注入 -> 有 warn（不静默）", parserMod.logs.length > 0, true);
ok("F17 cacheRoot 未注入 -> 不落文件", parserMod.writtenFiles.size, 0);
PdfBookParser.setCacheRoot("/cache");

// F18–F19 写盘失败（FileUtils.writeBytes 返回 false）：同样显式失败，不留悬空路径
resetCoverStubs();
parserMod.setInjectedPageCount(4);
parserMod.setInjectedPageBytes(JPEG_HOME.buffer);
const fDisk = freshCoverBook("盘满", "盘满.pdf", "file:///books/full.pdf");
parserMod.writeFails.add(PdfBookParser.coverPathOf(fDisk));
await parser.parseChapters(fDisk);
ok("F18 写盘失败 -> coverUrl 回退为空", fDisk.coverUrl, null);
ok("F19 写盘失败 -> 有 warn（失败不静默）", parserMod.logs.length > 0, true);
parserMod.writeFails.clear();

console.log("---");
console.log("product PdfBookParser.ets sha256=" + sha(bookParserText));
console.log((failed === 0 ? "rc=0" : "rc=1") + "  assertions=" + seq + "  failed=" + failed);
process.exitCode = failed === 0 ? 0 : 1;
