// 转写自 modules/book/src/main/java/me/ag2s/epublib/util/StringUtil.java（纯 java.*，无可转注释）
// 逐行对应：collapsePathDots / isNotBlank / isBlank / isEmpty / endsWithIgnoreCase /
// startsWithIgnoreCase / defaultIfNull(x2) / equals / toString / hashCode /
// substringBefore / substringBeforeLast / substringAfterLast / substringAfter / formatHtml

/** Java String.split(sep) 的 limit=0 语义：无匹配时返回单元素数组，否则去掉尾部空串。 */
export function javaSplit(text: string, sep: string): string[] {
  const parts: string[] = text.split(sep);
  if (parts.length === 1) {
    return parts;
  }
  let end: number = parts.length;
  while (end > 0 && parts[end - 1] === "") {
    end -= 1;
  }
  return parts.slice(0, end);
}

/** Java String.split("\\r?\\n")：按行切分，尾部空串按 limit=0 丢弃。 */
export function javaSplitLines(text: string): string[] {
  const parts: string[] = text.split(/\r?\n/);
  if (parts.length === 1) {
    return parts;
  }
  let end: number = parts.length;
  while (end > 0 && parts[end - 1] === "") {
    end -= 1;
  }
  return parts.slice(0, end);
}

/**
 * Character.isWhitespace(char)：\t \n \u000B \f \r、\u001C-\u001F、以及
 * Zs/Zl/Zp 类别，但排除 \u00A0 \u2007 \u202F。
 */
export function isJavaWhitespace(ch: string): boolean {
  const code: number = ch.charCodeAt(0);
  if (code === 0x09 || code === 0x0a || code === 0x0b || code === 0x0c || code === 0x0d) {
    return true;
  }
  if (code >= 0x1c && code <= 0x1f) {
    return true;
  }
  if (code === 0x00a0 || code === 0x2007 || code === 0x202f) {
    return false;
  }
  return /[\p{Zs}\p{Zl}\p{Zp}]/u.test(ch);
}

/** Java String.hashCode()：32 位有符号累加，char 按 UTF-16 码元。 */
export function javaStringHashCode(text: string): number {
  let h: number = 0;
  for (let i: number = 0; i < text.length; i++) {
    h = (Math.imul(31, h) + text.charCodeAt(i)) | 0;
  }
  return h;
}

/** 结果可读化：null 记 <null>，与 harness 的 repr 一致。 */
export function reprOf(value: string | null): string {
  return value === null ? "<null>" : value;
}

export function isEmpty(text: string | null): boolean {
  return text === null || text.length === 0;
}

export function isBlank(text: string | null): boolean {
  if (isEmpty(text)) {
    return true;
  }
  const value: string = text === null ? "" : text;
  for (let i: number = 0; i < value.length; i++) {
    if (!isJavaWhitespace(value.charAt(i))) {
      return false;
    }
  }
  return true;
}

export function isNotBlank(text: string | null): boolean {
  return !isBlank(text);
}

export function collapsePathDots(path: string): string {
  const parts: string[] = javaSplit(path, "/");
  let i: number = 0;
  while (i < parts.length - 1) {
    const currentDir: string = parts[i];
    if (currentDir.length === 0 || currentDir === ".") {
      parts.splice(i, 1);
      i -= 1;
    } else if (currentDir === "..") {
      if (i - 1 < 0) {
        throw new Error("java.lang.IndexOutOfBoundsException: remove(-1)");
      }
      parts.splice(i - 1, 1);
      parts.splice(i - 1, 1);
      i -= 2;
    }
    i += 1;
  }
  let result: string = path.startsWith("/") ? "/" : "";
  for (let k: number = 0; k < parts.length; k++) {
    result += parts[k];
    if (k < parts.length - 1) {
      result += "/";
    }
  }
  return result;
}

export function endsWithIgnoreCase(source: string | null, suffix: string | null): boolean {
  if (isEmpty(suffix)) {
    return true;
  }
  if (isEmpty(source)) {
    return false;
  }
  const src: string = source === null ? "" : source;
  const suf: string = suffix === null ? "" : suffix;
  if (suf.length > src.length) {
    return false;
  }
  return src.slice(src.length - suf.length).toLowerCase().endsWith(suf.toLowerCase());
}

export function startsWithIgnoreCase(source: string | null, prefix: string | null): boolean {
  if (isEmpty(prefix)) {
    return true;
  }
  if (isEmpty(source)) {
    return false;
  }
  const src: string = source === null ? "" : source;
  const pre: string = prefix === null ? "" : prefix;
  if (pre.length > src.length) {
    return false;
  }
  return src.slice(0, pre.length).toLowerCase().startsWith(pre.toLowerCase());
}

export function defaultIfNull(text: string | null): string {
  return defaultIfNullValue(text, "");
}

export function defaultIfNullValue(text: string | null, defaultValue: string | null): string | null {
  if (text === null) {
    return defaultValue;
  }
  return text;
}

export function stringEquals(text1: string | null, text2: string | null): boolean {
  if (text1 === null) {
    return text2 === null;
  }
  return text1 === text2;
}

/** toString(Object... keyValues)：两两输出 [k: 'v', k2: <null>]，奇数尾项值视为 null。 */
export function toStringPairs(keyValues: ReadonlyArray<string | number | null>): string {
  let result: string = "[";
  for (let i: number = 0; i < keyValues.length; i += 2) {
    if (i > 0) {
      result += ", ";
    }
    result += String(keyValues[i]);
    result += ": ";
    let value: string | number | null = null;
    if (i + 1 < keyValues.length) {
      value = keyValues[i + 1];
    }
    if (value === null) {
      result += "<null>";
    } else {
      result += "'";
      result += String(value);
      result += "'";
    }
  }
  result += "]";
  return result;
}

export function hashCodeValues(values: ReadonlyArray<string | null>): number {
  let result: number = 31;
  for (let i: number = 0; i < values.length; i++) {
    const value: string | null = values[i];
    const text: string = value === null ? "null" : value;
    result = (result ^ javaStringHashCode(text)) | 0;
  }
  return result;
}

export function substringBefore(text: string | null, separator: string): string | null {
  if (isEmpty(text)) {
    return text;
  }
  const value: string = text === null ? "" : text;
  const sepPos: number = value.indexOf(separator);
  if (sepPos < 0) {
    return value;
  }
  return value.substring(0, sepPos);
}

export function substringBeforeLast(text: string | null, separator: string): string | null {
  if (isEmpty(text)) {
    return text;
  }
  const value: string = text === null ? "" : text;
  const cPos: number = value.lastIndexOf(separator);
  if (cPos < 0) {
    return value;
  }
  return value.substring(0, cPos);
}

export function substringAfterLast(text: string | null, separator: string): string | null {
  if (isEmpty(text)) {
    return text;
  }
  const value: string = text === null ? "" : text;
  const cPos: number = value.lastIndexOf(separator);
  if (cPos < 0) {
    return "";
  }
  return value.substring(cPos + 1);
}

export function substringAfter(text: string | null, c: string): string | null {
  if (isEmpty(text)) {
    return text;
  }
  const value: string = text === null ? "" : text;
  const cPos: number = value.indexOf(c);
  if (cPos < 0) {
    return "";
  }
  return value.substring(cPos + 1);
}

// Java 的 \s 只含 ASCII 空白（[ \t\n\u000B\f\r]），JS 的 \s 还含 Unicode 空白，
// 故显式展开为字符类以保持语义一致（PIPELINE 硬性规则 6 允许的展开）。
const JAVA_SPACE: string = "[ \\t\\n\\u000B\\f\\r]";
const TRIM_RE: RegExp = new RegExp("^" + JAVA_SPACE + "+|" + JAVA_SPACE + "+$", "g");
const IMG_RE: RegExp = new RegExp("^<img" + JAVA_SPACE + "([^>]+)\/?>$", "i");
const IMG_FULL_RE: RegExp = new RegExp("^<img" + JAVA_SPACE + "([^>]+)\/?>$", "i");
const IMG_REPLACEMENT: string = "<div class=\"duokan-image-single\"><img class=\"picture-80\" $1/></div>";

export function formatHtml(text: string): string {
  let body: string = "";
  const lines: string[] = javaSplitLines(text);
  for (let i: number = 0; i < lines.length; i++) {
    const s: string = lines[i].replace(TRIM_RE, "");
    if (s.length > 0) {
      if (IMG_RE.test(s)) {
        body += s.replace(IMG_FULL_RE, IMG_REPLACEMENT);
      } else {
        body += "<p>" + s + "</p>";
      }
    }
  }
  return body;
}
