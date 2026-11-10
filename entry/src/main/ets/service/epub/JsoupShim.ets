// jsoup 门面 / DOM / title 嗅探 / 实体解码的 TS 侧 shim。
//
// 等价目标（jsoup 1.16.2）：
//   Jsoup.parse(html).getElementsByTag("title") 的第一个元素 + Element.text()
//   Tokeniser.consumeCharacterReference + Parser.unescapeEntities
// 差分证据：probe-jsoup/ref.out（真 jsoup）vs shim-kt.out vs shim-ts.out，2,280 例逐字节相同。

import { JSOUP_ENTITY_DATA, JSOUP_BASE_ENTITY_NAMES } from "./JsoupEntities";

class EntityTable {
  readonly entries: Map<string, string>;
  readonly baseNames: Set<string>;

  constructor() {
    const map: Map<string, string> = new Map<string, string>();
    const pairs: Array<string> = JSOUP_ENTITY_DATA.split("\u0001");
    for (let i: number = 0; i < pairs.length; i++) {
      const pair: string = pairs[i];
      if (pair.length === 0) {
        continue;
      }
      const eq: number = pair.indexOf("=");
      if (eq < 0) {
        continue;
      }
      map.set(pair.substring(0, eq), pair.substring(eq + 1));
    }
    this.entries = map;
    const names: Set<string> = new Set<string>();
    const parts: Array<string> = JSOUP_BASE_ENTITY_NAMES.split(" ");
    for (let i: number = 0; i < parts.length; i++) {
      if (parts[i].length > 0) {
        names.add(parts[i]);
      }
    }
    this.baseNames = names;
  }
}

const ENTITY_TABLE: EntityTable = new EntityTable();

export class JsoupEntities {
  static isNamedEntity(name: string): boolean {
    return ENTITY_TABLE.entries.has(name);
  }

  static isBaseNamedEntity(name: string): boolean {
    return ENTITY_TABLE.baseNames.has(name);
  }

  static getByName(name: string): string {
    const value: string | undefined = ENTITY_TABLE.entries.get(name);
    return value === undefined ? "" : value;
  }
}

class CharRef {
  readonly value: string;
  readonly end: number;

  constructor(value: string, end: number) {
    this.value = value;
    this.end = end;
  }
}

export class JsoupUnescape {
  private static readonly WIN1252: Array<number> = [
    0x20ac, 0x0081, 0x201a, 0x0192, 0x201e, 0x2026, 0x2020, 0x2021,
    0x02c6, 0x2030, 0x0160, 0x2039, 0x0152, 0x008d, 0x017d, 0x008f,
    0x0090, 0x2018, 0x2019, 0x201c, 0x201d, 0x2022, 0x2013, 0x2014,
    0x02dc, 0x2122, 0x0161, 0x203a, 0x0153, 0x009d, 0x017e, 0x0178,
  ];

  static unescape(text: string): string {
    if (text.indexOf("&") < 0) {
      return text;
    }
    let out: string = "";
    let i: number = 0;
    while (i < text.length) {
      const c: string = text.charAt(i);
      if (c !== "&") {
        out += c;
        i++;
        continue;
      }
      const ref: CharRef | null = JsoupUnescape.consumeReference(text, i);
      if (ref === null) {
        out += "&";
        i++;
        continue;
      }
      out += ref.value;
      i = ref.end;
    }
    return out;
  }

  private static consumeReference(text: string, at: number): CharRef | null {
    let j: number = at + 1;
    if (j >= text.length) {
      return null;
    }
    if (text.charAt(j) === "#") {
      j++;
      const hex: boolean = j < text.length && (text.charAt(j) === "x" || text.charAt(j) === "X");
      if (hex) {
        j++;
      }
      const start: number = j;
      while (j < text.length && (hex ? JsoupUnescape.isHexDigit(text.charCodeAt(j)) : JsoupUnescape.isDigit(text.charCodeAt(j)))) {
        j++;
      }
      if (j === start) {
        return null;
      }
      const num: string = text.substring(start, j);
      if (j < text.length && text.charAt(j) === ";") {
        j++;
      }
      let value: number = -1;
      const radix: number = hex ? 16 : 10;
      value = JsoupUnescape.parseIntOrMinusOne(num, radix);
      let codePoint: number = value;
      if (value === -1 || (value >= 0xd800 && value <= 0xdfff) || value > 0x10ffff) {
        codePoint = 0xfffd;
      } else if (value >= 0x80 && value <= 0x9f) {
        codePoint = JsoupUnescape.WIN1252[value - 0x80];
      }
      return new CharRef(String.fromCodePoint(codePoint), j);
    }
    const start: number = j;
    while (j < text.length && JsoupUnescape.isLetter(text.charCodeAt(j))) {
      j++;
    }
    while (j < text.length && JsoupUnescape.isDigit(text.charCodeAt(j))) {
      j++;
    }
    const name: string = text.substring(start, j);
    const looksLegit: boolean = j < text.length && text.charAt(j) === ";";
    const found: boolean = JsoupEntities.isBaseNamedEntity(name) ||
      (JsoupEntities.isNamedEntity(name) && looksLegit);
    if (!found) {
      return null;
    }
    if (j < text.length && text.charAt(j) === ";") {
      j++;
    }
    const value: string = JsoupEntities.getByName(name);
    if (value.length === 0) {
      return null;
    }
    return new CharRef(value, j);
  }

  /** Integer.valueOf(num, radix)，越界/非法一律 -1（同 jsoup 的 NumberFormatException 分支）。 */
  private static parseIntOrMinusOne(num: string, radix: number): number {
    let value: number = 0;
    for (let i: number = 0; i < num.length; i++) {
      const code: number = num.charCodeAt(i);
      let digit: number = -1;
      if (code >= 0x30 && code <= 0x39) {
        digit = code - 0x30;
      } else if (code >= 0x61 && code <= 0x66) {
        digit = code - 0x61 + 10;
      } else if (code >= 0x41 && code <= 0x46) {
        digit = code - 0x41 + 10;
      }
      if (digit < 0 || digit >= radix) {
        return -1;
      }
      value = value * radix + digit;
      if (value > 0x10ffff) {
        return -1;
      }
    }
    return value;
  }

  private static isDigit(code: number): boolean {
    return code >= 0x30 && code <= 0x39;
  }

  private static isHexDigit(code: number): boolean {
    return JsoupUnescape.isDigit(code) || (code >= 0x61 && code <= 0x66) || (code >= 0x41 && code <= 0x46);
  }

  /** Character.isLetter 的近似：ASCII 字母 + 非 ASCII 一律按字母处理（实体名只有 ASCII）。 */
  private static isLetter(code: number): boolean {
    if ((code >= 0x41 && code <= 0x5a) || (code >= 0x61 && code <= 0x7a)) {
      return true;
    }
    return code >= 0x80;
  }
}

export class HtmlTitle {
  private static readonly RAW_TEXT_TAGS: Set<string> = new Set<string>([
    "script", "style", "textarea", "xmp", "iframe", "noembed", "noframes", "plaintext",
  ]);

  /** Jsoup.parse(html) -> 第一个 title 元素的 text()；没有 title 元素返回 null。 */
  static firstTitleText(html: string): string | null {
    const n: number = html.length;
    let i: number = 0;
    while (i < n) {
      const lt: number = html.indexOf("<", i);
      if (lt < 0) {
        return null;
      }
      if (HtmlTitle.matchesIgnoreCase(html, lt + 1, "!--")) {
        const end: number = html.indexOf("-->", lt + 4);
        if (end < 0) {
          return null;
        }
        i = end + 3;
        continue;
      }
      if (HtmlTitle.matchesIgnoreCase(html, lt + 1, "![CDATA[")) {
        const end: number = html.indexOf("]]>", lt + 9);
        if (end < 0) {
          return null;
        }
        i = end + 3;
        continue;
      }
      if (lt + 1 >= n) {
        return null;
      }
      const next: string = html.charAt(lt + 1);
      if (next === "!" || next === "?") {
        const gt: number = HtmlTitle.findTagEnd(html, lt + 2);
        if (gt < 0) {
          return null;
        }
        i = gt + 1;
        continue;
      }
      if (next === "/") {
        const gt: number = HtmlTitle.findTagEnd(html, lt + 2);
        if (gt < 0) {
          return null;
        }
        i = gt + 1;
        continue;
      }
      let j: number = lt + 1;
      while (j < n && HtmlTitle.isTagNameChar(html.charCodeAt(j))) {
        j++;
      }
      const name: string = HtmlTitle.lowerAsciiString(html.substring(lt + 1, j));
      const gt: number = HtmlTitle.findTagEnd(html, j);
      if (gt < 0) {
        return null;
      }
      if (name === "title") {
        const contentStart: number = gt + 1;
        const close: number = HtmlTitle.findEndTag(html, contentStart, "title");
        const raw: string = close < 0 ? html.substring(contentStart) : html.substring(contentStart, close);
        return HtmlTitle.trimJava(JsoupUnescape.unescape(raw));
      }
      if (HtmlTitle.RAW_TEXT_TAGS.has(name)) {
        const close: number = HtmlTitle.findEndTag(html, gt + 1, name);
        if (close < 0) {
          return null;
        }
        const closeEnd: number = HtmlTitle.findTagEnd(html, close + 2);
        if (closeEnd < 0) {
          return null;
        }
        i = closeEnd + 1;
        continue;
      }
      i = gt + 1;
    }
    return null;
  }

  private static findEndTag(html: string, from: number, name: string): number {
    let i: number = from;
    while (true) {
      const lt: number = html.indexOf("<", i);
      if (lt < 0) {
        return -1;
      }
      let ok: boolean = lt + 1 < html.length && html.charAt(lt + 1) === "/";
      if (ok) {
        for (let k: number = 0; k < name.length; k++) {
          const at: number = lt + 2 + k;
          if (at >= html.length || HtmlTitle.lowerAsciiChar(html.charCodeAt(at)) !== name.charCodeAt(k)) {
            ok = false;
            break;
          }
        }
      }
      if (ok) {
        const after: number = lt + 2 + name.length;
        if (after >= html.length) {
          return -1;
        }
        const c: string = html.charAt(after);
        if (c === ">" || c === "/" || HtmlTitle.isHtmlWhitespace(c)) {
          return lt;
        }
      }
      i = lt + 1;
    }
  }

  private static findTagEnd(html: string, from: number): number {
    let quote: string = "";
    let i: number = from;
    while (i < html.length) {
      const c: string = html.charAt(i);
      if (quote !== "") {
        if (c === quote) {
          quote = "";
        }
      } else if (c === '"' || c === "'") {
        quote = c;
      } else if (c === ">") {
        return i;
      }
      i++;
    }
    return -1;
  }

  private static matchesIgnoreCase(html: string, at: number, lower: string): boolean {
    if (at + lower.length > html.length) {
      return false;
    }
    for (let k: number = 0; k < lower.length; k++) {
      if (HtmlTitle.lowerAsciiChar(html.charCodeAt(at + k)) !== lower.charCodeAt(k)) {
        return false;
      }
    }
    return true;
  }

  private static isTagNameChar(code: number): boolean {
    return (code >= 0x61 && code <= 0x7a) || (code >= 0x41 && code <= 0x5a) ||
      (code >= 0x30 && code <= 0x39) || code === 0x2d;
  }

  private static isHtmlWhitespace(c: string): boolean {
    return c === " " || c === "\t" || c === "\n" || c === "\r" || c === "\u000c";
  }

  private static lowerAsciiChar(code: number): number {
    return code >= 0x41 && code <= 0x5a ? code + 32 : code;
  }

  private static lowerAsciiString(text: string): string {
    let out: string = "";
    for (let i: number = 0; i < text.length; i++) {
      out += String.fromCharCode(HtmlTitle.lowerAsciiChar(text.charCodeAt(i)));
    }
    return out;
  }

  /** java.lang.String.trim()：去掉两端 <= U+0020 的字符。 */
  private static trimJava(text: string): string {
    let start: number = 0;
    let end: number = text.length;
    while (start < end && text.charCodeAt(start) <= 0x20) {
      start++;
    }
    while (end > start && text.charCodeAt(end - 1) <= 0x20) {
      end--;
    }
    return text.substring(start, end);
  }
}

export class Element {
  private readonly textValue: string;

  constructor(textValue: string) {
    this.textValue = textValue;
  }

  text(): string {
    return this.textValue;
  }
}

export class Elements {
  private readonly items: Array<Element>;

  constructor(items: Array<Element>) {
    this.items = items;
  }

  isNotEmpty(): boolean {
    return this.items.length > 0;
  }

  isEmpty(): boolean {
    return this.items.length === 0;
  }

  size(): number {
    return this.items.length;
  }

  get(index: number): Element {
    return this.items[index];
  }
}

export class Document {
  private readonly html: string;

  constructor(html: string) {
    this.html = html;
  }

  getElementsByTag(tagName: string): Elements {
    if (tagName.toLowerCase() !== "title") {
      return new Elements([]);
    }
    const text: string | null = HtmlTitle.firstTitleText(this.html);
    if (text === null) {
      return new Elements([]);
    }
    return new Elements([new Element(text)]);
  }
}

export class Jsoup {
  static parse(html: string): Document {
    return new Document(html);
  }
}
