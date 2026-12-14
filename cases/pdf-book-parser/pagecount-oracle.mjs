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
if (!existsSync(BOOK_PARSER_SRC)) fail("产品文件不存在：" + BOOK_PARSER_SRC);

const sha = (t) => createHash("sha256").update(t, "utf8").digest("hex");
const bookParserText = readFileSync(BOOK_PARSER_SRC, "utf8");

function replaceOnce(src, from, to, label) {
  const parts = src.split(from);
  if (parts.length !== 2) fail(label + " 命中 " + (parts.length - 1) + " 次（期望 1）：" + from);
  return parts[0] + to + parts[1];
}

// ── 重放 PdfBookParser.ets：换 import / 注入 pageCount 最后一跳 ───────────────────────
const importBlock = bookParserText.split("\n").filter((l) => l.startsWith("import ")).join("\n");
let bookParserTs = bookParserText.split(importBlock).length === 2
  ? bookParserText.replace(importBlock, "")
  : fail("import 块不是连续一段");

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
  "export const FILE_PREFIX: string = 'file://';",
  "export function pathOf(uri: string): string { return uri.indexOf(FILE_PREFIX) === 0 ? uri.substring(FILE_PREFIX.length) : uri; }",
  "export class PdfPageCount {",
  "  static pageCountFromPath(_path: string): number { return injectedPageCount; }",
  "}",
  "",
].join("\n");

bookParserTs = replaceOnce(bookParserTs, "      return PdfPageCount.pageCountFromPath(pathOf(uri));",
  "      return injectedPageCount;", "pageCount 最后一跳注入");
bookParserTs = PRELUDE + bookParserTs;

if (!existsSync(work)) mkdirSync(work, { recursive: true });
writeFileSync(resolve(work, "package.json"), '{\n  "type": "module"\n}\n', "utf8");
writeFileSync(resolve(work, "PdfBookParser.ts"), bookParserTs, "utf8");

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
function bookFor() {
  const b = new parserMod.Book();
  b.bookUrl = "file:///books/x.pdf";
  b.name = "x";
  b.originName = "x.pdf";
  return b;
}
const CASES = [[0, 0], [1, 1], [9, 1], [10, 1], [11, 2], [20, 2], [1334, 134]];
for (const pair of CASES) {
  parserMod.setInjectedPageCount(pair[0]);
  const chapters = await parser.parseChapters(bookFor());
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
const segBook = bookFor();
const ch0 = new parserMod.BookChapter();
ch0.index = 0;
const ch1 = new parserMod.BookChapter();
ch1.index = 1;
const ctx0 = await parser.loadChapterContent(segBook, ch0);
ok("E1 pageCount=11 章0 = 10 行页号标签（byte 形态同上游）", ctx0, imgs(0, 9));
const ctx1 = await parser.loadChapterContent(segBook, ch1);
ok("E2 pageCount=11 章1 = 1 行页号标签（末章截断）", ctx1, imgs(10, 10));

parserMod.setInjectedPageCount(-1);
const ctxMissing = await parser.loadChapterContent(bookFor(), ch0);
ok("E3 pageCount=-1 -> 空串（等价上游 pdfRenderer == null）", ctxMissing, "");

// E4/E5：resolveImagePath 平台归一（页号 → pdf-page://…；非页号返回空串）
ok("E4 resolveImagePath('7') -> pdf-page URI",
  parser.resolveImagePath(segBook, ch0, "7"), "pdf-page://%2Fbooks%2Fx.pdf/7");
ok("E5 resolveImagePath('epub-img.png') -> 空串（非页号不归一）",
  parser.resolveImagePath(segBook, ch0, "epub-img.png"), "");

console.log("---");
console.log("product PdfBookParser.ets sha256=" + sha(bookParserText));
console.log((failed === 0 ? "rc=0" : "rc=1") + "  assertions=" + seq + "  failed=" + failed);
process.exitCode = failed === 0 ? 0 : 1;
