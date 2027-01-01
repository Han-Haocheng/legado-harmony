// 转写自 modules/book/src/main/java/me/ag2s/epublib/util/commons/io/BOMInputStream.java
//      + util/commons/io/ProxyInputStream.java（pin 2e2c63c3a7d2，闭包新增 2 文件 / 635 行）。
// 依赖：ByteOrderMark（byteOrderMark.ts）、IOUtil/IOConsumer（ioUtil.ts）；
// 平台替身：android.os.Build 的 VERSION.SDK_INT / VERSION_CODES.N 由 Build 类承载（默认 24）。

import type { IOException, InputStream } from "./javaIo.ts";
import { IllegalArgumentException, toSignedByte } from "./javaIo.ts";
import { ByteOrderMark, UTF_8 } from "./byteOrderMark.ts";
import type { IOConsumer } from "./ioUtil.ts";
import { IOUtil, newIOConsumer } from "./ioUtil.ts";

/**
 * 平台替身（android.os.Build）：上游仅读 VERSION.SDK_INT 与 VERSION_CODES.N 比较。
 * SDK_INT 可被 replay 改写（23 关闭 BOM 长度排序 / 24 启用），以同时取证两条分支。
 */
export class Build {
  public static SDK_INT: number = 24;
  public static readonly VERSION_CODES_N: number = 24;
}

/** Java InputStream 的抽象装饰基类（对应 commons-io ProxyInputStream）。 */
export class ProxyInputStream implements InputStream {
  protected readonly inStream: InputStream;

  public constructor(proxy: InputStream) {
    this.inStream = proxy;
  }

  public read(buf?: number[], off?: number, len?: number): number {
    if (buf === undefined) {
      try {
        this.beforeRead(1);
        const b: number = this.inStream.read();
        this.afterRead(b !== IOUtil.EOF ? 1 : IOUtil.EOF);
        return b;
      } catch (error) {
        this.handleIOException(error as IOException);
        return IOUtil.EOF;
      }
    }
    if (off === undefined || len === undefined) {
      try {
        this.beforeRead(IOUtil.lengthBytes(buf));
        const n: number = this.inStream.read(buf);
        this.afterRead(n);
        return n;
      } catch (error) {
        this.handleIOException(error as IOException);
        return IOUtil.EOF;
      }
    }
    try {
      this.beforeRead(len);
      const n: number = this.inStream.read(buf, off, len);
      this.afterRead(n);
      return n;
    } catch (error) {
      this.handleIOException(error as IOException);
      return IOUtil.EOF;
    }
  }

  public skip(ln: number): number {
    try {
      return this.inStream.skip(ln);
    } catch (error) {
      this.handleIOException(error as IOException);
      return 0;
    }
  }

  public available(): number {
    try {
      return this.inStream.available();
    } catch (error) {
      this.handleIOException(error as IOException);
      return 0;
    }
  }

  public close(): void {
    const consumer: IOConsumer<IOException> = newIOConsumer<IOException>((e: IOException): void => {
      this.handleIOException(e);
    });
    IOUtil.closeWithConsumer(this.inStream, consumer);
  }

  public mark(readlimit: number): void {
    this.inStream.mark(readlimit);
  }

  public reset(): void {
    try {
      this.inStream.reset();
    } catch (error) {
      this.handleIOException(error as IOException);
    }
  }

  public markSupported(): boolean {
    return this.inStream.markSupported();
  }

  protected beforeRead(n: number): void {
  }

  protected afterRead(n: number): void {
  }

  protected handleIOException(e: IOException): void {
    throw e;
  }
}

/** BOM 探测/跳过流：Java 的 4 个构造器按「第二参类型」合并为一个 TS 构造器。 */
export class BOMInputStream extends ProxyInputStream {
  private readonly include: boolean;
  private readonly boms: ByteOrderMark[];
  private byteOrderMark: ByteOrderMark | null = null;
  private firstBytes: number[] | null = null;
  private fbLength: number = 0;
  private fbIndex: number = 0;
  private markFbIndex: number = 0;
  private markedAtStart: boolean = false;

  public constructor(delegate: InputStream, includeOrBoms?: boolean | ByteOrderMark[], boms?: ByteOrderMark[]) {
    super(delegate);
    let includeFlag: boolean = false;
    let bomList: ByteOrderMark[];
    if (includeOrBoms === undefined) {
      includeFlag = false;
      bomList = [UTF_8];
    } else if (typeof includeOrBoms === "boolean") {
      includeFlag = includeOrBoms;
      bomList = boms === undefined ? [UTF_8] : boms;
    } else {
      includeFlag = false;
      bomList = includeOrBoms;
    }
    if (bomList === null || bomList.length === 0) {
      throw new IllegalArgumentException("No BOMs specified");
    }
    this.include = includeFlag;
    const list: ByteOrderMark[] = bomList.slice();
    // 上游：if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) list.sort(ByteOrderMarkLengthComparator)
    if (Build.SDK_INT >= Build.VERSION_CODES_N) {
      list.sort((bom1: ByteOrderMark, bom2: ByteOrderMark): number => {
        const len1: number = bom1.length();
        const len2: number = bom2.length();
        return len2 < len1 ? -1 : len2 > len1 ? 1 : 0;
      });
    }
    this.boms = list;
  }

  public hasBOM(bom?: ByteOrderMark): boolean {
    if (bom === undefined) {
      return this.getBOM() !== null;
    }
    let contained: boolean = false;
    for (let i: number = 0; i < this.boms.length; i++) {
      if (this.boms[i].equals(bom)) {
        contained = true;
      }
    }
    if (!contained) {
      throw new IllegalArgumentException("Stream not configure to detect " + bom.toString());
    }
    this.getBOM();
    return this.byteOrderMark !== null && this.byteOrderMark.equals(bom);
  }

  public getBOM(): ByteOrderMark | null {
    if (this.firstBytes === null) {
      this.fbLength = 0;
      const maxBomSize: number = this.boms[0].length();
      const first: number[] = new Array<number>(maxBomSize).fill(0);
      for (let i: number = 0; i < first.length; i++) {
        first[i] = this.inStream.read();
        this.fbLength += 1;
        if (first[i] < 0) {
          break;
        }
      }
      this.firstBytes = first;
      this.byteOrderMark = this.find();
      if (this.byteOrderMark !== null) {
        if (!this.include) {
          if (this.byteOrderMark.length() < first.length) {
            this.fbIndex = this.byteOrderMark.length();
          } else {
            this.fbLength = 0;
          }
        }
      }
    }
    return this.byteOrderMark;
  }

  public getBOMCharsetName(): string | null {
    this.getBOM();
    return this.byteOrderMark === null ? null : this.byteOrderMark.getCharsetName();
  }

  private readFirstBytes(): number {
    this.getBOM();
    const first: number[] = this.firstBytes === null ? [] : this.firstBytes;
    if (this.fbIndex < this.fbLength) {
      const v: number = first[this.fbIndex];
      this.fbIndex += 1;
      return v;
    }
    return IOUtil.EOF;
  }

  private find(): ByteOrderMark | null {
    for (let i: number = 0; i < this.boms.length; i++) {
      if (this.matches(this.boms[i])) {
        return this.boms[i];
      }
    }
    return null;
  }

  private matches(bom: ByteOrderMark): boolean {
    const first: number[] = this.firstBytes === null ? [] : this.firstBytes;
    for (let i: number = 0; i < bom.length(); i++) {
      if (bom.get(i) !== first[i]) {
        return false;
      }
    }
    return true;
  }

  public read(buf?: number[], off?: number, len?: number): number {
    if (buf === undefined) {
      const b0: number = this.readFirstBytes();
      return b0 >= 0 ? b0 : this.inStream.read();
    }
    const o0: number = off === undefined ? 0 : off;
    let o: number = o0;
    let l: number = len === undefined ? buf.length : len;
    let firstCount: number = 0;
    let b: number = 0;
    while (l > 0 && b >= 0) {
      b = this.readFirstBytes();
      if (b >= 0) {
        buf[o] = toSignedByte(b & 0xff);
        o += 1;
        l -= 1;
        firstCount += 1;
      }
    }
    const secondCount: number = this.inStream.read(buf, o, l);
    return secondCount < 0 ? (firstCount > 0 ? firstCount : IOUtil.EOF) : firstCount + secondCount;
  }

  public mark(readlimit: number): void {
    this.markFbIndex = this.fbIndex;
    this.markedAtStart = this.firstBytes === null;
    this.inStream.mark(readlimit);
  }

  public reset(): void {
    this.fbIndex = this.markFbIndex;
    if (this.markedAtStart) {
      this.firstBytes = null;
    }
    this.inStream.reset();
  }

  public skip(n: number): number {
    let skipped: number = 0;
    while ((n > skipped) && (this.readFirstBytes() >= 0)) {
      skipped += 1;
    }
    return this.inStream.skip(n - skipped) + skipped;
  }
}
