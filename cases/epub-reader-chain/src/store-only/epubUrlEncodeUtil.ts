// 转写自 modules/book/src/main/java/me/ag2s/epublib/util/URLEncodeUtil.java（118 行全量）
// 逐项对应：static 初始化的 dontNeedEncoding BitSet + caseDiff + encode(String, Charset) + encode(String)。
// Charsets.UTF_8 语义 = 标准 UTF-8（kotlin.text.Charsets 是 JVM 单例别名，本切片输入域内逐位等价）。

/** Java IllegalArgumentException（charset 为 null 用；本切片场景不触达，防御性保留）。 */
export class IllegalArgumentException extends Error {
  public constructor(message: string) {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

/** java.util.BitSet 的 256 位子集（本工具只用 get/set 语义）。 */
class BitSet256 {
  private readonly bits: boolean[] = new Array<boolean>(256).fill(false);

  public set(index: number): void {
    this.bits[index] = true;
  }

  public get(index: number): boolean {
    return this.bits[index];
  }
}

// 上游 static 初始化：a-z / A-Z / 0-9 + mark "-_.!~*'()" + reversed ";/?:@&=+$,#"
const dontNeedEncoding: BitSet256 = new BitSet256();
for (let i: number = 0x61; i <= 0x7a; i++) {
  dontNeedEncoding.set(i);
}
for (let i: number = 0x41; i <= 0x5a; i++) {
  dontNeedEncoding.set(i);
}
for (let i: number = 0x30; i <= 0x39; i++) {
  dontNeedEncoding.set(i);
}
const mark: string = "-_.!~*'()";
for (let i: number = 0; i < mark.length; i++) {
  dontNeedEncoding.set(mark.charCodeAt(i));
}
const reversed: string = ";/?:@&=+$,#";
for (let i: number = 0; i < reversed.length; i++) {
  dontNeedEncoding.set(reversed.charCodeAt(i));
}

const CASE_DIFF: number = 0x61 - 0x41;

/** Character.forDigit(d, 16) 的小写映射（0-9a-f），越界返回 NaN 语义由调用方约束。 */
function forDigit(digit: number): string {
  return "0123456789abcdef".charAt(digit);
}

/** UTF-8 编码（与 java String.getBytes(UTF_8) 逐位等价；含代理对成组码元遍历）。 */
export function utf8Bytes(s: string): number[] {
  const out: number[] = [];
  for (let i: number = 0; i < s.length; i++) {
    let code: number = s.charCodeAt(i);
    if (code < 0x80) {
      out.push(code);
    } else if (code < 0x800) {
      out.push(0xc0 | (0x1f & (code >> 6)));
      out.push(0x80 | (0x3f & code));
    } else if (code >= 0xd800 && code <= 0xdbff) {
      const lo: number = i + 1 < s.length ? s.charCodeAt(i + 1) : 0;
      const cp: number = (lo >= 0xdc00 && lo <= 0xdfff)
        ? 0x10000 + ((code - 0xd800) << 10) + (lo - 0xdc00)
        : code;
      if (lo >= 0xdc00 && lo <= 0xdfff) {
        i += 1;
      }
      out.push(0xf0 | (0x7 & (cp >> 18)));
      out.push(0x80 | (0x3f & (cp >> 12)));
      out.push(0x80 | (0x3f & (cp >> 6)));
      out.push(0x80 | (0x3f & cp));
    } else {
      out.push(0xe0 | (0xf & (code >> 12)));
      out.push(0x80 | (0x3f & (code >> 6)));
      out.push(0x80 | (0x3f & code));
    }
  }
  return out;
}

/**
 * 上游 encode(String s, Charset charset)：
 * dontNeedEncoding 命中逐字符透传；否则把「连续待转段」（代理对成组）按 charset 编码后
 * 逐字节输出 %XX（十六进制大写：forDigit 小写字母按 caseDiff 升大写）。
 * needToChange=false 时返回**原字符串引用**（TS 侧 === 同值）。
 */
export function encode(s: string, charset?: string): string {
  if (charset !== undefined && charset !== "UTF-8") {
    throw new IllegalArgumentException("unsupported charset: " + charset);
  }
  let needToChange: boolean = false;
  let out: string = "";
  let pending: string = "";
  let i: number = 0;
  while (i < s.length) {
    const c: number = s.charCodeAt(i);
    if (dontNeedEncoding.get(c)) {
      out += String.fromCharCode(c);
      i += 1;
      continue;
    }
    do {
      pending += s.charAt(i);
      // 高代理 + 低代理成组（与上游 charArrayWriter 写入两次的语义一致）。
      if (c >= 0xd800 && c <= 0xdbff) {
        if (i + 1 < s.length) {
          const d: number = s.charCodeAt(i + 1);
          if (d >= 0xdc00 && d <= 0xdfff) {
            pending += s.charAt(i + 1);
            i += 1;
          }
        }
      }
      i += 1;
    } while (i < s.length && !dontNeedEncoding.get(s.charCodeAt(i)));
    const bytes: number[] = utf8Bytes(pending);
    for (let j: number = 0; j < bytes.length; j++) {
      out += "%";
      let hi: string = forDigit((bytes[j] >> 4) & 0xf);
      if (hi >= "a" && hi <= "z") {
        hi = String.fromCharCode(hi.charCodeAt(0) - CASE_DIFF);
      }
      out += hi;
      let lo: string = forDigit(bytes[j] & 0xf);
      if (lo >= "a" && lo <= "z") {
        lo = String.fromCharCode(lo.charCodeAt(0) - CASE_DIFF);
      }
      out += lo;
    }
    pending = "";
    needToChange = true;
  }
  return needToChange ? out : s;
}

/** 上游 encode(String)：默认 Charsets.UTF_8。 */
export function encodeDefault(s: string): string {
  return encode(s);
}
