// Kotlin 源: app/src/main/java/io/legado/app/utils/TextProjectionExtensions.kt（80 行）
// 本批只移植 replaceMapped×2 与 unescapeHtml4Mapped（56 行）；未移植需要 Android 的扩展。
//
// 与 JVM 语义显式对齐的地方：
//   1. Matcher.appendReplacement 的替换串语法（$1、命名组、反斜杠转义、$0、未知组抛错）逐行实现，
//      不用 JS String.replace 的替换串（两者对 $0、未知组、尾部 $ 的行为不同）。
//   2. Kotlin String.replace(Regex, String) 用的是 Kotlin 自己的 appendReplacement：
//      未知组名/越界组返回空串而不抛错；这里单独实现 kotlinAppendReplacement，与 projection 分支区分。
//   3. 正则匹配循环复刻 Java Matcher.find() 的零宽匹配推进（exec 的 lastIndex 对零宽不前进）。
//   4. 组区间用 RegExp 的 d 标志（hasIndices）；Java 的 start(group)/end(group) 是 UTF-16 code unit 下标。
//   5. unescapeHtml4Mapped 逐实体 translate：命名实体查表用「同一段内最长匹配」，等价于
//      LookupTranslator 的 longest → shortest 循环；数值实体逐分支复刻 NumericEntityUnescaper
//      （默认 semiColonRequired，缺分号不消费；parseInt 溢出返回 0；0x110000 以上抛 IllegalArgumentException）。
//   6. 逐 Char 遍历用 charCodeAt / charAt，保持 UTF-16 code unit 语义；孤立代理项按 JVM 处理。

import { TextProjection, TextProjectionEdit, TextProjectionPiece } from "../domain/model/TextProjection";
import {
  BASIC_UNESCAPE,
  HTML40_EXTENDED_UNESCAPE,
  ISO8859_1_UNESCAPE,
} from "../lib/jsoup/HtmlEntities";
import type { HtmlEntityEntry } from "../lib/jsoup/HtmlEntities";

/* ------------------------------------------------------------------------------------------------
 * 正则辅助
 * ---------------------------------------------------------------------------------------------- */

interface CaptureInfo {
  readonly count: number;
  readonly names: Map<string, number>;
}

/** 轻量解析 pattern 的捕获组数量与命名组下标（跳过字符类与转义）。 */
function captureInfoOf(source: string): CaptureInfo {
  let count: number = 0;
  const names: Map<string, number> = new Map<string, number>();
  let inClass: boolean = false;
  let i: number = 0;
  while (i < source.length) {
    const ch: string = source.charAt(i);
    if (ch === "\\") {
      i += 2;
      continue;
    }
    if (inClass) {
      if (ch === "]") inClass = false;
      i++;
      continue;
    }
    if (ch === "[") {
      inClass = true;
      i++;
      continue;
    }
    if (ch === "(") {
      if (source.charAt(i + 1) === "?") {
        const kind: string = source.charAt(i + 2);
        if (kind === "<" && source.charAt(i + 3) !== "=" && source.charAt(i + 3) !== "!") {
          const close: number = source.indexOf(">", i + 3);
          count++;
          if (close >= 0) names.set(source.substring(i + 3, close), count);
          i = close >= 0 ? close + 1 : i + 1;
          continue;
        }
      } else {
        count++;
      }
    }
    i++;
  }
  return { count: count, names: names };
}

/** 克隆成带 g（可选 d）标志的正则；不修改调用方持有的 RegExp 状态。 */
function globalized(regex: RegExp, withIndices: boolean): RegExp {
  let flags: string = "";
  const sourceFlags: string = regex.flags;
  for (let i = 0; i < sourceFlags.length; i++) {
    const flag: string = sourceFlags.charAt(i);
    if (flag !== "g" && flag !== "y" && flag !== "d") flags += flag;
  }
  flags += "g";
  if (withIndices) flags += "d";
  return new RegExp(regex.source, flags);
}

interface IndexedExecArray extends RegExpExecArray {
  indices: Array<number[] | undefined>;
}

/** 等价于 Matcher.find()：零宽匹配后前进一个 code unit。 */
function nextMatch(regex: RegExp, input: string): IndexedExecArray | null {
  const match: RegExpExecArray | null = regex.exec(input);
  if (match === null) return null;
  if (match[0].length === 0 && regex.lastIndex === match.index) {
    regex.lastIndex = match.index + 1;
  }
  return match as IndexedExecArray;
}

function groupStart(match: IndexedExecArray, index: number): number {
  const range: number[] | undefined = match.indices[index];
  return range === undefined ? -1 : range[0];
}

function groupEnd(match: IndexedExecArray, index: number): number {
  const range: number[] | undefined = match.indices[index];
  return range === undefined ? -1 : range[1];
}

/** 与 Java Matcher.appendReplacement 相同的替换串解析（projection 分支使用）。 */
function javaAppendReplacement(match: IndexedExecArray, replacement: string, info: CaptureInfo): string {
  let out: string = "";
  let cursor: number = 0;
  while (cursor < replacement.length) {
    const nextChar: string = replacement.charAt(cursor);
    if (nextChar === "\\") {
      cursor++;
      if (cursor === replacement.length) {
        throw new Error("IllegalArgumentException: character to be escaped is missing");
      }
      out += replacement.charAt(cursor);
      cursor++;
    } else if (nextChar === "$") {
      cursor++;
      if (cursor === replacement.length) {
        throw new Error("IllegalArgumentException: Illegal group reference: group index is missing");
      }
      const startChar: string = replacement.charAt(cursor);
      let refNum: number = -1;
      if (startChar === "{") {
        cursor++;
        let name: string = "";
        let closed: boolean = false;
        while (cursor < replacement.length) {
          const ch: string = replacement.charAt(cursor);
          const code: number = ch.charCodeAt(0);
          const isNameChar: boolean = (code >= 0x30 && code <= 0x39) || (code >= 0x41 && code <= 0x5a) || (code >= 0x61 && code <= 0x7a);
          if (!isNameChar) {
            closed = ch === "}";
            break;
          }
          name += ch;
          cursor++;
        }
        if (name.length === 0) {
          throw new Error("IllegalArgumentException: named capturing group has 0 length name");
        }
        if (!closed) {
          throw new Error("IllegalArgumentException: named capturing group is missing trailing '}'");
        }
        if (name.charCodeAt(0) >= 0x30 && name.charCodeAt(0) <= 0x39) {
          throw new Error("IllegalArgumentException: capturing group name {" + name + "} starts with digit character");
        }
        const named: number | undefined = info.names.get(name);
        if (named === undefined) {
          throw new Error("IllegalArgumentException: No group with name {" + name + "}");
        }
        refNum = named;
        cursor++;
      } else {
        const digit: number = startChar.charCodeAt(0) - 0x30;
        if (digit < 0 || digit > 9) {
          throw new Error("IllegalArgumentException: Illegal group reference");
        }
        refNum = digit;
        cursor++;
        while (cursor < replacement.length) {
          const nextDigit: number = replacement.charCodeAt(cursor) - 0x30;
          if (nextDigit < 0 || nextDigit > 9) break;
          const newRefNum: number = refNum * 10 + nextDigit;
          if (info.count < newRefNum) break;
          refNum = newRefNum;
          cursor++;
        }
      }
      if (refNum < 0 || refNum > info.count) {
        throw new Error("IndexOutOfBoundsException: No group " + refNum);
      }
      const value: string | undefined = match[refNum];
      if (value !== undefined) out += value;
    } else {
      out += nextChar;
      cursor++;
    }
  }
  return out;
}

/** Kotlin String.replace(Regex, replacement) 的替换串解析：未知/越界组安静地变成空串。 */
function kotlinAppendReplacement(match: IndexedExecArray, replacement: string, info: CaptureInfo): string {
  let out: string = "";
  let cursor: number = 0;
  while (cursor < replacement.length) {
    const nextChar: string = replacement.charAt(cursor);
    cursor++;
    if (nextChar === "\\") {
      if (cursor === replacement.length) {
        throw new Error("IllegalArgumentException: character to be escaped is missing");
      }
      out += replacement.charAt(cursor);
      cursor++;
    } else if (nextChar === "$") {
      if (cursor === replacement.length) {
        throw new Error("IllegalArgumentException: Illegal group reference: group index is missing");
      }
      const startChar: string = replacement.charAt(cursor);
      cursor++;
      if (startChar === "{") {
        const nameEnd: number = replacement.indexOf("}", cursor);
        if (nameEnd < 0) {
          throw new Error("IllegalArgumentException: named capturing group is missing trailing '}'");
        }
        const name: string = replacement.substring(cursor, nameEnd);
        cursor = nameEnd + 1;
        const named: number | undefined = info.names.get(name);
        if (named !== undefined && named < match.length) {
          const value: string | undefined = match[named];
          if (value !== undefined) out += value;
        }
      } else {
        const digit: number = startChar.charCodeAt(0) - 0x30;
        if (digit < 0 || digit > 9) {
          throw new Error("IllegalArgumentException: Illegal group reference");
        }
        let groupNumber: number = digit;
        while (cursor < replacement.length) {
          const nextDigit: number = replacement.charCodeAt(cursor) - 0x30;
          if (nextDigit < 0 || nextDigit > 9) break;
          const newGroupNumber: number = groupNumber * 10 + nextDigit;
          if (newGroupNumber > info.count) break;
          groupNumber = newGroupNumber;
          cursor++;
        }
        if (groupNumber < match.length) {
          const value: string | undefined = match[groupNumber];
          if (value !== undefined) out += value;
        }
      }
    } else {
      out += nextChar;
    }
  }
  return out;
}

/** 记录 replacement 的投影片段，逐行对应上游 replaceMapped 的内层 while。 */
function recordReplacementPieces(match: IndexedExecArray, replacement: string, info: CaptureInfo, pieces: TextProjectionPiece[]): void {
  let index: number = 0;
  const matchStart: number = match.index;
  const matchEnd: number = match.index + match[0].length;
  while (index < replacement.length) {
    const ch: string = replacement.charAt(index);
    if (ch === "\\") {
      pieces.push(new TextProjectionPiece(matchStart, matchEnd, 1));
      index += 2;
    } else if (ch === "$") {
      index++;
      let start: number = -1;
      let end: number = -1;
      if (replacement.charAt(index) === "{") {
        const nameEnd: number = replacement.indexOf("}", index + 1);
        const name: string = replacement.substring(index + 1, nameEnd);
        const named: number | undefined = info.names.get(name);
        if (named !== undefined) {
          start = groupStart(match, named);
          end = groupEnd(match, named);
        }
        index = nameEnd + 1;
      } else {
        const digit: number = replacement.charCodeAt(index) - 0x30;
        index++;
        let number: number = digit;
        while (index < replacement.length) {
          const nextDigit: number = replacement.charCodeAt(index) - 0x30;
          if (nextDigit < 0 || nextDigit > 9) break;
          const candidate: number = number * 10 + nextDigit;
          if (candidate > info.count) break;
          number = candidate;
          index++;
        }
        start = groupStart(match, number);
        end = groupEnd(match, number);
      }
      if (start >= 0) pieces.push(new TextProjectionPiece(start, end));
    } else {
      const begin: number = index;
      index++;
      while (index < replacement.length) {
        const next: string = replacement.charAt(index);
        if (next === "$" || next === "\\") break;
        index++;
      }
      pieces.push(new TextProjectionPiece(matchStart, matchEnd, index - begin));
    }
  }
}

/** Kotlin Regex.escape(old) 的等价：让 old 按字面量匹配。 */
function regexEscapeLiteral(value: string): string {
  let out: string = "";
  for (let i = 0; i < value.length; i++) {
    const ch: string = value.charAt(i);
    if (".^$*+?()[]{}|\\".indexOf(ch) >= 0) out += "\\";
    out += ch;
  }
  return out;
}

/** Java Matcher.quoteReplacement。 */
export function quoteReplacement(value: string): string {
  let out: string = "";
  for (let i = 0; i < value.length; i++) {
    const ch: string = value.charAt(i);
    if (ch === "\\" || ch === "$") out += "\\";
    out += ch;
  }
  return out;
}

/** Kotlin String.replace(oldValue, newValue, ignoreCase)（字面量替换）。 */
function literalReplace(input: string, oldValue: string, newValue: string, ignoreCase: boolean): string {
  if (oldValue.length === 0) {
    if (newValue.length === 0) return input;
    let out: string = newValue;
    for (let i = 0; i < input.length; i++) {
      out += input.charAt(i);
      out += newValue;
    }
    return out;
  }
  let out: string = "";
  let start: number = 0;
  let match: number = indexOfIgnoreCase(input, oldValue, start, ignoreCase);
  if (match < 0) return input;
  while (match >= 0) {
    out += input.substring(start, match);
    out += newValue;
    start = match + oldValue.length;
    match = indexOfIgnoreCase(input, oldValue, start, ignoreCase);
  }
  out += input.substring(start);
  return out;
}

/** Kotlin regionMatches(ignoreCase)：对每个 code unit 做同 JVM 的二次大小写比较。 */
function indexOfIgnoreCase(input: string, target: string, startIndex: number, ignoreCase: boolean): number {
  if (!ignoreCase) return input.indexOf(target, startIndex);
  const last: number = input.length - target.length;
  for (let i = startIndex; i <= last; i++) {
    let same: boolean = true;
    for (let j = 0; j < target.length; j++) {
      if (!charEqualsIgnoreCase(input.charCodeAt(i + j), target.charCodeAt(j))) {
        same = false;
        break;
      }
    }
    if (same) return i;
  }
  return -1;
}

function charEqualsIgnoreCase(a: number, b: number): boolean {
  if (a === b) return true;
  const ca: string = String.fromCharCode(a);
  const cb: string = String.fromCharCode(b);
  const ua: string = ca.toUpperCase();
  const ub: string = cb.toUpperCase();
  if (ua === ub) return true;
  return ua.toLowerCase() === ub.toLowerCase();
}

/* ------------------------------------------------------------------------------------------------
 * replaceMapped
 * ---------------------------------------------------------------------------------------------- */

export function replaceMapped(input: string, regex: RegExp, replacement: string, projection: TextProjection | null): string {
  const info: CaptureInfo = captureInfoOf(regex.source);
  if (projection === null) {
    const scanner: RegExp = globalized(regex, false);
    let result: string = "";
    let last: number = 0;
    let match: RegExpExecArray | null;
    while ((match = nextMatch(scanner, input)) !== null) {
      result += input.substring(last, match.index);
      result += kotlinAppendReplacement(match as IndexedExecArray, replacement, info);
      last = match.index + match[0].length;
    }
    result += input.substring(last);
    return result;
  }

  const scanner: RegExp = globalized(regex, true);
  const resultParts: string[] = [];
  const pieces: TextProjectionPiece[] = [];
  let cursor: number = 0;
  let appendPosition: number = 0;
  let match: IndexedExecArray | null;
  while ((match = nextMatch(scanner, input)) !== null) {
    resultParts.push(input.substring(appendPosition, match.index));
    resultParts.push(javaAppendReplacement(match, replacement, info));
    appendPosition = match.index + match[0].length;
    pieces.push(new TextProjectionPiece(cursor, match.index));
    recordReplacementPieces(match, replacement, info, pieces);
    cursor = match.index + match[0].length;
  }
  resultParts.push(input.substring(appendPosition));
  pieces.push(new TextProjectionPiece(cursor, input.length));
  projection.rebuild(pieces);
  return resultParts.join("");
}

export function replaceMappedLiteral(input: string, oldValue: string, replacement: string, projection: TextProjection | null, ignoreCase: boolean = false): string {
  if (projection === null) return literalReplace(input, oldValue, replacement, ignoreCase);
  const pattern: string = regexEscapeLiteral(oldValue);
  const flags: string = ignoreCase ? "i" : "";
  return replaceMapped(input, new RegExp(pattern, flags), quoteReplacement(replacement), projection);
}

/* ------------------------------------------------------------------------------------------------
 * unescapeHtml4Mapped
 * ---------------------------------------------------------------------------------------------- */

class EntityGroup {
  readonly lookup: Map<string, string>;
  readonly shortest: number;
  readonly longest: number;

  constructor(entries: ReadonlyArray<HtmlEntityEntry>) {
    this.lookup = new Map<string, string>();
    let shortest: number = 2147483647;
    let longest: number = 0;
    for (const entry of entries) {
      this.lookup.set(entry.entity, entry.text);
      if (entry.entity.length < shortest) shortest = entry.entity.length;
      if (entry.entity.length > longest) longest = entry.entity.length;
    }
    this.shortest = shortest;
    this.longest = longest;
  }
}

const BASIC_GROUP: EntityGroup = new EntityGroup(BASIC_UNESCAPE);
const ISO_GROUP: EntityGroup = new EntityGroup(ISO8859_1_UNESCAPE);
const HTML40_GROUP: EntityGroup = new EntityGroup(HTML40_EXTENDED_UNESCAPE);
const UNESCAPE_GROUPS: EntityGroup[] = [BASIC_GROUP, ISO_GROUP, HTML40_GROUP];

class Translation {
  readonly consumed: number;
  readonly value: string;

  constructor(consumed: number, value: string) {
    this.consumed = consumed;
    this.value = value;
  }
}

function codePointAt(text: string, index: number): number {
  const first: number = text.charCodeAt(index);
  if (first >= 0xd800 && first <= 0xdbff && index + 1 < text.length) {
    const second: number = text.charCodeAt(index + 1);
    if (second >= 0xdc00 && second <= 0xdfff) {
      return (first - 0xd800) * 0x400 + second - 0xdc00 + 0x10000;
    }
  }
  return first;
}

function charCount(codePoint: number): number {
  return codePoint >= 0x10000 ? 2 : 1;
}

function codePointCount(text: string, start: number, end: number): number {
  let count: number = 0;
  let i: number = start;
  while (i < end) {
    const codePoint: number = codePointAt(text, i);
    i += charCount(codePoint);
    count++;
  }
  return count;
}

function offsetByCodePoints(text: string, index: number, codePoints: number): number {
  let i: number = index;
  for (let n = 0; n < codePoints; n++) {
    i += charCount(codePointAt(text, i));
  }
  return i;
}

function javaParseIntStrict(digits: string, radix: number): number | null {
  if (digits.length === 0) return null;
  let value: number = 0;
  for (let i = 0; i < digits.length; i++) {
    const code: number = digits.charCodeAt(i);
    let digit: number = -1;
    if (code >= 0x30 && code <= 0x39) digit = code - 0x30;
    else if (code >= 0x61 && code <= 0x66) digit = code - 0x61 + 10;
    else if (code >= 0x41 && code <= 0x46) digit = code - 0x41 + 10;
    if (digit < 0 || digit >= radix) return null;
    value = value * radix + digit;
    if (value > 2147483647) return null;
  }
  return value;
}

/** NumericEntityUnescaper（默认 OPTION.semiColonRequired）的单步复刻。 */
function numericEntityTranslation(input: string, index: number): Translation | null {
  const seqLength: number = input.length;
  if (input.charCodeAt(index) !== 0x26 || index + 1 >= seqLength || input.charCodeAt(index + 1) !== 0x23) {
    return null;
  }
  if (index >= seqLength - 2) {
    return null;
  }
  let start: number = index + 2;
  let isHex: boolean = false;
  const first: number = input.charCodeAt(start);
  if (first === 0x78 || first === 0x58) {
    start++;
    isHex = true;
    if (start === seqLength) return null;
  }
  let end: number = start;
  while (end < seqLength) {
    const code: number = input.charCodeAt(end);
    if ((code >= 0x30 && code <= 0x39) || (code >= 0x61 && code <= 0x66) || (code >= 0x41 && code <= 0x46)) end++;
    else break;
  }
  const semiColonFound: boolean = end < seqLength && input.charCodeAt(end) === 0x3b;
  if (!semiColonFound) return null;
  const entityValue: number | null = javaParseIntStrict(input.substring(start, end), isHex ? 16 : 10);
  if (entityValue === null) return null;
  let value: string;
  if (entityValue > 0xffff) {
    if (entityValue > 0x10ffff) {
      throw new Error("IllegalArgumentException: Not a valid Unicode code point: 0x" + entityValue.toString(16));
    }
    value = String.fromCodePoint(entityValue);
  } else {
    value = String.fromCharCode(entityValue & 0xffff);
  }
  return new Translation(2 + end - start + (isHex ? 1 : 0) + 1, value);
}

/** UNESCAPE_HTML4.translate(input, index, out) 的返回值语义（consumed == 0 表示不消费）。 */
function translateEntity(input: string, index: number): Translation | null {
  for (const group of UNESCAPE_GROUPS) {
    const remaining: number = input.length - index;
    const longest: number = Math.min(group.longest, remaining);
    for (let length = longest; length >= group.shortest; length--) {
      const candidate: string = input.substring(index, index + length);
      const value: string | undefined = group.lookup.get(candidate);
      if (value !== undefined) {
        return new Translation(codePointCount(candidate, 0, candidate.length), value);
      }
    }
  }
  return numericEntityTranslation(input, index);
}

export function unescapeHtml4(input: string): string {
  let result: string = "";
  let index: number = 0;
  while (index < input.length) {
    const translation: Translation | null = translateEntity(input, index);
    if (translation === null) {
      const end: number = index + charCount(codePointAt(input, index));
      result += input.substring(index, end);
      index = end;
    } else {
      result += translation.value;
      index = offsetByCodePoints(input, index, translation.consumed);
    }
  }
  return result;
}

export function unescapeHtml4Mapped(input: string, projection: TextProjection | null): string {
  if (projection === null) return unescapeHtml4(input);
  let result: string = "";
  const edits: TextProjectionEdit[] = [];
  let index: number = 0;
  while (index < input.length) {
    const before: number = result.length;
    const translation: Translation | null = translateEntity(input, index);
    if (translation === null) {
      const end: number = index + charCount(codePointAt(input, index));
      result += input.substring(index, end);
      index = end;
    } else {
      result += translation.value;
      const end: number = offsetByCodePoints(input, index, translation.consumed);
      edits.push(new TextProjectionEdit(index, end, result.length - before));
      index = end;
    }
  }
  projection.replaceEdits(edits);
  return result;
}
