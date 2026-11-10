import { util } from '@kit.ArkTS';

// ArkTS 版 CharsetCodec：与 ts/Charsets.ts 同 API，只把解码器换成 util.TextDecoder。
//
// 平台边界：
//   - util.TextDecoder.create(name, { ignoreBOM: true })：ignoreBOM=true 表示保留 U+FEFF，
//     与 JVM String(bytes, charset) 一致（默认 false 会把文件头 BOM 吃掉）。
//   - 非法编码名：JVM 抛 UnsupportedCharsetException，这里抛 RangeError。
//   - GB* 编码长度同样用反推表（ArkTS 的 util.TextEncoder 只支持 utf-8，没有 GBK 编码器）。

export class CharsetCodec {
  readonly name: string;
  private readonly decoder: util.TextDecoder;
  private gbkTable: Map<string, number> | null = null;

  constructor(name: string, decoder: util.TextDecoder) {
    this.name = name;
    this.decoder = decoder;
  }

  /** Java String(byte[], charset)：非法/截断序列替换为 U+FFFD（与 JVM REPLACE 行为一致）。 */
  decode(bytes: Uint8Array, offset: number = 0, length: number = bytes.length - offset): string {
    return this.decoder.decodeToString(bytes.subarray(offset, offset + length));
  }

  /** Java String.toByteArray(charset).size */
  byteLength(s: string): number {
    const upper = this.name.toUpperCase();
    if (upper.indexOf("UTF-8") >= 0) {
      return utf8ByteLength(s);
    }
    if (upper.startsWith("GB")) {
      return this.gbkByteLength(s);
    }
    if (upper.indexOf("UTF-16") >= 0) {
      return s.length * 2;
    }
    return s.length;
  }

  private gbkByteLength(s: string): number {
    const table: Map<string, number> = this.ensureGbkTable();
    let n: number = 0;
    for (let i = 0; i < s.length; i++) {
      if (s.charCodeAt(i) < 0x80) {
        n += 1;
        continue;
      }
      n += table.has(s.charAt(i)) ? 2 : 1;
    }
    return n;
  }

  private ensureGbkTable(): Map<string, number> {
    if (this.gbkTable !== null) {
      return this.gbkTable;
    }
    const table: Map<string, number> = new Map<string, number>();
    const probe: Uint8Array = new Uint8Array(2);
    for (let lead = 0x81; lead <= 0xfe; lead++) {
      for (let trail = 0x40; trail <= 0xfe; trail++) {
        if (trail === 0x7f) {
          continue;
        }
        probe[0] = lead;
        probe[1] = trail;
        const decoded: string = this.decoder.decodeToString(probe);
        if (decoded.length === 1 && decoded.charCodeAt(0) !== 0xfffd && !table.has(decoded)) {
          table.set(decoded, 2);
        }
      }
    }
    this.gbkTable = table;
    return table;
  }
}

/** UTF-8 字节长度：JVM 对孤立代理项写 '?'（1 字节），不写 U+FFFD（3 字节）。 */
export function utf8ByteLength(s: string): number {
  let n: number = 0;
  for (let i = 0; i < s.length; i++) {
    const c: number = s.charCodeAt(i);
    if (c < 0x80) {
      n += 1;
    } else if (c < 0x800) {
      n += 2;
    } else if (c >= 0xd800 && c <= 0xdbff) {
      const d: number = i + 1 < s.length ? s.charCodeAt(i + 1) : 0;
      if (d >= 0xdc00 && d <= 0xdfff) {
        n += 4;
        i++;
      } else {
        n += 1;
      }
    } else if (c >= 0xdc00 && c <= 0xdfff) {
      n += 1;
    } else {
      n += 3;
    }
  }
  return n;
}

/** UTF-8 编码：孤立代理项写成 '?'（与 JVM String.toByteArray(UTF_8) 一致）。 */
export function utf8Encode(s: string): Uint8Array {
  const out: number[] = [];
  for (let i = 0; i < s.length; i++) {
    const c: number = s.charCodeAt(i);
    if (c < 0x80) {
      out.push(c);
      continue;
    }
    if (c < 0x800) {
      out.push(0xc0 | (c >> 6), 0x80 | (c & 0x3f));
      continue;
    }
    if (c >= 0xd800 && c <= 0xdbff) {
      const d: number = i + 1 < s.length ? s.charCodeAt(i + 1) : 0;
      if (d >= 0xdc00 && d <= 0xdfff) {
        const cp: number = 0x10000 + ((c - 0xd800) << 10) + (d - 0xdc00);
        out.push(0xf0 | (cp >> 18), 0x80 | ((cp >> 12) & 0x3f), 0x80 | ((cp >> 6) & 0x3f), 0x80 | (cp & 0x3f));
        i++;
        continue;
      }
      out.push(0x3f);
      continue;
    }
    if (c >= 0xdc00 && c <= 0xdfff) {
      out.push(0x3f);
      continue;
    }
    out.push(0xe0 | (c >> 12), 0x80 | ((c >> 6) & 0x3f), 0x80 | (c & 0x3f));
  }
  return new Uint8Array(out);
}

/** Java Charset.forName(name) 的等价物。 */
export function forName(name: string): CharsetCodec {
  const canonical: string = name.toUpperCase();
  const options: util.TextDecoderOptions = { ignoreBOM: true };
  const decoder: util.TextDecoder = util.TextDecoder.create(canonical.toLowerCase(), options);
  return new CharsetCodec(canonical, decoder);
}
