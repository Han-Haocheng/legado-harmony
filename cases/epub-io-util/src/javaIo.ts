// TS 侧 JDK 替身（replay 承载层，非上游转写面）：只覆盖 IOUtil/IOConsumer/XmlStreamReaderException/
// BOMInputStream/ProxyInputStream/XmlStreamReader 用到的 java.io / java.nio / java.net / java.nio.charset 子集。
// 行为口径与失效范围见各 case README「替身登记」；byte 统一按 Java 的有符号 -128..127 存储，
// InputStream.read() 按 Java 语义返回 0..255 或 -1。

export class JavaException extends Error {
  public readonly javaMessage: string | null;
  public constructor(name: string, message: string | null = null) {
    super(message === null ? "" : message);
    this.name = name;
    this.javaMessage = message;
  }
}

export class RuntimeException extends JavaException {
  public constructor(message: string | null = null) {
    super("RuntimeException", message);
  }
}

export class IllegalArgumentException extends RuntimeException {
  public constructor(message: string | null = null) {
    super(message);
    this.name = "IllegalArgumentException";
  }
}

export class NullPointerException extends RuntimeException {
  public constructor(message: string | null = null) {
    super(message);
    this.name = "NullPointerException";
  }
}

export class IOException extends JavaException {
  public constructor(message: string | null = null) {
    super("IOException", message);
  }
}

export class EOFException extends IOException {
  public constructor(message: string | null = null) {
    super(message);
    this.name = "EOFException";
  }
}

export class UnsupportedCharsetException extends IllegalArgumentException {
  public constructor(message: string) {
    super(message);
    this.name = "UnsupportedCharsetException";
  }
}

export interface Closeable {
  close(): void;
}

export interface InputStream {
  read(buf?: number[], off?: number, len?: number): number;
  skip(n: number): number;
  available(): number;
  close(): void;
  mark(readlimit: number): void;
  reset(): void;
  markSupported(): boolean;
}

export interface OutputStream {
  write(buf: number[], off: number, len: number): void;
  flush(): void;
  close(): void;
}

export interface Reader {
  read(buf?: number[], off?: number, len?: number): number;
  close(): void;
}

export interface Writer {
  write(buf: number[], off: number, len: number): void;
  flush(): void;
}

export interface CharSequence {
  length(): number;
  charAt(index: number): number;
}

export interface Appendable {
  append(csq: CharSequence, start: number, end: number): Appendable;
}

/** Java (byte) 转换：int 取低 8 位后按有符号解释。 */
export function toSignedByte(value: number): number {
  return (value << 24) >> 24;
}

export function stringToChars(s: string): number[] {
  const out: number[] = [];
  for (let i: number = 0; i < s.length; i++) {
    out.push(s.charCodeAt(i));
  }
  return out;
}

export function charsToString(chars: number[]): string {
  let out: string = "";
  for (let i: number = 0; i < chars.length; i++) {
    out += String.fromCharCode(chars[i]);
  }
  return out;
}

export class Charset {
  private readonly name0: string;
  private constructor(name: string) {
    this.name0 = name;
  }
  public static forName(name: string | null): Charset {
    if (name === null) {
      throw new IllegalArgumentException("Null charset name");
    }
    const upper: string = name.toUpperCase();
    if (upper === "UTF-8" || upper === "UTF8") {
      return new Charset("UTF-8");
    }
    if (upper === "UTF-16BE") {
      return new Charset("UTF-16BE");
    }
    if (upper === "UTF-16LE") {
      return new Charset("UTF-16LE");
    }
    if (upper === "UTF-16") {
      return new Charset("UTF-16");
    }
    if (upper === "US-ASCII" || upper === "ASCII") {
      return new Charset("US-ASCII");
    }
    if (upper === "ISO-8859-1" || upper === "ISO8859-1" || upper === "ISO_8859-1") {
      return new Charset("ISO-8859-1");
    }
    if (upper === "UTF-32BE" || upper === "UTF-32LE" || upper === "UTF-32") {
      return new Charset(upper);
    }
    throw new UnsupportedCharsetException("Unsupported charset: " + name);
  }
  public static defaultCharset(): Charset {
    return new Charset("UTF-8");
  }
  public name(): string {
    return this.name0;
  }
}

function encodeUtf8(chars: number[]): number[] {
  const out: number[] = [];
  let i: number = 0;
  while (i < chars.length) {
    let cp: number = chars[i];
    if (cp >= 0xd800 && cp <= 0xdbff && i + 1 < chars.length) {
      const lo: number = chars[i + 1];
      if (lo >= 0xdc00 && lo <= 0xdfff) {
        cp = 0x10000 + ((cp - 0xd800) << 10) + (lo - 0xdc00);
        i += 1;
      }
    }
    if (cp >= 0xd800 && cp <= 0xdfff) {
      out.push(0x3f);
      i += 1;
      continue;
    }
    if (cp < 0x80) {
      out.push(cp);
    } else if (cp < 0x800) {
      out.push(0xc0 | (cp >> 6));
      out.push(0x80 | (cp & 0x3f));
    } else if (cp < 0x10000) {
      out.push(0xe0 | (cp >> 12));
      out.push(0x80 | ((cp >> 6) & 0x3f));
      out.push(0x80 | (cp & 0x3f));
    } else {
      out.push(0xf0 | (cp >> 18));
      out.push(0x80 | ((cp >> 12) & 0x3f));
      out.push(0x80 | ((cp >> 6) & 0x3f));
      out.push(0x80 | (cp & 0x3f));
    }
    i += 1;
  }
  return out;
}

function decodeUtf8(bytes: number[]): number[] {
  const out: number[] = [];
  let i: number = 0;
  const n: number = bytes.length;
  while (i < n) {
    const b0: number = bytes[i] & 0xff;
    if (b0 < 0x80) {
      out.push(b0);
      i += 1;
    } else if ((b0 & 0xe0) === 0xc0 && b0 >= 0xc2) {
      if (i + 1 < n && (bytes[i + 1] & 0xc0) === 0x80) {
        out.push(((b0 & 0x1f) << 6) | (bytes[i + 1] & 0x3f));
        i += 2;
      } else {
        out.push(0xfffd);
        i += 1;
      }
    } else if ((b0 & 0xf0) === 0xe0) {
      if (i + 2 < n && (bytes[i + 1] & 0xc0) === 0x80 && (bytes[i + 2] & 0xc0) === 0x80) {
        const cp: number = ((b0 & 0x0f) << 12) | ((bytes[i + 1] & 0x3f) << 6) | (bytes[i + 2] & 0x3f);
        if (cp < 0x800 || (cp >= 0xd800 && cp <= 0xdfff)) {
          out.push(0xfffd);
        } else {
          out.push(cp);
        }
        i += 3;
      } else {
        out.push(0xfffd);
        i += 1;
      }
    } else if ((b0 & 0xf8) === 0xf0 && b0 <= 0xf4) {
      if (i + 3 < n && (bytes[i + 1] & 0xc0) === 0x80 && (bytes[i + 2] & 0xc0) === 0x80 && (bytes[i + 3] & 0xc0) === 0x80) {
        const cp: number = ((b0 & 0x07) << 18) | ((bytes[i + 1] & 0x3f) << 12) | ((bytes[i + 2] & 0x3f) << 6) | (bytes[i + 3] & 0x3f);
        if (cp >= 0x10000 && cp <= 0x10ffff) {
          const v: number = cp - 0x10000;
          out.push(0xd800 + (v >> 10));
          out.push(0xdc00 + (v & 0x3ff));
        } else {
          out.push(0xfffd);
        }
        i += 4;
      } else {
        out.push(0xfffd);
        i += 1;
      }
    } else {
      out.push(0xfffd);
      i += 1;
    }
  }
  return out;
}

export function encodeChars(chars: number[], encoding: string): number[] {
  const upper: string = encoding.toUpperCase();
  if (upper === "UTF-8" || upper === "UTF8") {
    return encodeUtf8(chars).map((v: number): number => toSignedByte(v));
  }
  if (upper === "UTF-16BE" || upper === "UTF-16LE") {
    const out: number[] = [];
    const big: boolean = upper === "UTF-16BE";
    for (let i: number = 0; i < chars.length; i++) {
      const c: number = chars[i] & 0xffff;
      if (big) {
        out.push(toSignedByte(c >> 8), toSignedByte(c & 0xff));
      } else {
        out.push(toSignedByte(c & 0xff), toSignedByte(c >> 8));
      }
    }
    return out;
  }
  if (upper === "UTF-16") {
    const out: number[] = [];
    out.push(toSignedByte(0xfe), toSignedByte(0xff));
    for (let i: number = 0; i < chars.length; i++) {
      const c: number = chars[i] & 0xffff;
      out.push(toSignedByte(c >> 8), toSignedByte(c & 0xff));
    }
    return out;
  }
  if (upper === "US-ASCII" || upper === "ASCII") {
    const out: number[] = [];
    for (let i: number = 0; i < chars.length; i++) {
      out.push(chars[i] < 0x80 ? chars[i] : 0x3f);
    }
    return out;
  }
  if (upper === "ISO-8859-1" || upper === "ISO8859-1" || upper === "ISO_8859-1") {
    const out: number[] = [];
    for (let i: number = 0; i < chars.length; i++) {
      out.push(chars[i] < 0x100 ? toSignedByte(chars[i]) : 0x3f);
    }
    return out;
  }
  if (upper === "UTF-32BE" || upper === "UTF-32LE") {
    const out: number[] = [];
    const big: boolean = upper === "UTF-32BE";
    for (let i: number = 0; i < chars.length; i++) {
      const c: number = chars[i] & 0xffff;
      if (big) {
        out.push(0, 0, toSignedByte(c >> 8), toSignedByte(c & 0xff));
      } else {
        out.push(toSignedByte(c & 0xff), toSignedByte(c >> 8), 0, 0);
      }
    }
    return out;
  }
  throw new UnsupportedCharsetException("Unsupported charset: " + encoding);
}

export function decodeBytes(bytes: number[], encoding: string): number[] {
  const upper: string = encoding.toUpperCase();
  if (upper === "UTF-8" || upper === "UTF8") {
    return decodeUtf8(bytes);
  }
  if (upper === "UTF-16BE" || upper === "UTF-16LE") {
    const out: number[] = [];
    const big: boolean = upper === "UTF-16BE";
    let i: number = 0;
    while (i + 1 < bytes.length) {
      const b0: number = bytes[i] & 0xff;
      const b1: number = bytes[i + 1] & 0xff;
      out.push(big ? ((b0 << 8) | b1) : ((b1 << 8) | b0));
      i += 2;
    }
    if (i < bytes.length) {
      out.push(0xfffd);
    }
    return out;
  }
  if (upper === "UTF-16") {
    if (bytes.length >= 2) {
      const b0: number = bytes[0] & 0xff;
      const b1: number = bytes[1] & 0xff;
      if (b0 === 0xfe && b1 === 0xff) {
        return decodeBytes(bytes.slice(2), "UTF-16BE");
      }
      if (b0 === 0xff && b1 === 0xfe) {
        return decodeBytes(bytes.slice(2), "UTF-16LE");
      }
    }
    return decodeBytes(bytes, "UTF-16BE");
  }
  if (upper === "US-ASCII" || upper === "ASCII") {
    const out: number[] = [];
    for (let i: number = 0; i < bytes.length; i++) {
      const b: number = bytes[i] & 0xff;
      out.push(b < 0x80 ? b : 0xfffd);
    }
    return out;
  }
  if (upper === "ISO-8859-1" || upper === "ISO8859-1" || upper === "ISO_8859-1") {
    const out: number[] = [];
    for (let i: number = 0; i < bytes.length; i++) {
      out.push(bytes[i] & 0xff);
    }
    return out;
  }
  if (upper === "UTF-32BE" || upper === "UTF-32LE") {
    const out: number[] = [];
    const big: boolean = upper === "UTF-32BE";
    let i: number = 0;
    while (i + 3 < bytes.length) {
      const b0: number = bytes[i] & 0xff;
      const b1: number = bytes[i + 1] & 0xff;
      const b2: number = bytes[i + 2] & 0xff;
      const b3: number = bytes[i + 3] & 0xff;
      const cp: number = big ? ((b0 << 24) | (b1 << 16) | (b2 << 8) | b3) : ((b3 << 24) | (b2 << 16) | (b1 << 8) | b0);
      if (cp >= 0x10000) {
        const v: number = cp - 0x10000;
        out.push(0xd800 + (v >> 10), 0xdc00 + (v & 0x3ff));
      } else {
        out.push(cp & 0xffff);
      }
      i += 4;
    }
    return out;
  }
  throw new UnsupportedCharsetException("Unsupported charset: " + encoding);
}

export class ByteArrayInputStream implements InputStream {
  private readonly data: number[];
  private pos: number = 0;
  private markPos: number = 0;
  public constructor(data: number[]) {
    const copy: number[] = [];
    for (let i: number = 0; i < data.length; i++) {
      copy.push(toSignedByte(data[i]));
    }
    this.data = copy;
  }
  public read(buf?: number[], off: number = 0, len: number = -1): number {
    if (buf === undefined) {
      if (this.pos >= this.data.length) {
        return -1;
      }
      const v: number = this.data[this.pos];
      this.pos += 1;
      return v & 0xff;
    }
    const n: number = len < 0 ? buf.length - off : len;
    if (off < 0 || n < 0 || off + n > buf.length) {
      throw new IllegalArgumentException("Invalid offset/len");
    }
    if (n === 0) {
      return this.pos >= this.data.length ? -1 : 0;
    }
    const avail: number = this.data.length - this.pos;
    if (avail <= 0) {
      return -1;
    }
    const count: number = n < avail ? n : avail;
    for (let i: number = 0; i < count; i++) {
      buf[off + i] = this.data[this.pos + i];
    }
    this.pos += count;
    return count;
  }
  public skip(n: number): number {
    if (n <= 0) {
      return 0;
    }
    const k: number = this.data.length - this.pos;
    const step: number = n < k ? n : k;
    this.pos += step;
    return step;
  }
  public available(): number {
    return this.data.length - this.pos;
  }
  public close(): void {
  }
  public mark(readlimit: number): void {
    this.markPos = this.pos;
  }
  public reset(): void {
    this.pos = this.markPos;
  }
  public markSupported(): boolean {
    return true;
  }
}

export class ByteArrayOutputStream implements OutputStream {
  private buf: number[] = [];
  public constructor(size: number = 32) {
    if (size < 0) {
      throw new IllegalArgumentException("Negative initial size: " + size);
    }
  }
  public writeBytes(b: number[], off: number, len: number): void {
    for (let i: number = 0; i < len; i++) {
      this.buf.push(toSignedByte(b[off + i]));
    }
  }
  public writeByte(b: number): void {
    this.buf.push(toSignedByte(b));
  }
  public write(buf: number[], off: number, len: number): void {
    this.writeBytes(buf, off, len);
  }
  public flush(): void {
  }
  public close(): void {
  }
  public size(): number {
    return this.buf.length;
  }
  public toByteArray(): number[] {
    return this.buf.slice();
  }
  /** Java ByteArrayOutputStream.toString()：默认字符集（本替身固定 UTF-8）解码，非法序列 U+FFFD。 */
  public toString(): string {
    return charsToString(decodeUtf8(this.buf));
  }
}

export class StringReader implements Reader {
  private readonly data: number[];
  private pos: number = 0;
  public constructor(s: string) {
    this.data = stringToChars(s);
  }
  public read(buf?: number[], off: number = 0, len: number = -1): number {
    if (buf === undefined) {
      return this.pos >= this.data.length ? -1 : this.data[this.pos++];
    }
    const n: number = len < 0 ? buf.length - off : len;
    if (n === 0) {
      return 0;
    }
    const avail: number = this.data.length - this.pos;
    if (avail <= 0) {
      return -1;
    }
    const count: number = n < avail ? n : avail;
    for (let i: number = 0; i < count; i++) {
      buf[off + i] = this.data[this.pos + i];
    }
    this.pos += count;
    return count;
  }
  public close(): void {
  }
}

export class StringBuilder implements Appendable, CharSequence {
  private buf: number[] = [];
  public constructor(initial: string = "") {
    this.buf = stringToChars(initial);
  }
  public append(csq: CharSequence, start: number, end: number): Appendable {
    for (let i: number = start; i < end; i++) {
      this.buf.push(csq.charAt(i));
    }
    return this;
  }
  public appendText(s: string): StringBuilder {
    for (let i: number = 0; i < s.length; i++) {
      this.buf.push(s.charCodeAt(i));
    }
    return this;
  }
  public setLength(len: number): void {
    this.buf = this.buf.slice(0, len);
  }
  public length(): number {
    return this.buf.length;
  }
  public charAt(index: number): number {
    return this.buf[index];
  }
  public toString(): string {
    return charsToString(this.buf);
  }
}

export class StringWriter implements Writer, Appendable {
  private buf: number[] = [];
  public write(buf: number[], off: number, len: number): void {
    for (let i: number = 0; i < len; i++) {
      this.buf.push(buf[off + i]);
    }
  }
  public flush(): void {
  }
  public close(): void {
  }
  public append(csq: CharSequence, start: number, end: number): Appendable {
    for (let i: number = start; i < end; i++) {
      this.buf.push(csq.charAt(i));
    }
    return this;
  }
  public toString(): string {
    return charsToString(this.buf);
  }
}

export class CharBuffer implements CharSequence {
  private readonly buf: number[];
  private pos: number = 0;
  private lim: number;
  private constructor(capacity: number) {
    this.buf = new Array<number>(capacity).fill(0);
    this.lim = capacity;
  }
  public static allocate(capacity: number): CharBuffer {
    return new CharBuffer(capacity);
  }
  public flip(): CharBuffer {
    this.lim = this.pos;
    this.pos = 0;
    return this;
  }
  public remaining(): number {
    return this.lim - this.pos;
  }
  public getPosition(): number {
    return this.pos;
  }
  public setPosition(p: number): void {
    this.pos = p;
  }
  public array(): number[] {
    return this.buf;
  }
  public length(): number {
    return this.lim - this.pos;
  }
  public charAt(index: number): number {
    return this.buf[this.pos + index];
  }
}

export class ByteBuffer {
  private readonly buf: number[];
  private pos: number = 0;
  private lim: number;
  private constructor(source: number[] | number) {
    if (typeof source === "number") {
      this.buf = new Array<number>(source).fill(0);
      this.lim = source;
    } else {
      this.buf = source;
      this.lim = source.length;
    }
  }
  public static allocate(capacity: number): ByteBuffer {
    return new ByteBuffer(capacity);
  }
  public static wrap(data: number[]): ByteBuffer {
    return new ByteBuffer(data);
  }
  public position(p: number): void {
    this.pos = p;
  }
  public limit(l: number): void {
    this.lim = l;
  }
  public getPosition(): number {
    return this.pos;
  }
  public getLimit(): number {
    return this.lim;
  }
  public put(offset: number, value: number): void {
    this.buf[offset] = value;
  }
  public array(): number[] {
    return this.buf;
  }
}

export interface ReadableByteChannel {
  read(buffer: ByteBuffer): number;
}

/** Channels.newChannel(ByteArrayInputStream) 等价物：读入 ByteBuffer 的 position..limit。 */
export class ByteArrayChannel implements ReadableByteChannel {
  private readonly data: number[];
  private pos: number = 0;
  public constructor(data: number[]) {
    const copy: number[] = [];
    for (let i: number = 0; i < data.length; i++) {
      copy.push(toSignedByte(data[i]));
    }
    this.data = copy;
  }
  public read(buffer: ByteBuffer): number {
    const remaining: number = buffer.getLimit() - buffer.getPosition();
    if (remaining <= 0) {
      return 0;
    }
    const avail: number = this.data.length - this.pos;
    if (avail <= 0) {
      return -1;
    }
    const count: number = remaining < avail ? remaining : avail;
    for (let i: number = 0; i < count; i++) {
      buffer.put(buffer.getPosition() + i, this.data[this.pos + i]);
    }
    this.pos += count;
    buffer.position(buffer.getPosition() + count);
    return count;
  }
}

export class InputStreamReader implements Reader {
  private readonly input: InputStream;
  private readonly encoding: string;
  private chars: number[] | null = null;
  private pos: number = 0;
  public constructor(input: InputStream, encoding: string) {
    this.input = input;
    this.encoding = encoding;
  }
  private ensure(): void {
    if (this.chars !== null) {
      return;
    }
    const all: number[] = [];
    const buffer: number[] = new Array<number>(8192).fill(0);
    let n: number = 0;
    while ((n = this.input.read(buffer, 0, buffer.length)) !== -1) {
      for (let i: number = 0; i < n; i++) {
        all.push(buffer[i]);
      }
    }
    this.chars = decodeBytes(all, this.encoding);
  }
  public read(buf?: number[], off: number = 0, len: number = -1): number {
    this.ensure();
    const chars: number[] = this.chars === null ? [] : this.chars;
    if (buf === undefined) {
      return this.pos >= chars.length ? -1 : chars[this.pos++];
    }
    const n: number = len < 0 ? buf.length - off : len;
    if (n === 0) {
      return 0;
    }
    const avail: number = chars.length - this.pos;
    if (avail <= 0) {
      return -1;
    }
    const count: number = n < avail ? n : avail;
    for (let i: number = 0; i < count; i++) {
      buf[off + i] = chars[this.pos + i];
    }
    this.pos += count;
    return count;
  }
  public close(): void {
    this.input.close();
  }
}

export class OutputStreamWriter implements Writer {
  private readonly out: OutputStream;
  private readonly encoding: string;
  private pending: number[] = [];
  public constructor(out: OutputStream, encoding: string) {
    this.out = out;
    this.encoding = encoding;
  }
  public write(buf: number[], off: number, len: number): void {
    for (let i: number = 0; i < len; i++) {
      this.pending.push(buf[off + i]);
    }
  }
  public flush(): void {
    const bytes: number[] = encodeChars(this.pending, this.encoding);
    this.pending = [];
    this.out.write(bytes, 0, bytes.length);
    this.out.flush();
  }
  public close(): void {
    this.flush();
    this.out.close();
  }
}

/** java.net.URLConnection 替身：IOUtil.close 依赖的 HTTP 判定 + XmlStreamReader 依赖的 content-type/输入流。 */
export class URLConnection {
  private contentType: string | null = null;
  private stream: InputStream | null = null;
  public setContentType(ct: string | null): void {
    this.contentType = ct;
  }
  public setInputStream(input: InputStream): void {
    this.stream = input;
  }
  public getContentType(): string | null {
    return this.contentType;
  }
  public getInputStream(): InputStream {
    if (this.stream === null) {
      throw new IOException("No input stream");
    }
    return this.stream;
  }
  public isHttp(): boolean {
    return false;
  }
}

/** java.net.URL 替身：只保留 XmlStreamReader(URL) 依赖的 openConnection()。 */
export class URL {
  private readonly connection: URLConnection;
  public constructor(connection: URLConnection) {
    this.connection = connection;
  }
  public openConnection(): URLConnection {
    return this.connection;
  }
}

/** java.io.BufferedInputStream 替身：直通委托（底层已是内存流，缓冲不改变字节序列与 mark/reset 语义）。 */
export class BufferedInputStream implements InputStream {
  private readonly inner: InputStream;
  public constructor(input: InputStream, size: number = 8192) {
    this.inner = input;
  }
  public read(buf?: number[], off?: number, len?: number): number {
    if (buf === undefined) {
      return this.inner.read();
    }
    if (off === undefined || len === undefined) {
      return this.inner.read(buf);
    }
    return this.inner.read(buf, off, len);
  }
  public skip(n: number): number {
    return this.inner.skip(n);
  }
  public available(): number {
    return this.inner.available();
  }
  public close(): void {
    this.inner.close();
  }
  public mark(readlimit: number): void {
    this.inner.mark(readlimit);
  }
  public reset(): void {
    this.inner.reset();
  }
  public markSupported(): boolean {
    return this.inner.markSupported();
  }
}

/** Charset.isSupported(String) 的替身表（未知名返回 false；null/异常语义由调用方兜底）。 */
export function isSupportedCharset(name: string | null): boolean {
  if (name === null || name === undefined) {
    return false;
  }
  const upper: string = name.toUpperCase();
  return upper === "UTF-8" || upper === "UTF8" || upper === "UTF-16" || upper === "UTF-16BE" || upper === "UTF-16LE"
    || upper === "UTF-32" || upper === "UTF-32BE" || upper === "UTF-32LE"
    || upper === "US-ASCII" || upper === "ASCII" || upper === "ISO-8859-1" || upper === "ISO8859-1"
    || upper === "ISO_8859-1" || upper === "CP1047";
}

export class HttpURLConnection extends URLConnection {
  public disconnected: boolean = false;
  public isHttp(): boolean {
    return true;
  }
  public disconnect(): void {
    this.disconnected = true;
  }
}

/** Java Throwable.getLocalizedMessage（本替身体系里即 javaMessage）。 */
export function localizedMessage(error: Error): string | null {
  if (error instanceof JavaException) {
    return error.javaMessage;
  }
  return error.message;
}
