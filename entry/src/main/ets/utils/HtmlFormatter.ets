// Kotlin 源: app/src/main/java/io/legado/app/utils/HtmlFormatter.kt（246 行）
// 本批只移植 EPUB 正文链路（jsoup-free）：format(75-89) + formatKeepImg/formatKeepImgMapped(155-194)
// 以及它们用到的常量（11-17、42-49）。简介/字数/信息卡等 jsoup 入口不在本批。
//
// 逐行对应关系：
//   nbspRegex / espRegex / noPrintRegex / wrapHtmlRegex / commentRegex /
//   notImgHtmlRegex / otherHtmlRegex / formatImagePattern / indent1Regex / indent2Regex / lastRegex
//   format(html, otherRegex) / format(html, otherRegex, paragraphIndent, projection) /
//   formatKeepImg / formatKeepImgMapped —— 顺序、分支、字面量全部一致。
//
// 与 JVM 语义显式对齐的地方：
//   1. Java 的 \s = [ \t\n\x0B\f\r]（纯 ASCII），JS 的 \s 还含 NBSP/U+2000–200A/U+2028/9/U+FEFF 等。
//      所有正则里的 \s 都写成显式 ASCII 集合；这正是 golden 的 5 个怪行为里第 1、5 条依赖的语义。
//   2. 不带 MULTILINE 的 Java $ 还能匹配「末尾行终止符之前」；lastRegex 用等价的 lookahead 展开，
//      避免 JS 只认绝对结尾。
//   3. formatImagePattern 的 IGNORE_CASE 在 Java 默认只做 ASCII 大小写折叠，JS /i 是 Unicode
//      折叠（例如 U+017F 长 s 会匹配 s）。这里先用「只折叠 ASCII 的影子串」匹配，再用下标回原串切片，
//      组值仍然是原串大小写。
//   4. 逐 Char / 下标全部是 UTF-16 code unit；substring / length 与 JVM 一致。
//   5. 不「修好」任何怪行为：format() 不解实体、整段删 <img>、全角空格不归一、尾部保留 \n　　、
//      [^<>]* 在属性值的 > 处截断——都按原实现保留。

import { replaceMapped, unescapeHtml4 } from "./TextProjectionExtensions";
import { TextProjection, TextProjectionEdit } from "../domain/model/TextProjection";
import { getAbsoluteURL, PARAM_PATTERN } from "../service/epub/HtmlFormatterDependencies";

const NBSP_REGEX: RegExp = /(&nbsp;)+/;
const ESP_REGEX: RegExp = /(&ensp;|&emsp;)/;
const NO_PRINT_REGEX: RegExp = /(&thinsp;|&zwnj;|&zwj;|\u2009|\u200C|\u200D)/;
const WRAP_HTML_REGEX: RegExp = /<\/?(?:div|p|br|hr|h\d|article|dd|dl)[^>]*>/;
const COMMENT_REGEX: RegExp = /<!--[^>]*-->/;
const NOT_IMG_HTML_REGEX: RegExp = /<\/?(?!img)[a-zA-Z]+(?=[ >])[^<>]*>/;
const OTHER_HTML_REGEX: RegExp = /<\/?[a-zA-Z]+(?=[ >])[^<>]*>/;

/**
 * formatImagePattern，去掉 IGNORE_CASE 并把 \s 展开。
 * 匹配时会先构造只折叠 ASCII 的影子串，因此这里的字面量保持小写。
 */
const FORMAT_IMAGE_PATTERN_SOURCE: string =
  "<img[^>]*[ \\t\\n\\u000B\\f\\r]src[ \\t\\n\\u000B\\f\\r]*=[ \\t\\n\\u000B\\f\\r]*['\"]([^'\"{>]*\\{(?:[^{}]|\\{[^}>]+)+\\})['\"][^>]*>" +
  "|<img[^>]*[ \\t\\n\\u000B\\f\\r](?:data-src|src)[ \\t\\n\\u000B\\f\\r]*=[ \\t\\n\\u000B\\f\\r]*['\"]([^'\">]+)['\"][^>]*>" +
  "|<img[^>]*[ \\t\\n\\u000B\\f\\r]data-[^=>]*=[ \\t\\n\\u000B\\f\\r]*['\"]([^'\">]*)['\"][^>]*>";

const INDENT1_REGEX: RegExp = /[ \t\n\u000B\f\r]*\n+[ \t\n\u000B\f\r]*/;
const INDENT2_REGEX: RegExp = /^[\n \t\u000B\f\r]+/;
/** Java "[\\n\\s]+$"：$ 可落在末尾行终止符之前，用 lookahead 展开。 */
const LAST_REGEX: RegExp = /[ \t\n\u000B\f\r]+(?=(?:\r\n|[\n\r\u0085\u2028\u2029])?$)/;
const PARAGRAPH_INDENT: string = "\u3000\u3000";

interface ImageMatch {
  readonly index: number;
  readonly end: number;
  readonly groups: Array<string | undefined>;
}

interface IndexedExec extends RegExpExecArray {
  indices: Array<number[] | undefined>;
}

/** 只折叠 A-Z（Java CASE_INSENSITIVE 默认的 ASCII 语义），长度不变。 */
function asciiLower(value: string): string {
  let result: string = "";
  for (let i = 0; i < value.length; i++) {
    const code: number = value.charCodeAt(i);
    result += String.fromCharCode(code >= 0x41 && code <= 0x5a ? code + 0x20 : code);
  }
  return result;
}

/** 等价于 Kotlin formatImagePattern.findAll(html)，组值从原串按 d 标志下标切出。 */
function findImageMatches(text: string): ImageMatch[] {
  const shadow: string = asciiLower(text);
  const regex: RegExp = new RegExp(FORMAT_IMAGE_PATTERN_SOURCE, "gd");
  const matches: ImageMatch[] = [];
  let match: RegExpExecArray | null;
  while ((match = regex.exec(shadow)) !== null) {
    const indexed: IndexedExec = match as IndexedExec;
    const groups: Array<string | undefined> = [];
    for (let group = 1; group <= 3; group++) {
      const range: number[] | undefined = indexed.indices[group];
      groups.push(range === undefined ? undefined : text.substring(range[0], range[1]));
    }
    matches.push({ index: indexed.index, end: indexed.index + indexed[0].length, groups: groups });
    if (indexed[0].length === 0) {
      regex.lastIndex = indexed.index + 1;
    }
  }
  return matches;
}

// 对应上游 private format(html, otherRegex, paragraphIndent, projection)。
// 导出给批次 2 的简介/信息卡路径（paragraphIndent = ""）复用；批次 1 的 public format 只是固定缩进。
export function formatWithIndent(html: string | null, otherRegex: RegExp, paragraphIndent: string, projection: TextProjection | null): string {
  if (html === null) return "";
  let result: string = html;
  result = replaceMapped(result, NBSP_REGEX, " ", projection);
  result = replaceMapped(result, ESP_REGEX, " ", projection);
  result = replaceMapped(result, NO_PRINT_REGEX, "", projection);
  result = replaceMapped(result, WRAP_HTML_REGEX, "\n", projection);
  result = replaceMapped(result, COMMENT_REGEX, "", projection);
  result = replaceMapped(result, otherRegex, "", projection);
  result = replaceMapped(result, INDENT1_REGEX, "\n" + paragraphIndent, projection);
  result = replaceMapped(result, INDENT2_REGEX, paragraphIndent, projection);
  result = replaceMapped(result, LAST_REGEX, "", projection);
  return result;
}

export function format(html: string | null, otherRegex: RegExp = OTHER_HTML_REGEX): string {
  return formatWithIndent(html, otherRegex, PARAGRAPH_INDENT, null);
}

export function formatKeepImg(html: string | null, redirectUrl: string | null = null): string {
  return formatKeepImgMapped(html, redirectUrl, null);
}

export function formatKeepImgMapped(html: string | null, redirectUrl: string | null, projection: TextProjection | null): string {
  if (html === null) return "";
  const keepImgHtml: string = formatWithIndent(html, NOT_IMG_HTML_REGEX, PARAGRAPH_INDENT, projection);

  // 正则的“|”处于顶端而不处于（）中时，具有类似||的熔断效果，故以此机制简化原来的代码
  let appendPos: number = 0;
  let sb: string = "";
  const edits: TextProjectionEdit[] = [];
  for (const match of findImageMatches(keepImgHtml)) {
    let param: string = "";
    const before: number = sb.length;
    const group1: string | undefined = match.groups[0];
    let path: string;
    if (group1 !== undefined) {
      const urlMatch: RegExpExecArray | null = PARAM_PATTERN.exec(group1);
      if (urlMatch !== null) {
        param = "," + group1.substring(urlMatch.index + urlMatch[0].length);
        path = group1.substring(0, urlMatch.index);
      } else {
        path = group1;
      }
    } else if (match.groups[1] !== undefined) {
      path = match.groups[1];
    } else {
      path = match.groups[2] as string;
    }
    sb += keepImgHtml.substring(appendPos, match.index);
    sb += "<img src=\"" + getAbsoluteURL(redirectUrl, path) + param + "\">";
    if (projection !== null) {
      edits.push(new TextProjectionEdit(match.index, match.end, sb.length - before - (match.index - appendPos)));
    }
    appendPos = match.end;
  }
  if (appendPos < keepImgHtml.length) {
    sb += keepImgHtml.substring(appendPos);
  }
  if (projection !== null) {
    projection.replaceEdits(edits);
  }
  return sb;
}

// ===========================================================================
// 字数统计：上游 utils/HtmlFormatter.kt:233-245 countReadableTextLength
// ===========================================================================
//
// 上游：剔除容器型媒体标签及内容、未闭合 <svg>、空元素媒体标签、Markdown 媒体语法、
// XML 声明/doctype、data: URI，再交给 Jsoup.parse(text).text() 解出纯文本并计数
// （不计空白、U+00A0、U+3000）。
//
// 与 JVM 语义显式对齐：
//   1. 上游正则 (?i) 只做 ASCII 折叠，JS /i 是 Unicode 折叠；本段模式只含 ASCII 字面量，
//      等价（不含非 ASCII 字母）。
//   2. 上游 (?s) 使 . 匹配任意字符；JS 用 [\s\S]。
//   3. Jsoup.parse(text).text() 在本端由「去注释 → 去 script/style → 剥标签（引号感知）→
//      HTML4 实体解码」实现；计数只关心非空白字符，与 Jsoup 空白归一化无关。
//   4. Character.isWhitespace() || Character.isSpaceChar() 的并集由 isKotlinWhitespace 复刻。

const COUNT_MEDIA_BLOCK_REGEX: RegExp =
  /<(script|style|svg|math|video|audio|canvas|picture|iframe|object|embed|figure|template)\b[^>]*>[\s\S]*?<\/\1\s*>/gi;
const COUNT_UNCLOSED_SVG_REGEX: RegExp = /<svg\b[^>]*>[\s\S]*$/i;
const COUNT_VOID_MEDIA_REGEX: RegExp =
  /<(?:img|br|hr|input|source|track|area|col|link|meta)\b[^>]*\/?>/gi;
const COUNT_DATA_URI_REGEX: RegExp =
  /['"(]?data:[a-z0-9.+-]+\/[a-z0-9.+,-]+(?:;[a-z0-9.+-]+)?(?:;base64)?[^\s'"<>)]*['")]?/gi;
const COUNT_XML_DECL_REGEX: RegExp = /<\?[\s\S]*?\?>|<!doctype[^>]*>/gi;
const COUNT_MARKDOWN_MEDIA_REGEX: RegExp = /!\[[^\]]*\]\([^)]*\)/g;

/** Kotlin Char.isWhitespace() || Char.isSpaceChar() */
function isCountWhitespace(code: number): boolean {
  if (code >= 0x0009 && code <= 0x000d) return true;
  if (code >= 0x001c && code <= 0x0020) return true;
  if (code === 0x1680) return true;
  if (code >= 0x2000 && code <= 0x200a) return true;
  if (code === 0x2028 || code === 0x2029) return true;
  if (code === 0x202f || code === 0x205f || code === 0x3000) return true;
  if (code === 0x00a0 || code === 0x2007) return true;
  return false;
}

/** 等价 Jsoup.parse(html).text() 的去标签 + 实体解码（计数只需非空白字符）。 */
function htmlToReadableText(html: string): string {
  let text: string = html.replace(/<!--[\s\S]*?-->/g, "");
  text = text.replace(/<(script|style)\b[^>]*>[\s\S]*?<\/\1\s*>/gi, " ");
  let stripped: string = "";
  let i: number = 0;
  while (i < text.length) {
    const ch: string = text.charAt(i);
    if (ch !== "<") {
      stripped += ch;
      i++;
      continue;
    }
    let j: number = i + 1;
    let quote: string = "";
    let closed: boolean = false;
    while (j < text.length) {
      const c: string = text.charAt(j);
      if (quote.length > 0) {
        if (c === quote) quote = "";
      } else if (c === '"' || c === "'") {
        quote = c;
      } else if (c === ">") {
        closed = true;
        break;
      }
      j++;
    }
    if (closed) {
      stripped += " ";
      i = j + 1;
    } else {
      stripped += ch;
      i++;
    }
  }
  return unescapeHtml4(stripped);
}

/** 上游 HtmlFormatter.countReadableTextLength(content: String?): Int（BookHelp.saveText 字数） */
export function countReadableTextLength(content: string | null): number {
  if (content === null || content.length === 0) return 0;
  let text: string = content.replace(COUNT_MEDIA_BLOCK_REGEX, "");
  text = text.replace(COUNT_UNCLOSED_SVG_REGEX, "");
  text = text.replace(COUNT_VOID_MEDIA_REGEX, "");
  text = text.replace(COUNT_MARKDOWN_MEDIA_REGEX, "");
  text = text.replace(COUNT_XML_DECL_REGEX, "");
  text = text.replace(COUNT_DATA_URI_REGEX, "");
  text = htmlToReadableText(text);
  let count: number = 0;
  for (let i: number = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (isCountWhitespace(code) || code === 0x00a0 || code === 0x3000) continue;
    count++;
  }
  return count;
}
