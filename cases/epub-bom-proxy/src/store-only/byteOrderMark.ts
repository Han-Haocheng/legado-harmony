// 转写自 modules/book/src/main/java/me/ag2s/epublib/util/commons/io/ByteOrderMark.java
// 闭包 1 文件 / effectiveIncludeLoc=203 / coupledLoc=0 / manualExtractions=0，
// unresolved 仅 1 个 kind=external 的 java.util.Locale（scene 5 的 toUpperCase(Locale.ROOT)）。
// 逐项对应：5 个 BOM 常量 + UTF_BOM + 构造校验 + getCharsetName/length/get/getBytes + equals + toString。

/** Java IllegalArgumentException（构造校验用）。 */
export class IllegalArgumentException extends Error {
  public constructor(message: string) {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

/** Java ArrayIndexOutOfBoundsException（get(pos) 越界用；message 不入 golden）。 */
export class ArrayIndexOutOfBoundsException extends Error {
  public constructor() {
    super("index out of bounds");
    this.name = "ArrayIndexOutOfBoundsException";
  }
}

/** Java (byte) 转换：int 取低 8 位后按有符号解释。 */
export function signedByte(value: number): number {
  return (value << 24) >> 24;
}

/** Java Integer.toHexString(v).toUpperCase(Locale.ROOT)：无前导零、无 0x 前缀；掩码由调用方决定。 */
export function hexUpper(value: number): string {
  return (value >>> 0).toString(16).toUpperCase();
}

export class ByteOrderMark {
  public readonly charsetName: string;
  public readonly bytes: number[];

  /**
   * 逐行对应上游构造器：
   * 1) charsetName == null || charsetName.isEmpty() -> IllegalArgumentException("No charsetName specified")
   * 2) bytes == null || bytes.length == 0        -> IllegalArgumentException("No bytes specified")
   * 3) this.bytes = copyOf(bytes)（上游 System.arraycopy，语义是拷贝一份）
   */
  public constructor(charsetName: string | null, bytes: number[] | null) {
    if (charsetName === null || charsetName.length === 0) {
      throw new IllegalArgumentException("No charsetName specified");
    }
    if (bytes === null || bytes.length === 0) {
      throw new IllegalArgumentException("No bytes specified");
    }
    this.charsetName = charsetName;
    const copy: number[] = [];
    for (let i: number = 0; i < bytes.length; i++) {
      copy.push(bytes[i]);
    }
    this.bytes = copy;
  }

  public getCharsetName(): string {
    return this.charsetName;
  }

  public length(): number {
    return this.bytes.length;
  }

  /** 上游是 bytes[pos] 直接下标访问，越界由 JVM 抛 ArrayIndexOutOfBoundsException。 */
  public get(pos: number): number {
    if (pos < 0 || pos >= this.bytes.length) {
      throw new ArrayIndexOutOfBoundsException();
    }
    return this.bytes[pos];
  }

  /** 上游 new byte[length] + 逐项 (byte) bytes[i]：返回拷贝，且是掩码后的有符号字节。 */
  public getBytes(): number[] {
    const copy: number[] = [];
    for (let i: number = 0; i < this.bytes.length; i++) {
      copy.push(signedByte(this.bytes[i]));
    }
    return copy;
  }

  /**
   * 逐行对应上游 equals(Object)：
   * !(obj instanceof ByteOrderMark) -> false；长度不等 -> false；逐字节比较（不比较 charsetName）。
   */
  public equals(other: ByteOrderMark | string | number | null): boolean {
    if (!(other instanceof ByteOrderMark)) {
      return false;
    }
    if (this.bytes.length !== other.length()) {
      return false;
    }
    for (let i: number = 0; i < this.bytes.length; i++) {
      if (this.bytes[i] !== other.get(i)) {
        return false;
      }
    }
    return true;
  }

  /**
   * 逐行对应上游 toString()：getClass().getSimpleName() + "[" + charsetName + ": " +
   * join(",", "0x" + hexUpper(0xFF & b)) + "]"。
   * 上游用 getClass().getSimpleName()，本例没有子类，等价于常量 "ByteOrderMark"（见 README 偏差登记）。
   */
  public toString(): string {
    let builder: string = "ByteOrderMark";
    builder += "[";
    builder += this.charsetName;
    builder += ": ";
    for (let i: number = 0; i < this.bytes.length; i++) {
      if (i > 0) {
        builder += ",";
      }
      builder += "0x";
      builder += hexUpper(0xff & this.bytes[i]);
    }
    builder += "]";
    return builder;
  }
}

/** UTF-8 BOM */
export const UTF_8: ByteOrderMark = new ByteOrderMark("UTF-8", [0xef, 0xbb, 0xbf]);
/** UTF-16BE BOM (Big-Endian) */
export const UTF_16BE: ByteOrderMark = new ByteOrderMark("UTF-16BE", [0xfe, 0xff]);
/** UTF-16LE BOM (Little-Endian) */
export const UTF_16LE: ByteOrderMark = new ByteOrderMark("UTF-16LE", [0xff, 0xfe]);
/** UTF-32BE BOM (Big-Endian) */
export const UTF_32BE: ByteOrderMark = new ByteOrderMark("UTF-32BE", [0x00, 0x00, 0xfe, 0xff]);
/** UTF-32LE BOM (Little-Endian) */
export const UTF_32LE: ByteOrderMark = new ByteOrderMark("UTF-32LE", [0xff, 0xfe, 0x00, 0x00]);

/** Unicode BOM 字符 U+FEFF（上游是 char 常量，JS 侧用码点表示）。 */
export const UTF_BOM: number = 0xfeff;

/** s9 用：a 的字节序列是否为 b 的前缀（BOM 探测的真实歧义面）。 */
export function bomPrefixOf(a: ByteOrderMark, b: ByteOrderMark): boolean {
  if (a.length() > b.length()) {
    return false;
  }
  for (let i: number = 0; i < a.length(); i++) {
    if (a.get(i) !== b.get(i)) {
      return false;
    }
  }
  return true;
}
