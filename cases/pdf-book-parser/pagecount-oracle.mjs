#!/usr/bin/env node
// cases/pdf-book-parser/pagecount-oracle.mjs —— pageCount 替身 + parseChapters / upBookInfo 的不变量 oracle。
//
// 做法同 cases/pdf-book-parser/src/replay.ts：把产品 .ets 复制成 .ts（只改 import 与类型名），用 Node 的
// typescript 剥类型能力原样重放。**只证明 TS 语义等价，不是 ArkTS 运行时等价**（PIPELINE 硬性规则 8）。
//
// 三组断言：
//   A  PdfPageCount.pageCountFromBytes：a=3（明文）、b=3（对象流内页树）、c=-1（截断流抛错→折 -1）；
//      并验证「明文命中就完全不解压」（a 的 inflate 调用数 = 0）。
//   B  parseChapters：pageCount 0/1/9/10/11/20/1334 → 0/1/1/1/2/2/134 章，index/title/url 逐个核对。
//   C  upBookInfo：pageCount=-1 → intro='书籍导入异常' 且书名不回填；可得 → 书名空才回填。
//
// 替换面（脚本逐个断言发生次数，其余字节不动）：A 组给 inflateZlib 套一层计数壳；B/C 组把 7 行 import
// 换成边界桩、把 fileIo.File 类型名换成本地类型、把最后一跳 return PdfPageCount.pageCountFromBytes(bytes)
// 换成注入值。fileIo / Book / BookChapter / Logger 都是【边界替身】，与 D1 case 的转写面划分一致。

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

const PAGE_COUNT_SRC = resolve(productDir, "PdfPageCount.ets");
const BOOK_PARSER_SRC = resolve(productDir, "PdfBookParser.ets");
for (const p of [PAGE_COUNT_SRC, BOOK_PARSER_SRC]) {
  if (!existsSync(p)) fail("产品文件不存在：" + p);
}

const sha = (t) => createHash("sha256").update(t, "utf8").digest("hex");
const pageCountText = readFileSync(PAGE_COUNT_SRC, "utf8");
const bookParserText = readFileSync(BOOK_PARSER_SRC, "utf8");

function replaceOnce(src, from, to, label) {
  const parts = src.split(from);
  if (parts.length !== 2) fail(label + " 命中 " + (parts.length - 1) + " 次（期望 1）：" + from);
  return parts[0] + to + parts[1];
}

// ── A 组：重放 PdfPageCount.ets，只加 inflate 计数壳 ───────────────────────────────
const INFLATE_SIG = "function inflateZlib(data: Uint8Array, start: number, end: number): Uint8Array {";
let pageCountTs = replaceOnce(pageCountText, INFLATE_SIG,
  "function inflateZlibOrig(data: Uint8Array, start: number, end: number): Uint8Array {", "A: inflateZlib 定义");
pageCountTs += [
  "",
  "export let inflateCalls: number = 0;",
  "export function resetInflateCalls(): void { inflateCalls = 0; }",
  INFLATE_SIG,
  "  inflateCalls++;",
  "  return inflateZlibOrig(data, start, end);",
  "}",
  "",
].join("\n");

// ── B/C 组：重放 PdfBookParser.ets，只换 import / 类型名 / 最后一跳 ─────────────────
const importBlock = bookParserText.split("\n").filter((l) => l.startsWith("import ")).join("\n");
let bookParserTs = bookParserText.split(importBlock).length === 2
  ? bookParserText.replace(importBlock, "")
  : fail("BC: import 块不是连续一段");

const PRELUDE = [
  "// [oracle-prelude] 边界替身（与 D1 case 的转写面划分一致），不入转写面。",
  "export let injectedPageCount: number = -1;",
  "export function setInjectedPageCount(n: number): void { injectedPageCount = n; }",
  "export const logs: string[] = [];",
  "export class Book {",
  "  bookUrl: string = '';",
  "  name: string = '';",
  "  originName: string = '';",
  "  intro: string = '';",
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
  "export function pathOf(uri: string): string { return uri; }",
  "const PDF_BYTES: number[] = [37, 80, 68, 70, 45, 49, 46, 52, 10, 37, 0, 0, 0, 0, 0, 0];",
  "export const fileIo = {",
  "  OpenMode: { READ_ONLY: 0 },",
  "  accessSync: (_p: string): boolean => true,",
  "  statSync: (_p: string): Record<string, number> => ({ size: PDF_BYTES.length }),",
  "  openSync: (_p: string, _m: number): Record<string, number> => ({ fd: 7 }),",
  "  readSync: (_fd: number, buf: ArrayBuffer): number => {",
  "    const view: Uint8Array = new Uint8Array(buf);",
  "    for (let i = 0; i < PDF_BYTES.length && i < view.length; i++) view[i] = PDF_BYTES[i];",
  "    return PDF_BYTES.length;",
  "  },",
  "  closeSync: (_f: Record<string, number>): void => { },",
  "};",
  "export class PdfPageCount {",
  "  static pageCountFromBytes(_bytes: Uint8Array): number { return injectedPageCount; }",
  "}",
  "",
].join("\n");

bookParserTs = replaceOnce(bookParserTs, "let file: fileIo.File | null = null;",
  "let file: Record<string, number> | null = null;", "BC: fileIo.File 类型名");
bookParserTs = replaceOnce(bookParserTs, "      return PdfPageCount.pageCountFromBytes(bytes);",
  "      return injectedPageCount;", "BC: 最后一跳注入");
bookParserTs = PRELUDE + bookParserTs;

if (!existsSync(work)) mkdirSync(work, { recursive: true });
writeFileSync(resolve(work, "package.json"), '{\n  "type": "module"\n}\n', "utf8");
writeFileSync(resolve(work, "PdfPageCount.ts"), pageCountTs, "utf8");
writeFileSync(resolve(work, "PdfBookParser.ts"), bookParserTs, "utf8");

const pageCountMod = await import(pathToFileURL(resolve(work, "PdfPageCount.ts")).href);
const parserMod = await import(pathToFileURL(resolve(work, "PdfBookParser.ts")).href);
const PdfPageCount = pageCountMod.PdfPageCount;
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
function throwsAsUnavailable(label, fn) {
  seq++;
  let value = null;
  let threw = false;
  try {
    value = fn();
  } catch (e) {
    threw = true;
  }
  const pass = threw;
  if (!pass) failed++;
  console.log((pass ? "ok  " : "FAIL") + " " + String(seq).padStart(2, "0") + "  " + label
    + "  got=" + (threw ? "throw" : JSON.stringify(value)) + ' want="throw"');
}

// ── A 组 ───────────────────────────────────────────────────────────────────────
const fixture = (n) => new Uint8Array(readFileSync(resolve(caseDir, "fixtures/" + n)));
const A_TEXT = fixture("a-plaintext.pdf");
const B_OBJSTM = fixture("b-objstm.pdf");
const C_CORRUPT = fixture("c-corrupt.pdf");

pageCountMod.resetInflateCalls();
ok("A1 明文 a-plaintext -> 3 页", PdfPageCount.pageCountFromBytes(A_TEXT), 3);
ok("A2 明文命中即不解压（inflate 调用数）", pageCountMod.inflateCalls, 0);
pageCountMod.resetInflateCalls();
ok("A3 对象流 b-objstm -> 3 页", PdfPageCount.pageCountFromBytes(B_OBJSTM), 3);
ok("A4 对象流路径确实解压过（inflate 调用数 > 0）", pageCountMod.inflateCalls > 0, true);
pageCountMod.resetInflateCalls();
throwsAsUnavailable("A5 截断流 c-corrupt 抛错（上层折 -1）", () => PdfPageCount.pageCountFromBytes(C_CORRUPT));
ok("A6 截断流确实尝试过解压（inflate 调用数 > 0）", pageCountMod.inflateCalls > 0, true);
ok("A7 空字节 -> -1", PdfPageCount.pageCountFromBytes(new Uint8Array(0)), -1);
ok("A8 非 PDF 垃圾字节 -> -1", PdfPageCount.pageCountFromBytes(new TextEncoder().encode("hello world /Type")), -1);

// ── B 组：parseChapters 分章算式（上游 getChapterList:174-191） ────────────────────
const parser = new PdfBookParser();
function bookFor(pageCount) {
  parserMod.setInjectedPageCount(pageCount);
  const b = new parserMod.Book();
  b.bookUrl = "file:///books/x.pdf";
  b.name = "x";
  b.originName = "x.pdf";
  return b;
}
const CASES = [[0, 0], [1, 1], [9, 1], [10, 1], [11, 2], [20, 2], [1334, 134]];
for (const pair of CASES) {
  const chapters = await parser.parseChapters(bookFor(pair[0]));
  ok("B pageCount=" + pair[0] + " -> 章数", chapters.length, pair[1]);
  if (chapters.length > 0) {
    ok("B pageCount=" + pair[0] + " 首章 title/url/index/bookUrl",
      chapters[0].title + "|" + chapters[0].url + "|" + chapters[0].index + "|" + chapters[0].bookUrl,
      "分段_0|pdf_0|0|file:///books/x.pdf");
    const last = chapters[chapters.length - 1];
    ok("B pageCount=" + pair[0] + " 末章 title/url/index",
      last.title + "|" + last.url + "|" + last.index,
      "分段_" + (pair[1] - 1) + "|pdf_" + (pair[1] - 1) + "|" + (pair[1] - 1));
  }
}

// ── C 组：upBookInfo 错误路径（上游 upBookInfo:213-224） ───────────────────────────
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

// ── E 组：跨模块贯通（真 PdfPageCount 出页数 → 真 parseChapters 出目录） ──────────
parserMod.setInjectedPageCount(PdfPageCount.pageCountFromBytes(A_TEXT));
const endToEnd = await parser.parseChapters(bookFor(PdfPageCount.pageCountFromBytes(A_TEXT)));
ok("E1 夹具 a -> 3 页 -> 1 章 分段_0", endToEnd.length + "|" + endToEnd[0].title, "1|分段_0");

console.log("---");
console.log("product PdfPageCount.ets sha256=" + sha(pageCountText));
console.log("product PdfBookParser.ets sha256=" + sha(bookParserText));
console.log((failed === 0 ? "rc=0" : "rc=1") + "  assertions=" + seq + " failed=" + failed);
process.exitCode = failed === 0 ? 0 : 1;
