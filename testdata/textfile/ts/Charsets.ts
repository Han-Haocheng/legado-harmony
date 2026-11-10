// Java java.nio.charset.Charset 的可移植等价物。
//
// 平台边界（唯一的平台依赖）：
//   - 解码委托给 TextDecoder（Node 全局 / ArkTS util.TextDecoder.create）
//   - 编码长度按编码族手写：UTF-8 逐码点、GB* 用反推表、UTF-16 每单元 2 字节、其余 1 字节
//
// 为什么需要「编码」：TextFile.analyze(pattern) 里 chapterLength = chapterContent.toByteArray(charset).size，
// 而 Node / ArkTS 都只有 GBK 解码器、没有编码器；这里用解码器枚举全部 2 字节序列反推 char → bytes。
//
// 与 JVM 的已知差异（都不在本 case 语料里触发，见 README）：
//   - WHATWG 的 gbk 解码器等价 GB18030 解码器，JVM GBK(CP936) 在 0x80 等少数码点不同。
//   - 不可映射字符：JVM 编码为 '?'（1 字节），这里同样按 1 字节计。
//   - 非法编码名：JVM 抛 UnsupportedCharsetException，这里抛 RangeError。

export class CharsetCodec {
  readonly name: string;
  private readonly decoder: TextDecoder;
  private gbkTable: Map<string, number> | null = null;

  constructor(name: string, decoder: TextDecoder) {
    this.name = name;
    this.decoder = decoder;
  }

  /** Java String(byte[], charset)：非法/截断序列替换为 U+FFFD（与 JVM REPLACE 行为一致）。 */
  decode(bytes: Uint8Array, offset: number = 0, length: number = bytes.length - offset): string {
    return this.decoder.decode(bytes.subarray(offset, offset + length));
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
    const table = this.ensureGbkTable();
    let n = 0;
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
    const probe = new Uint8Array(2);
    for (let lead = 0x81; lead <= 0xfe; lead++) {
      for (let trail = 0x40; trail <= 0xfe; trail++) {
        if (trail === 0x7f) {
          continue;
        }
        probe[0] = lead;
        probe[1] = trail;
        const decoded = this.decoder.decode(probe);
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
  let n = 0;
  for (let i = 0; i < s.length; i++) {
    const c = s.charCodeAt(i);
    if (c < 0x80) {
      n += 1;
    } else if (c < 0x800) {
      n += 2;
    } else if (c >= 0xd800 && c <= 0xdbff) {
      const d = i + 1 < s.length ? s.charCodeAt(i + 1) : 0;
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
    let c = s.charCodeAt(i);
    if (c < 0x80) {
      out.push(c);
      continue;
    }
    if (c < 0x800) {
      out.push(0xc0 | (c >> 6), 0x80 | (c & 0x3f));
      continue;
    }
    if (c >= 0xd800 && c <= 0xdbff) {
      const d = i + 1 < s.length ? s.charCodeAt(i + 1) : 0;
      if (d >= 0xdc00 && d <= 0xdfff) {
        const cp = 0x10000 + ((c - 0xd800) << 10) + (d - 0xdc00);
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
  const canonical = name.toUpperCase();
  const decoder = new TextDecoder(canonical.toLowerCase(), { ignoreBOM: true });
  return new CharsetCodec(canonical, decoder);
}
