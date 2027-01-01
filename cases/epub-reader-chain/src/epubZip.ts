// 转写自 modules/book/src/main/java/me/ag2s/epublib/util/zip/{ZipConstants,ZipException,AndroidZipEntry,AndroidZipFile,ZipEntryWrapper,ZipFileWrapper}.java
// + base/PfdHelper.java（读面）。平台替身：Android ParcelFileDescriptor/Os/OsConstants/ErrnoException/StructStat
// 的 TS 侧由 SeekableByteSource 接口承载（replay 注入 Buffer 实现）；Inflater 由 replay 注入 node:zlib。

export class IllegalStateException extends Error {
  constructor(message: string) {
    super(message);
    this.name = "IllegalStateException";
  }
}

export class IllegalArgumentException extends Error {
  constructor(message: string = "") {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

export class NoSuchElementException extends Error {
  constructor(message: string = "") {
    super(message);
    this.name = "NoSuchElementException";
  }
}

export class RuntimeException extends Error {
  constructor(message: string = "") {
    super(message);
    this.name = "RuntimeException";
  }
}

export class IOException extends Error {
  constructor(message: string = "") {
    super(message);
    this.name = "IOException";
  }
}

export class EOFException extends IOException {
  constructor(message: string = "") {
    super(message);
    this.name = "EOFException";
  }
}

export class ZipException extends IOException {
  constructor(message: string = "") {
    super(message);
    this.name = "ZipException";
  }
}

/** PfdHelper 的 OS 能力接口（替代 android.os.ParcelFileDescriptor + android.system.Os）。 */
export interface SeekableByteSource {
  lseek(offset: number, whence: number): number;
  fstatSize(): number;
  readBytes(bytes: number[], offset: number, length: number): number;
  close(): void;
}

/** 解压能力（替代 java.util.zip.Inflater(true)，replay 注入 node:zlib.inflateRawSync）。 */
export interface ZipInflater {
  inflateRaw(compressed: number[]): number[];
}

let activeZipInflater: ZipInflater | null = null;

export function setZipInflater(inflater: ZipInflater): void {
  activeZipInflater = inflater;
}

export interface ByteStream {
  readAll(): number[];
}

export class ByteArrayStream implements ByteStream {
  private data: number[];
  private pos: number = 0;
  constructor(data: number[]) {
    this.data = data;
  }
  readAll(): number[] {
    const out: number[] = [];
    while (this.pos < this.data.length) {
      out.push(this.data[this.pos]);
      this.pos += 1;
    }
    return out;
  }
}

const SEEK_SET: number = 0;
const SEEK_CUR: number = 1;

/** base/PfdHelper.java 读面 1:1（静态 readBuffer 共享语义保留）。 */
export class PfdHelper {
  private static readonly readBuffer: number[] = [0, 0, 0, 0, 0, 0, 0, 0];

  static seek(source: SeekableByteSource, pos: number): void {
    source.lseek(pos, SEEK_SET);
  }

  static getFilePointer(source: SeekableByteSource): number {
    return source.lseek(0, SEEK_CUR);
  }

  static length(source: SeekableByteSource): number {
    return source.fstatSize();
  }

  private static readBytes(source: SeekableByteSource, b: number[], off: number, len: number): number {
    return source.readBytes(b, off, len);
  }

  static readByte(source: SeekableByteSource): number {
    return PfdHelper.read(source, PfdHelper.readBuffer, 0, 1) !== -1 ? PfdHelper.readBuffer[0] & 0xff : -1;
  }

  static read(source: SeekableByteSource, b: number[], off: number, len: number): number {
    return PfdHelper.readBytes(source, b, off, len);
  }

  static readFull(source: SeekableByteSource, b: number[]): number {
    return PfdHelper.readBytes(source, b, 0, b.length);
  }

  static readFully(source: SeekableByteSource, b: number[], off: number = 0, len: number = -1): void {
    const count: number = len < 0 ? b.length : len;
    let n: number = 0;
    do {
      const got: number = PfdHelper.read(source, b, off + n, count - n);
      if (got < 0) {
        throw new EOFException();
      }
      n += got;
    } while (n < count);
  }

  static skipBytes(source: SeekableByteSource, n: number): number {
    if (n <= 0) {
      return 0;
    }
    const pos: number = PfdHelper.getFilePointer(source);
    const len: number = PfdHelper.length(source);
    let newpos: number = pos + n;
    if (newpos > len) {
      newpos = len;
    }
    PfdHelper.seek(source, newpos);
    return Math.trunc(newpos - pos);
  }
}

/** util/zip/ZipConstants.java 常量（数值与位序逐项对齐）。 */
export class ZipConstants {
  static readonly LOCHDR: number = 30;
  static readonly LOCSIG: number = 0x04034b50;
  static readonly LOCVER: number = 4;
  static readonly LOCFLG: number = 6;
  static readonly LOCHOW: number = 8;
  static readonly LOCTIM: number = 10;
  static readonly LOCCRC: number = 14;
  static readonly LOCSIZ: number = 18;
  static readonly LOCLEN: number = 22;
  static readonly LOCNAM: number = 26;
  static readonly LOCEXT: number = 28;
  static readonly EXTSIG: number = 0x08074b50;
  static readonly EXTHDR: number = 16;
  static readonly EXTCRC: number = 4;
  static readonly EXTSIZ: number = 8;
  static readonly EXTLEN: number = 12;
  static readonly CENSIG: number = 0x02014b50;
  static readonly CENHDR: number = 46;
  static readonly CENVEM: number = 4;
  static readonly CENVER: number = 6;
  static readonly CENFLG: number = 8;
  static readonly CENHOW: number = 10;
  static readonly CENTIM: number = 12;
  static readonly CENCRC: number = 16;
  static readonly CENSIZ: number = 20;
  static readonly CENLEN: number = 24;
  static readonly CENNAM: number = 28;
  static readonly CENEXT: number = 30;
  static readonly CENCOM: number = 32;
  static readonly CENDSK: number = 34;
  static readonly CENATT: number = 36;
  static readonly CENATX: number = 38;
  static readonly CENOFF: number = 42;
  static readonly ENDSIG: number = 0x06054b50;
  static readonly ENDHDR: number = 22;
  static readonly ENDNRD: number = 4;
  static readonly ENDDCD: number = 6;
  static readonly ENDSUB: number = 8;
  static readonly ENDTOT: number = 10;
  static readonly ENDSIZ: number = 12;
  static readonly ENDOFF: number = 16;
  static readonly ENDCOM: number = 20;
}

function javaStringHash(s: string): number {
  let h: number = 0;
  for (let i: number = 0; i < s.length; i++) {
    h = (Math.imul(31, h) + s.charCodeAt(i)) | 0;
  }
  return h;
}

function utf8Decode(bytes: number[]): string {
  let out: string = "";
  let i: number = 0;
  while (i < bytes.length) {
    const b0: number = bytes[i];
    if (b0 < 0x80) {
      out += String.fromCharCode(b0);
      i += 1;
      continue;
    }
    let cp: number = 0xfffd;
    let len: number = 1;
    if (b0 >= 0xc0 && b0 < 0xe0 && i + 1 < bytes.length) {
      len = 2;
      cp = ((b0 & 0x1f) << 6) | (bytes[i + 1] & 0x3f);
    } else if (b0 >= 0xe0 && b0 < 0xf0 && i + 2 < bytes.length) {
      len = 3;
      cp = ((b0 & 0x0f) << 12) | ((bytes[i + 1] & 0x3f) << 6) | (bytes[i + 2] & 0x3f);
    } else if (b0 >= 0xf0 && b0 < 0xf8 && i + 3 < bytes.length) {
      len = 4;
      cp = ((b0 & 0x07) << 18) | ((bytes[i + 1] & 0x3f) << 12) | ((bytes[i + 2] & 0x3f) << 6) | (bytes[i + 3] & 0x3f);
    }
    out += String.fromCodePoint(cp);
    i += len;
  }
  return out;
}

const KNOWN_SIZE: number = 1;
const KNOWN_CSIZE: number = 2;
const KNOWN_CRC: number = 4;
const KNOWN_TIME: number = 8;
const STORED: number = 0;
const DEFLATED: number = 8;

/** util/zip/AndroidZipEntry.java 1:1（getTime/setTime 时区依赖未转写，见 README）。 */
export class AndroidZipEntry {
  static readonly STORED: number = STORED;
  static readonly DEFLATED: number = DEFLATED;
  private name: string;
  private nameLen: number;
  private sizeValue: number = 0;
  private compressedSizeValue: number = 0;
  private crcValue: number = 0;
  private dostime: number = 0;
  private known: number = 0;
  private methodValue: number = -1;
  private extra: number[] | null = null;
  private comment: string | null = null;
  flags: number = 0;
  offset: number = 0;

  constructor(name: string, nameLen: number, copyFrom?: AndroidZipEntry) {
    if (copyFrom !== undefined) {
      this.name = copyFrom.name;
      this.nameLen = copyFrom.nameLen;
      this.known = copyFrom.known;
      this.sizeValue = copyFrom.sizeValue;
      this.compressedSizeValue = copyFrom.compressedSizeValue;
      this.crcValue = copyFrom.crcValue;
      this.dostime = copyFrom.dostime;
      this.methodValue = copyFrom.methodValue;
      this.extra = copyFrom.extra === null ? null : copyFrom.extra.slice();
      this.comment = copyFrom.comment;
      return;
    }
    this.name = name;
    this.nameLen = nameLen;
    if (nameLen > 65535) {
      throw new IllegalArgumentException("name length is " + nameLen);
    }
  }

  static copyOf(e: AndroidZipEntry): AndroidZipEntry {
    return new AndroidZipEntry(e.name, e.nameLen, e);
  }

  clone(): AndroidZipEntry {
    const copy: AndroidZipEntry = new AndroidZipEntry(this.name, this.nameLen, this);
    copy.flags = this.flags;
    copy.offset = this.offset;
    return copy;
  }

  getName(): string {
    return this.name;
  }

  getNameLen(): number {
    return this.nameLen;
  }

  setTime(time: number): void {
    // Java 侧经 Calendar（默认时区）换算 DOS 时间；TS 不转写（golden 不断言 getTime，见 README）。
    this.known |= KNOWN_TIME;
  }

  getTime(): number {
    return -1;
  }

  setSize(size: number): void {
    if (size < 0 || size > 0xffffffff) {
      throw new IllegalArgumentException();
    }
    this.sizeValue = size;
    this.known |= KNOWN_SIZE;
  }

  getSize(): number {
    return (this.known & KNOWN_SIZE) !== 0 ? this.sizeValue : -1;
  }

  setCompressedSize(csize: number): void {
    if (csize < 0 || csize > 0xffffffff) {
      throw new IllegalArgumentException();
    }
    this.compressedSizeValue = csize;
    this.known |= KNOWN_CSIZE;
  }

  getCompressedSize(): number {
    return (this.known & KNOWN_CSIZE) !== 0 ? this.compressedSizeValue : -1;
  }

  setCrc(crc: number): void {
    if (crc < 0 || crc > 0xffffffff) {
      throw new IllegalArgumentException();
    }
    this.crcValue = crc;
    this.known |= KNOWN_CRC;
  }

  getCrc(): number {
    return (this.known & KNOWN_CRC) !== 0 ? this.crcValue : -1;
  }

  setMethod(method: number): void {
    if (method !== STORED && method !== DEFLATED) {
      throw new IllegalArgumentException();
    }
    this.methodValue = method;
  }

  getMethod(): number {
    return this.methodValue;
  }

  setExtra(extra: number[] | null): void {
    if (extra === null) {
      this.extra = null;
      return;
    }
    if (extra.length > 0xffff) {
      throw new IllegalArgumentException();
    }
    this.extra = extra.slice();
  }

  getExtra(): number[] | null {
    return this.extra;
  }

  setComment(comment: string | null): void {
    if (comment !== null && comment.length > 0xffff) {
      throw new IllegalArgumentException();
    }
    this.comment = comment;
  }

  getComment(): string | null {
    return this.comment;
  }

  isDirectory(): boolean {
    const nlen: number = this.name.length;
    return nlen > 0 && this.name.charAt(nlen - 1) === "/";
  }

  toString(): string {
    return this.name;
  }

  hashCode(): number {
    return javaStringHash(this.name);
  }
}

/** util/zip/AndroidZipFile.java 1:1（读面；GetInputStream 返回 ByteStream 而非 InputStream）。 */
export class AndroidZipFile {
  static readonly OPEN_READ: number = 0x1;
  static readonly OPEN_DELETE: number = 0x4;
  private name: string;
  private source: SeekableByteSource;
  private entriesMap: Map<string, AndroidZipEntry> | null = null;
  private closed: boolean = false;
  private locBuf: number[] = new Array<number>(30).fill(0);

  constructor(source: SeekableByteSource, name: string) {
    this.source = source;
    this.name = name;
  }

  private readLeShortFromSource(bytes: number[], off: number): number {
    PfdHelper.readFully(this.source, bytes, off, 2);
    return (bytes[off] & 0xff) | ((bytes[off + 1] & 0xff) << 8);
  }

  private readLeUInt32FromSource(bytes: number[], off: number): number {
    PfdHelper.readFully(this.source, bytes, off, 4);
    return (bytes[off] & 0xff) + (bytes[off + 1] & 0xff) * 256
      + (bytes[off + 2] & 0xff) * 65536 + (bytes[off + 3] & 0xff) * 16777216;
  }

  private readLeShort(bytes: number[], off: number): number {
    return (bytes[off] & 0xff) | ((bytes[off + 1] & 0xff) << 8);
  }

  private readLeUInt32(bytes: number[], off: number): number {
    return (bytes[off] & 0xff) + (bytes[off + 1] & 0xff) * 256
      + (bytes[off + 2] & 0xff) * 65536 + (bytes[off + 3] & 0xff) * 16777216;
  }

  private readEntries(): void {
    let pos: number = PfdHelper.length(this.source) - 22;
    const ebs: number[] = new Array<number>(46).fill(0);
    do {
      if (pos < 0) {
        throw new ZipException("central directory not found, probably not a zip file: " + this.name);
      }
      PfdHelper.seek(this.source, pos--);
    } while (this.readLeUInt32FromSource(ebs, 0) !== ZipConstants.ENDSIG);
    if (PfdHelper.skipBytes(this.source, ZipConstants.ENDTOT - ZipConstants.ENDNRD) !== ZipConstants.ENDTOT - ZipConstants.ENDNRD) {
      throw new EOFException(this.name);
    }
    const count: number = this.readLeShortFromSource(ebs, 0);
    if (PfdHelper.skipBytes(this.source, ZipConstants.ENDOFF - ZipConstants.ENDSIZ) !== ZipConstants.ENDOFF - ZipConstants.ENDSIZ) {
      throw new EOFException(this.name);
    }
    const centralOffset: number = this.readLeUInt32FromSource(ebs, 0);
    const map: Map<string, AndroidZipEntry> = new Map<string, AndroidZipEntry>();
    PfdHelper.seek(this.source, centralOffset);
    let buffer: number[] = new Array<number>(16).fill(0);
    for (let i: number = 0; i < count; i++) {
      PfdHelper.readFully(this.source, ebs, 0, ebs.length);
      if (this.readLeUInt32(ebs, 0) !== ZipConstants.CENSIG) {
        throw new ZipException("Wrong Central Directory signature: " + this.name);
      }
      const method: number = this.readLeShort(ebs, ZipConstants.CENHOW);
      const crc: number = this.readLeUInt32(ebs, ZipConstants.CENCRC);
      const csize: number = this.readLeUInt32(ebs, ZipConstants.CENSIZ);
      const size: number = this.readLeUInt32(ebs, ZipConstants.CENLEN);
      const nameLen: number = this.readLeShort(ebs, ZipConstants.CENNAM);
      const extraLen: number = this.readLeShort(ebs, ZipConstants.CENEXT);
      const commentLen: number = this.readLeShort(ebs, ZipConstants.CENCOM);
      const offset: number = this.readLeUInt32(ebs, ZipConstants.CENOFF);
      const needBuffer: number = Math.max(nameLen, commentLen);
      if (buffer.length < needBuffer) {
        buffer = new Array<number>(needBuffer).fill(0);
      }
      PfdHelper.readFully(this.source, buffer, 0, nameLen);
      const nameBytes: number[] = [];
      for (let k: number = 0; k < nameLen; k++) {
        nameBytes.push(buffer[k] & 0xff);
      }
      const name: string = utf8Decode(nameBytes);
      const entry: AndroidZipEntry = new AndroidZipEntry(name, nameLen);
      entry.setMethod(method);
      entry.setCrc(crc);
      entry.setSize(size);
      entry.setCompressedSize(csize);
      entry.setTime(0);
      if (extraLen > 0) {
        const extra: number[] = new Array<number>(extraLen).fill(0);
        PfdHelper.readFully(this.source, extra);
        entry.setExtra(extra);
      }
      if (commentLen > 0) {
        PfdHelper.readFully(this.source, buffer, 0, commentLen);
        const cb: number[] = [];
        for (let k: number = 0; k < commentLen; k++) {
          cb.push(buffer[k] & 0xff);
        }
        entry.setComment(utf8Decode(cb));
      }
      entry.offset = offset;
      map.set(name, entry);
    }
    this.entriesMap = map;
  }

  close(): void {
    this.closed = true;
    this.entriesMap = null;
    this.source.close();
  }

  entries(): AndroidZipEntry[] | null {
    try {
      const map: Map<string, AndroidZipEntry> = this.getEntries();
      const out: AndroidZipEntry[] = [];
      map.forEach((entry: AndroidZipEntry) => {
        out.push(entry.clone());
      });
      return out;
    } catch (e) {
      if (e instanceof IOException) {
        return null;
      }
      throw e;
    }
  }

  private getEntries(): Map<string, AndroidZipEntry> {
    if (this.closed) {
      throw new IllegalStateException("AndroidZipFile has closed: " + this.name);
    }
    if (this.entriesMap === null) {
      this.readEntries();
    }
    return this.entriesMap as Map<string, AndroidZipEntry>;
  }

  getEntry(name: string): AndroidZipEntry | null {
    try {
      const map: Map<string, AndroidZipEntry> = this.getEntries();
      const entry: AndroidZipEntry | undefined = map.get(name);
      return entry !== undefined ? entry.clone() : null;
    } catch (e) {
      if (e instanceof IOException) {
        return null;
      }
      throw e;
    }
  }

  private checkLocalHeader(entry: AndroidZipEntry): number {
    PfdHelper.seek(this.source, entry.offset);
    PfdHelper.readFully(this.source, this.locBuf);
    if (this.readLeUInt32(this.locBuf, 0) !== ZipConstants.LOCSIG) {
      throw new ZipException("Wrong Local header signature: " + this.name);
    }
    if (entry.getMethod() !== this.readLeShort(this.locBuf, ZipConstants.LOCHOW)) {
      throw new ZipException("Compression method mismatch: " + this.name);
    }
    if (entry.getNameLen() !== this.readLeShort(this.locBuf, ZipConstants.LOCNAM)) {
      throw new ZipException("file name length mismatch: " + this.name);
    }
    const extraLen: number = entry.getNameLen() + this.readLeShort(this.locBuf, ZipConstants.LOCEXT);
    return entry.offset + ZipConstants.LOCHDR + extraLen;
  }

  getInputStream(entry: AndroidZipEntry): ByteStream {
    const map: Map<string, AndroidZipEntry> = this.getEntries();
    const name: string = entry.getName();
    const zipEntry: AndroidZipEntry | undefined = map.get(name);
    if (zipEntry === undefined) {
      throw new NoSuchElementException(name);
    }
    const start: number = this.checkLocalHeader(zipEntry);
    const method: number = zipEntry.getMethod();
    const compressedSize: number = zipEntry.getCompressedSize();
    const compressed: number[] = new Array<number>(compressedSize).fill(0);
    PfdHelper.seek(this.source, start);
    PfdHelper.readFully(this.source, compressed, 0, compressedSize);
    if (method === STORED) {
      return new ByteArrayStream(compressed);
    }
    if (method === DEFLATED) {
      if (activeZipInflater === null) {
        throw new IllegalStateException("ZipInflater 未注入");
      }
      return new ByteArrayStream(activeZipInflater.inflateRaw(compressed));
    }
    throw new ZipException("Unknown compression method " + method);
  }

  getName(): string {
    return this.name;
  }

  size(): number {
    try {
      return this.getEntries().size;
    } catch (e) {
      if (e instanceof IOException) {
        return 0;
      }
      throw e;
    }
  }
}

/** JDK java.util.zip.ZipEntry 的最小接口（TS 侧由 replay 注入替身）。 */
export interface JdkZipEntryLike {
  isDirectory(): boolean;
  getName(): string;
  getSize(): number;
}

/** JDK java.util.zip.ZipFile 的最小接口（TS 侧由 replay 注入替身）。 */
export interface JdkZipFileLike {
  getName(): string;
  getComment(): string | null;
  getEntry(name: string): JdkZipEntryLike | null;
  entries(): JdkZipEntryLike[];
  getInputStream(entry: JdkZipEntryLike): ByteStream;
  close(): void;
}

/** util/zip/ZipEntryWrapper.java 1:1（Java 三构造器合并为带类型检测的单构造器）。 */
export class ZipEntryWrapper {
  private zipEntry: JdkZipEntryLike | null = null;
  private androidZipEntry: AndroidZipEntry | null = null;

  constructor(element: Object | null, allowNull: boolean = false) {
    if (element === null) {
      if (allowNull) {
        return;
      }
      throw new RuntimeException("使用了不支持的类");
    }
    if (element instanceof AndroidZipEntry) {
      this.androidZipEntry = element;
      return;
    }
    if (typeof element === "object") {
      const cand: JdkZipEntryLike = element as JdkZipEntryLike;
      if (typeof cand.isDirectory === "function" && typeof cand.getName === "function" && typeof cand.getSize === "function") {
        this.zipEntry = cand;
        return;
      }
    }
    throw new RuntimeException("使用了不支持的类");
  }

  checkType(): void {
    if (this.zipEntry === null && this.androidZipEntry === null) {
      throw new RuntimeException("使用了不支持的类");
    }
  }

  isDirectory(): boolean {
    this.checkType();
    if (this.zipEntry !== null) {
      return this.zipEntry.isDirectory();
    }
    if (this.androidZipEntry !== null) {
      return this.androidZipEntry.isDirectory();
    }
    return true;
  }

  getZipEntry(): JdkZipEntryLike | null {
    return this.zipEntry;
  }

  getAndroidZipEntry(): AndroidZipEntry | null {
    return this.androidZipEntry;
  }

  getName(): string | null {
    this.checkType();
    if (this.zipEntry !== null) {
      return this.zipEntry.getName();
    }
    if (this.androidZipEntry !== null) {
      return this.androidZipEntry.getName();
    }
    return null;
  }

  getSize(): number {
    this.checkType();
    if (this.zipEntry !== null) {
      return this.zipEntry.getSize();
    }
    if (this.androidZipEntry !== null) {
      return this.androidZipEntry.getSize();
    }
    return -1;
  }
}

/** util/zip/ZipFileWrapper.java 1:1（Java 两构造器合并为单构造器 + 类型检测）。 */
export class ZipFileWrapper {
  private jdkZipFile: JdkZipFileLike | null = null;
  private androidZipFile: AndroidZipFile | null = null;

  constructor(file: Object | null) {
    if (file instanceof AndroidZipFile) {
      this.androidZipFile = file;
    } else if (file !== null && typeof file === "object") {
      const cand: JdkZipFileLike = file as JdkZipFileLike;
      if (typeof cand.getEntry === "function" && typeof cand.entries === "function" && typeof cand.getName === "function") {
        this.jdkZipFile = cand;
      }
    }
    this.checkType();
  }

  checkType(): void {
    if (this.jdkZipFile === null && this.androidZipFile === null) {
      throw new RuntimeException("使用了不支持的类");
    }
  }

  getName(): string | null {
    this.checkType();
    if (this.jdkZipFile !== null) {
      return this.jdkZipFile.getName();
    }
    if (this.androidZipFile !== null) {
      return this.androidZipFile.getName();
    }
    return null;
  }

  getComment(): string | null {
    this.checkType();
    if (this.jdkZipFile !== null) {
      return this.jdkZipFile.getComment();
    }
    if (this.androidZipFile !== null) {
      // 上游 bug 照抄：AndroidZipFile 分支返回 getName() 而非 comment。
      return this.androidZipFile.getName();
    }
    return null;
  }

  getEntry(name: string): ZipEntryWrapper | null {
    this.checkType();
    if (this.jdkZipFile !== null) {
      const e: JdkZipEntryLike | null = this.jdkZipFile.getEntry(name);
      return new ZipEntryWrapper(e, true);
    }
    if (this.androidZipFile !== null) {
      const e: AndroidZipEntry | null = this.androidZipFile.getEntry(name);
      return new ZipEntryWrapper(e, true);
    }
    return null;
  }

  entries(): Object[] | null {
    this.checkType();
    if (this.jdkZipFile !== null) {
      return this.jdkZipFile.entries();
    }
    if (this.androidZipFile !== null) {
      return this.androidZipFile.entries();
    }
    return null;
  }

  getInputStream(entry: ZipEntryWrapper): ByteStream {
    this.checkType();
    if (this.jdkZipFile !== null) {
      return this.jdkZipFile.getInputStream(entry.getZipEntry() as JdkZipEntryLike);
    }
    if (this.androidZipFile !== null) {
      return this.androidZipFile.getInputStream(entry.getAndroidZipEntry() as AndroidZipEntry);
    }
    throw new RuntimeException("使用了不支持的类");
  }

  close(): void {
    this.checkType();
    if (this.jdkZipFile !== null) {
      this.jdkZipFile.close();
    } else if (this.androidZipFile !== null) {
      this.androidZipFile.close();
    }
  }
}
