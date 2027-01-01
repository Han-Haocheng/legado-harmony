// 转写自 modules/book/src/main/java/me/ag2s/epublib/util/IOUtil.java
//      + util/commons/io/IOConsumer.java
//      + util/commons/io/XmlStreamReaderException.java（pin 2e2c63c3a7d2，闭包 3 文件 / 1,157 行）。
// JDK 流/字符集类型由 ./javaIo.ts 的替身承载；TS 重载拆分命名见 README「转写面」。

import type {
  Appendable,
  CharSequence,
  Closeable,
  InputStream,
  OutputStream,
  Reader,
  ReadableByteChannel,
  URLConnection,
  Writer,
} from "./javaIo.ts";
import {
  ByteArrayOutputStream,
  ByteBuffer,
  CharBuffer,
  Charset,
  EOFException,
  HttpURLConnection,
  IllegalArgumentException,
  IOException,
  InputStreamReader,
  NullPointerException,
  OutputStreamWriter,
  StringWriter,
  encodeChars,
  localizedMessage,
  stringToChars,
} from "./javaIo.ts";

// ---------------------------------------------------------------------------
// util/commons/io/IOConsumer.java
// ---------------------------------------------------------------------------

/** Java 函数式接口 IOConsumer<T>：accept 可抛 IOException，andThen 组合（after 为 null 抛 NPE）。 */
export interface IOConsumer<T> {
  accept(t: T): void;
  andThen(after: IOConsumer<T> | null): IOConsumer<T>;
}

class IOConsumerImpl<T> implements IOConsumer<T> {
  private readonly fn: (t: T) => void;
  public constructor(fn: (t: T) => void) {
    this.fn = fn;
  }
  public accept(t: T): void {
    this.fn(t);
  }
  public andThen(after: IOConsumer<T> | null): IOConsumer<T> {
    if (after === null) {
      throw new NullPointerException();
    }
    const self: IOConsumer<T> = this;
    const afterFn: IOConsumer<T> = after;
    return new IOConsumerImpl<T>((t: T): void => {
      self.accept(t);
      afterFn.accept(t);
    });
  }
}

/** 对应 Java lambda -> IOConsumer 的构造（TS 无函数式接口转换语法）。 */
export function newIOConsumer<T>(fn: (t: T) => void): IOConsumer<T> {
  return new IOConsumerImpl<T>(fn);
}

// ---------------------------------------------------------------------------
// util/commons/io/XmlStreamReaderException.java
// ---------------------------------------------------------------------------

/** 编码探测失败的受检异常；两个 Java 构造器按实参个数合并（4 参 / 6 参）。 */
export class XmlStreamReaderException extends IOException {
  private readonly bomEncoding: string | null;
  private readonly xmlGuessEncoding: string | null;
  private readonly xmlEncoding: string | null;
  private readonly contentTypeMime: string | null;
  private readonly contentTypeEncoding: string | null;

  public constructor(msg: string | null, a: string | null, b: string | null, c: string | null,
                      d?: string | null, e?: string | null) {
    super(msg);
    this.name = "XmlStreamReaderException";
    if (d === undefined && e === undefined) {
      this.contentTypeMime = null;
      this.contentTypeEncoding = null;
      this.bomEncoding = a;
      this.xmlGuessEncoding = b;
      this.xmlEncoding = c;
    } else {
      this.contentTypeMime = a;
      this.contentTypeEncoding = b;
      this.bomEncoding = c;
      this.xmlGuessEncoding = d === undefined ? null : d;
      this.xmlEncoding = e === undefined ? null : e;
    }
  }

  public getBomEncoding(): string | null {
    return this.bomEncoding;
  }

  public getXmlGuessEncoding(): string | null {
    return this.xmlGuessEncoding;
  }

  public getXmlEncoding(): string | null {
    return this.xmlEncoding;
  }

  public getContentTypeMime(): string | null {
    return this.contentTypeMime;
  }

  public getContentTypeEncoding(): string | null {
    return this.contentTypeEncoding;
  }
}

// ---------------------------------------------------------------------------
// util/IOUtil.java
// ---------------------------------------------------------------------------

/** Reader.read(CharBuffer) 语义：把字符读进 buffer 的 position..limit，返回个数或 -1。 */
function readReaderIntoCharBuffer(input: Reader, buffer: CharBuffer): number {
  const remaining: number = buffer.remaining();
  if (remaining === 0) {
    return 0;
  }
  const n: number = input.read(buffer.array(), buffer.getPosition(), remaining);
  if (n > 0) {
    buffer.setPosition(buffer.getPosition() + n);
  }
  return n;
}

export class IOUtil {
  public static readonly EOF: number = -1;
  public static readonly DEFAULT_BUFFER_SIZE: number = 1024 * 8;
  // 上游为 new byte[DEFAULT_BUFFER_SIZE] 的静态只读缓冲（8192），写入内容从不被读。
  private static readonly SKIP_BYTE_BUFFER: number[] = new Array<number>(8192).fill(0);
  private static SKIP_CHAR_BUFFER: number[] | null = null;

  public static toByteArrayFromReader(input: Reader, encoding: string): number[] {
    const out: StringWriter = new StringWriter();
    IOUtil.copyReaderToWriter(input, out);
    out.flush();
    return encodeChars(stringToChars(out.toString()), encoding);
  }

  public static toByteArray(input: InputStream): number[] {
    const result: ByteArrayOutputStream = new ByteArrayOutputStream();
    IOUtil.copyStream(input, result);
    result.flush();
    return result.toByteArray();
  }

  /** 上游 catch OutOfMemoryError 返回 null；TS 侧以 RangeError 近似，未纳入 harness。 */
  public static toByteArraySized(input: InputStream, size: number): number[] | null {
    try {
      const result: ByteArrayOutputStream = new ByteArrayOutputStream(size > 0 ? size : 32);
      IOUtil.copyStream(input, result);
      result.flush();
      return result.toByteArray();
    } catch (error) {
      if (error instanceof RangeError) {
        return null;
      }
      throw error;
    }
  }

  public static calcNewNrReadSize(nrRead: number, totalNrRead: number): number {
    if (totalNrRead < 0) {
      return totalNrRead;
    }
    if (totalNrRead > (2147483647 - nrRead)) {
      return -1;
    }
    return totalNrRead + nrRead;
  }

  public static copyStream(input: InputStream, result: OutputStream): void {
    IOUtil.copyStreamSized(input, result, IOUtil.DEFAULT_BUFFER_SIZE);
  }

  public static copyStreamSized(input: InputStream, output: OutputStream, bufferSize: number): number {
    return IOUtil.copyLargeStreamBuf(input, output, new Array<number>(bufferSize).fill(0));
  }

  public static copyStreamToWriter(input: InputStream, output: Writer): void {
    IOUtil.copyStreamToWriterCharset(input, output, Charset.defaultCharset());
  }

  public static copyStreamToWriterCharset(input: InputStream, output: Writer, inputCharset: Charset): void {
    const reader: InputStreamReader = new InputStreamReader(input, inputCharset.name());
    IOUtil.copyReaderToWriter(reader, output);
  }

  public static copyStreamToWriterName(input: InputStream, output: Writer, inputCharsetName: string): void {
    IOUtil.copyStreamToWriterCharset(input, output, Charset.forName(inputCharsetName));
  }

  public static copyReaderToAppendable(input: Reader, output: Appendable): number {
    return IOUtil.copyReaderToAppendableBuf(input, output, CharBuffer.allocate(IOUtil.DEFAULT_BUFFER_SIZE));
  }

  public static copyReaderToAppendableBuf(input: Reader, output: Appendable, buffer: CharBuffer): number {
    let count: number = 0;
    let n: number = 0;
    while (IOUtil.EOF !== (n = readReaderIntoCharBuffer(input, buffer))) {
      buffer.flip();
      output.append(buffer, 0, n);
      count += n;
    }
    return count;
  }

  public static copyReaderToOutputStream(input: Reader, output: OutputStream): void {
    IOUtil.copyReaderToOutputStreamCharset(input, output, Charset.defaultCharset());
  }

  public static copyReaderToOutputStreamCharset(input: Reader, output: OutputStream, outputCharset: Charset): void {
    const out: OutputStreamWriter = new OutputStreamWriter(output, outputCharset.name());
    IOUtil.copyReaderToWriter(input, out);
    out.flush();
  }

  public static copyReaderToOutputStreamName(input: Reader, output: OutputStream, outputCharsetName: string): void {
    IOUtil.copyReaderToOutputStreamCharset(input, output, Charset.forName(outputCharsetName));
  }

  public static copyReaderToWriter(input: Reader, output: Writer): number {
    const count: number = IOUtil.copyLargeReaderWriter(input, output);
    if (count > 2147483647) {
      return -1;
    }
    return count;
  }

  public static copyLargeStream(input: InputStream, output: OutputStream): number {
    return IOUtil.copyStreamSized(input, output, IOUtil.DEFAULT_BUFFER_SIZE);
  }

  public static copyLargeStreamBuf(input: InputStream | null, output: OutputStream, buffer: number[]): number {
    let count: number = 0;
    if (input !== null) {
      let n: number = 0;
      while (IOUtil.EOF !== (n = input.read(buffer, 0, buffer.length))) {
        output.write(buffer, 0, n);
        count += n;
      }
    }
    return count;
  }

  public static copyLargeStreamRange(input: InputStream, output: OutputStream, inputOffset: number, length: number): number {
    return IOUtil.copyLargeStreamRangeBuf(input, output, inputOffset, length, new Array<number>(8192).fill(0));
  }

  public static copyLargeStreamRangeBuf(input: InputStream, output: OutputStream, inputOffset: number,
                                       length: number, buffer: number[]): number {
    if (inputOffset > 0) {
      IOUtil.skipFullyStream(input, inputOffset);
    }
    if (length === 0) {
      return 0;
    }
    const bufferLength: number = buffer.length;
    let bytesToRead: number = bufferLength;
    if (length > 0 && length < bufferLength) {
      bytesToRead = length;
    }
    let read: number = 0;
    let totalRead: number = 0;
    while (bytesToRead > 0 && IOUtil.EOF !== (read = input.read(buffer, 0, bytesToRead))) {
      output.write(buffer, 0, read);
      totalRead += read;
      if (length > 0) {
        const remain: number = length - totalRead;
        bytesToRead = remain < bufferLength ? remain : bufferLength;
      }
    }
    return totalRead;
  }

  public static copyLargeReaderWriter(input: Reader, output: Writer): number {
    return IOUtil.copyLargeReaderWriterBuf(input, output, new Array<number>(8192).fill(0));
  }

  public static copyLargeReaderWriterBuf(input: Reader, output: Writer, buffer: number[]): number {
    let count: number = 0;
    let n: number = 0;
    while (IOUtil.EOF !== (n = input.read(buffer, 0, buffer.length))) {
      output.write(buffer, 0, n);
      count += n;
    }
    return count;
  }

  public static copyLargeReaderWriterRange(input: Reader, output: Writer, inputOffset: number, length: number): number {
    return IOUtil.copyLargeReaderWriterRangeBuf(input, output, inputOffset, length, new Array<number>(8192).fill(0));
  }

  public static copyLargeReaderWriterRangeBuf(input: Reader, output: Writer, inputOffset: number,
                                             length: number, buffer: number[]): number {
    if (inputOffset > 0) {
      IOUtil.skipFullyReader(input, inputOffset);
    }
    if (length === 0) {
      return 0;
    }
    let bytesToRead: number = buffer.length;
    if (length > 0 && length < buffer.length) {
      bytesToRead = length;
    }
    let read: number = 0;
    let totalRead: number = 0;
    while (bytesToRead > 0 && IOUtil.EOF !== (read = input.read(buffer, 0, bytesToRead))) {
      output.write(buffer, 0, read);
      totalRead += read;
      if (length > 0) {
        const remain: number = length - totalRead;
        bytesToRead = remain < buffer.length ? remain : buffer.length;
      }
    }
    return totalRead;
  }

  public static skipStream(input: InputStream, toSkip: number): number {
    if (toSkip < 0) {
      throw new IllegalArgumentException("Skip count must be non-negative, actual: " + toSkip);
    }
    let remain: number = toSkip;
    while (remain > 0) {
      const cap: number = remain < 8192 ? remain : 8192;
      const n: number = input.read(IOUtil.SKIP_BYTE_BUFFER, 0, cap);
      if (n < 0) {
        break;
      }
      remain -= n;
    }
    return toSkip - remain;
  }

  public static skipChannel(input: ReadableByteChannel, toSkip: number): number {
    if (toSkip < 0) {
      throw new IllegalArgumentException("Skip count must be non-negative, actual: " + toSkip);
    }
    const capacity: number = toSkip < 8192 ? toSkip : 8192;
    const skipByteBuffer: ByteBuffer = ByteBuffer.allocate(capacity);
    let remain: number = toSkip;
    while (remain > 0) {
      skipByteBuffer.position(0);
      skipByteBuffer.limit(remain < 8192 ? remain : 8192);
      const n: number = input.read(skipByteBuffer);
      if (n === -1) {
        break;
      }
      remain -= n;
    }
    return toSkip - remain;
  }

  public static skipReader(input: Reader, toSkip: number): number {
    if (toSkip < 0) {
      throw new IllegalArgumentException("Skip count must be non-negative, actual: " + toSkip);
    }
    if (IOUtil.SKIP_CHAR_BUFFER === null) {
      IOUtil.SKIP_CHAR_BUFFER = new Array<number>(8192).fill(0);
    }
    const buf: number[] = IOUtil.SKIP_CHAR_BUFFER;
    let remain: number = toSkip;
    while (remain > 0) {
      const cap: number = remain < 8192 ? remain : 8192;
      const n: number = input.read(buf, 0, cap);
      if (n < 0) {
        break;
      }
      remain -= n;
    }
    return toSkip - remain;
  }

  public static skipFullyStream(input: InputStream, toSkip: number): void {
    if (toSkip < 0) {
      throw new IllegalArgumentException("Bytes to skip must not be negative: " + toSkip);
    }
    const skipped: number = IOUtil.skipStream(input, toSkip);
    if (skipped !== toSkip) {
      throw new EOFException("Bytes to skip: " + toSkip + " actual: " + skipped);
    }
  }

  public static skipFullyChannel(input: ReadableByteChannel, toSkip: number): void {
    if (toSkip < 0) {
      throw new IllegalArgumentException("Bytes to skip must not be negative: " + toSkip);
    }
    const skipped: number = IOUtil.skipChannel(input, toSkip);
    if (skipped !== toSkip) {
      throw new EOFException("Bytes to skip: " + toSkip + " actual: " + skipped);
    }
  }

  public static skipFullyReader(input: Reader, toSkip: number): void {
    const skipped: number = IOUtil.skipReader(input, toSkip);
    if (skipped !== toSkip) {
      throw new EOFException("Chars to skip: " + toSkip + " actual: " + skipped);
    }
  }

  public static lengthBytes(array: number[] | null): number {
    return array === null ? 0 : array.length;
  }

  public static lengthChars(array: number[] | null): number {
    return array === null ? 0 : array.length;
  }

  public static lengthCharSequence(csq: CharSequence | string | null): number {
    if (csq === null) {
      return 0;
    }
    if (typeof csq === "string") {
      return csq.length;
    }
    return csq.length();
  }

  public static lengthObjects(array: (string | null)[] | null): number {
    return array === null ? 0 : array.length;
  }

  public static close(closeable: Closeable | null): void {
    if (closeable !== null) {
      closeable.close();
    }
  }

  public static closeAll(closeables: (Closeable | null)[] | null): void {
    if (closeables !== null) {
      for (let i: number = 0; i < closeables.length; i++) {
        IOUtil.close(closeables[i]);
      }
    }
  }

  public static closeWithConsumer(closeable: Closeable | null, consumer: IOConsumer<IOException> | null): void {
    if (closeable !== null) {
      try {
        closeable.close();
      } catch (error) {
        const e: IOException = error instanceof IOException ? error : new IOException(String(error));
        if (consumer !== null) {
          consumer.accept(e);
        }
      }
    }
  }

  public static closeConnection(conn: URLConnection | null): void {
    if (conn instanceof HttpURLConnection) {
      conn.disconnect();
    }
  }

  public static Stream2String(inputStream: InputStream): string | null {
    const result: ByteArrayOutputStream = new ByteArrayOutputStream();
    try {
      const buffer: number[] = new Array<number>(IOUtil.DEFAULT_BUFFER_SIZE).fill(0);
      let length: number = 0;
      while ((length = inputStream.read(buffer, 0, buffer.length)) !== -1) {
        result.write(buffer, 0, length);
      }
      return result.toString();
    } catch (error) {
      const e: Error = error as Error;
      return localizedMessage(e);
    }
  }
}
