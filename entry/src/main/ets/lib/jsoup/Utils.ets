// Kotlin 标准库 / android.text.TextUtils / epublib StringUtil 在 TS 侧的最小等价物。
//
// 语义目标（逐个对齐）：
//   TextUtils.isEmpty        -> null 或 length==0
//   String.substringAfter   -> 缺省分隔符时返回原串（Kotlin 的 missingDelimiterValue = this）
//   String.substringBeforeLast -> 缺省分隔符时返回原串
//   StringUtil.isBlank      -> 全部字符都满足 Character.isWhitespace 才算空白
//   String(bytes, charset)  -> UTF-8 解码（mCharset 恒为 UTF-8；见 README 边界）
//   Kotlin !!               -> must()：null 时抛错（上游此处是 NPE）

export class TextUtils {
  static isEmpty(value: string | null): boolean {
    return value === null || value.length === 0;
  }
}

export class Strings {
  static substringAfter(text: string, delimiter: string): string {
    const at: number = text.indexOf(delimiter);
    if (at < 0) {
      return text;
    }
    return text.substring(at + delimiter.length);
  }

  static substringBeforeLast(text: string, delimiter: string): string {
    const at: number = text.lastIndexOf(delimiter);
    if (at < 0) {
      return text;
    }
    return text.substring(0, at);
  }

  static substringBefore(text: string, delimiter: string): string {
    const at: number = text.indexOf(delimiter);
    if (at < 0) {
      return text;
    }
    return text.substring(0, at);
  }

  /** Java Character.isWhitespace 的常用子集（不含 NBSP/U+2007/U+202F，含 U+3000、U+2000..U+200A、U+205F）。 */
  static isJavaWhitespace(code: number): boolean {
    if (code === 0x20 || (code >= 0x09 && code <= 0x0d) || (code >= 0x1c && code <= 0x1f)) {
      return true;
    }
    if (code === 0xa0 || code === 0x2007 || code === 0x202f) {
      return false;
    }
    if (code === 0x1680 || (code >= 0x2000 && code <= 0x200a) || code === 0x2028 || code === 0x2029) {
      return true;
    }
    return code === 0x205f || code === 0x3000;
  }

  static isBlank(text: string | null): boolean {
    if (text === null || text.length === 0) {
      return true;
    }
    for (let i = 0; i < text.length; i++) {
      if (!Strings.isJavaWhitespace(text.charCodeAt(i))) {
        return false;
      }
    }
    return true;
  }

  static isNotBlank(text: string | null): boolean {
    return !Strings.isBlank(text);
  }

  /** Character.isSpaceChar：Zs/Zl/Zp（含 NBSP、U+2007、U+202F、U+3000）。 */
  static isSpaceChar(code: number): boolean {
    if (code === 0x20 || code === 0xa0 || code === 0x1680 || (code >= 0x2000 && code <= 0x200a)) {
      return true;
    }
    return code === 0x2028 || code === 0x2029 || code === 0x202f || code === 0x205f || code === 0x3000;
  }

  /** Kotlin Char.isWhitespace()：Character.isWhitespace || Character.isSpaceChar。 */
  static isKotlinWhitespace(code: number): boolean {
    return Strings.isJavaWhitespace(code) || Strings.isSpaceChar(code);
  }

  /** Kotlin String.isNotBlank()（与 Java StringUtil.isNotBlank 的差别在 NBSP 一类字符）。 */
  static isKotlinNotBlank(text: string | null): boolean {
    if (text === null || text.length === 0) {
      return false;
    }
    for (let i: number = 0; i < text.length; i++) {
      if (Strings.isKotlinWhitespace(text.charCodeAt(i))) {
        continue;
      }
      return true;
    }
    return false;
  }
}

export class Charsets {
  /** 平台边界：mCharset 恒为 UTF-8，这里只实现 UTF-8（畸形字节按 U+FFFD 替换，见 README）。 */
  static decode(bytes: Uint8Array, charsetName: string): string {
    return Charsets.decodeUtf8(bytes);
  }

  static decodeUtf8(bytes: Uint8Array): string {
    let out: string = "";
    let i: number = 0;
    const n: number = bytes.length;
    while (i < n) {
      const b0: number = bytes[i];
      if (b0 < 0x80) {
        out += String.fromCharCode(b0);
        i++;
        continue;
      }
      let need: number = 0;
      let code: number = 0;
      if (b0 >= 0xc2 && b0 <= 0xdf) {
        need = 1;
        code = b0 & 0x1f;
      } else if (b0 >= 0xe0 && b0 <= 0xef) {
        need = 2;
        code = b0 & 0x0f;
      } else if (b0 >= 0xf0 && b0 <= 0xf4) {
        need = 3;
        code = b0 & 0x07;
      } else {
        out += String.fromCharCode(0xfffd);
        i++;
        continue;
      }
      let j: number = i + 1;
      let ok: boolean = true;
      for (let k: number = 0; k < need; k++) {
        if (j >= n) {
          ok = false;
          break;
        }
        const b: number = bytes[j];
        if ((b & 0xc0) !== 0x80) {
          ok = false;
          break;
        }
        code = (code << 6) | (b & 0x3f);
        j++;
      }
      const overlong: boolean =
        (need === 2 && code < 0x800) || (need === 3 && code < 0x10000);
      if (!ok || overlong || code > 0x10ffff || (code >= 0xd800 && code <= 0xdfff)) {
        out += String.fromCharCode(0xfffd);
        i = j > i + 1 ? j : i + 1;
        continue;
      }
      out += String.fromCodePoint(code);
      i = j;
    }
    return out;
  }
}

/** 上游的 Kotlin !!（平台类型 null 断言）：null 时抛错，避免静默继续。 */
export function must<T>(value: T | null, where: string): T {
  if (value === null) {
    throw new Error("NullPointerException: " + where);
  }
  return value;
}
