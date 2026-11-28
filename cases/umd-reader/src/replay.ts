/**
 * UMD 读方向重放：与 harness/Main.java 逐页对齐。
 *
 * 页序（与 Java 侧完全一致）：
 *   readError|<Java异常简单名>|<message>          —— 解析抛错时只输出这一页
 *   header|<UmdHeader.toString()>
 *   book|num=..|totalContentLen=..|contentLengths=..|contentsSize=..|titleCount=..
 *   titles|<标题以 \u0001 连接>
 *   cover|<len|null>|<HEX|null>
 *   raw|<正文流 HEX>
 *   content|<i>|<len>|<getContentString>  或  content|<i>|ERROR|<Java异常简单名>
 *
 * 解压走 node:zlib（平台能力注入 store 的 Inflater 接口），golden 侧是 JDK 的 Inflater。
 */
import { inflateSync } from "node:zlib";

import { FIXTURE_HEX, FIXTURE_NAMES } from "./fixtures.ts";
import { toHex, UmdBook, UmdError, UmdReader, type Inflater } from "./store.ts";

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];

const inflater: Inflater = {
  inflate: (compress: number[]): number[] => Array.from(inflateSync(Buffer.from(compress))),
};

function hexToBytes(hex: string): number[] {
  const out: number[] = [];
  for (let i = 0; i < hex.length; i += 2) {
    out.push(Number.parseInt(hex.substring(i, i + 2), 16));
  }
  return out;
}

function javaNameOf(error: Error): string {
  if (error instanceof UmdError) {
    return error.javaName;
  }
  if (error instanceof Error) {
    return error.message;
  }
  return "Throwable";
}

function messageOf(error: Error): string {
  if (error instanceof Error) {
    return error.message;
  }
  return "null";
}

function joinInts(values: number[]): string {
  const parts: string[] = [];
  for (let i = 0; i < values.length; i++) {
    parts.push(String(values[i]));
  }
  return parts.join(",");
}

function observe(bytes: number[]): string[] {
  const pages: string[] = [];
  const reader = new UmdReader(inflater);
  let book: UmdBook;
  try {
    book = reader.read(bytes);
  } catch (error) {
    pages.push("readError|" + javaNameOf(error) + "|" + messageOf(error));
    return pages;
  }
  pages.push("header|" + book.getHeader().toString());
  const chapters = book.getChapters();
  pages.push("book|num=" + String(book.getNum()) +
    "|totalContentLen=" + String(chapters.getTotalContentLen()) +
    "|contentLengths=" + joinInts(chapters.contentLengths) +
    "|contentsSize=" + String(chapters.contents.size()) +
    "|titleCount=" + String(chapters.getTitles().length));
  const titles: string[] = [];
  for (let i = 0; i < chapters.getTitles().length; i++) {
    titles.push(chapters.getTitle(i));
  }
  pages.push("titles|" + titles.join("\u0001"));
  const cover = book.getCover().getCoverData();
  pages.push("cover|" + (cover === null ? "null" : String(cover.length)) +
    "|" + (cover === null ? "null" : toHex(cover)));
  pages.push("raw|" + toHex(chapters.contents.toByteArray()));
  for (let i = 0; i < chapters.getTitles().length; i++) {
    try {
      const content = chapters.getContent(i);
      pages.push("content|" + String(i) + "|" + String(content.length) + "|" + chapters.getContentString(i));
    } catch (error) {
      pages.push("content|" + String(i) + "|ERROR|" + javaNameOf(error));
    }
  }
  return pages;
}

for (let i = 0; i < FIXTURE_NAMES.length; i++) {
  const pages = observe(hexToBytes(FIXTURE_HEX[i]));
  scenarios.push({ scenario: FIXTURE_NAMES[i], pages: pages.map((text) => ({ text })) });
}

process.stdout.write(JSON.stringify(scenarios, null, 2) + "\n");
