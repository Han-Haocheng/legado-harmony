// 与 harness/Main.java 的 9 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
import type { Closeable, InputStream, ReadableByteChannel } from "./javaIo.ts";
import {
  ByteArrayInputStream,
  ByteArrayChannel,
  ByteArrayOutputStream,
  ByteBuffer,
  CharBuffer,
  Charset,
  HttpURLConnection,
  IOException,
  JavaException,
  StringReader,
  StringBuilder,
  StringWriter,
  URLConnection,
  toSignedByte,
} from "./javaIo.ts";
import type { IOConsumer } from "./ioUtil.ts";
import { IOUtil, newIOConsumer, XmlStreamReaderException } from "./ioUtil.ts";

interface Page { text: string }
interface Scenario { scenario: string; pages: Page[] }

const scenarios: Scenario[] = [];
let rows: string[] = [];
let current: string = "";

function flush(): void {
  if (current === "") {
    return;
  }
  scenarios.push({ scenario: current, pages: rows.map((text: string): Page => ({ text })) });
  rows = [];
}

function scenario(name: string): void {
  flush();
  current = name;
}

function page(label: string, value: string): void {
  rows.push(label + "=" + value);
}

function hex(bytes: number[]): string {
  let out: string = "";
  for (let i: number = 0; i < bytes.length; i++) {
    const v: number = bytes[i] & 0xff;
    out += (v < 16 ? "0" : "") + v.toString(16);
  }
  return out;
}

function signed(values: number[]): string {
  const parts: string[] = [];
  for (let i: number = 0; i < values.length; i++) {
    parts.push(String(values[i]));
  }
  return "[" + parts.join(",") + "]";
}

function sumUnsigned(values: number[]): number {
  let sum: number = 0;
  for (let i: number = 0; i < values.length; i++) {
    sum += values[i] & 0xff;
  }
  return sum;
}

function ex(error: unknown): string {
  const e: JavaException = error as JavaException;
  const m: string | null = e.javaMessage === undefined ? e.message : e.javaMessage;
  return e.name + "|" + (m === null ? "<null>" : m);
}

function javaStr(v: string | null): string {
  return v === null ? "null" : v;
}

class PlainConn extends URLConnection {
}

class FakeHttp extends HttpURLConnection {
}

class ThrowingInputStream extends ByteArrayInputStream {
  public constructor() {
    super([65]);
  }
  public read(buf?: number[], off: number = 0, len: number = -1): number {
    if (buf === undefined) {
      throw new IOException("boom");
    }
    throw new IOException("boom");
  }
}

// s1 字节数组与编码读出
scenario("s1_to_byte_array");
page("reader_utf8", hex(IOUtil.toByteArrayFromReader(new StringReader("h\u00e9llo"), "UTF-8")));
page("reader_utf16be", hex(IOUtil.toByteArrayFromReader(new StringReader("A\u4e2d"), "UTF-16BE")));
page("reader_utf16le", hex(IOUtil.toByteArrayFromReader(new StringReader("AB"), "UTF-16LE")));
page("reader_ascii", hex(IOUtil.toByteArrayFromReader(new StringReader("AB"), "US-ASCII")));
page("reader_ascii_nonascii", hex(IOUtil.toByteArrayFromReader(new StringReader("\u00e9"), "US-ASCII")));
const body1: number[] = [0, 1, -1, 127, -128, 65];
page("stream", signed(IOUtil.toByteArray(new ByteArrayInputStream(body1))));
page("stream_size0", signed(IOUtil.toByteArraySized(new ByteArrayInputStream(body1), 0) ?? []));
page("stream_size16", signed(IOUtil.toByteArraySized(new ByteArrayInputStream(body1), 16) ?? []));
page("stream_size_neg5", signed(IOUtil.toByteArraySized(new ByteArrayInputStream(body1), -5) ?? []));
page("stream_empty", signed(IOUtil.toByteArray(new ByteArrayInputStream([]))));

// s2 字节流 copy / copyLarge
scenario("s2_copy_streams");
const body2: number[] = [];
for (let i: number = 0; i < 10000; i++) {
  body2.push(toSignedByte(i % 251));
}
let out2: ByteArrayOutputStream = new ByteArrayOutputStream();
IOUtil.copyStream(new ByteArrayInputStream(body2), out2);
page("copy_default", out2.size() + "|" + sumUnsigned(out2.toByteArray()));
out2 = new ByteArrayOutputStream();
let n2: number = IOUtil.copyStreamSized(new ByteArrayInputStream(body2), out2, 4);
page("copy_buf4", n2 + "|" + out2.size() + "|" + sumUnsigned(out2.toByteArray()));
out2 = new ByteArrayOutputStream();
n2 = IOUtil.copyStreamSized(new ByteArrayInputStream([]), out2, 0);
page("copy_buf0_empty", n2 + "|" + out2.size());
out2 = new ByteArrayOutputStream();
n2 = IOUtil.copyLargeStream(new ByteArrayInputStream(body2), out2);
page("copyLarge_default", n2 + "|" + out2.size());
out2 = new ByteArrayOutputStream();
n2 = IOUtil.copyLargeStreamBuf(new ByteArrayInputStream(body2), out2, new Array<number>(7).fill(0));
page("copyLarge_buf7", n2 + "|" + out2.size());
out2 = new ByteArrayOutputStream();
n2 = IOUtil.copyLargeStreamRange(new ByteArrayInputStream(body2), out2, 3, 5);
page("copyLarge_off3_len5", n2 + "|" + out2.size() + "|" + hex(out2.toByteArray()));
out2 = new ByteArrayOutputStream();
n2 = IOUtil.copyLargeStreamRange(new ByteArrayInputStream(body2), out2, 3, -1);
page("copyLarge_off3_lenAll", n2 + "|" + out2.size());
out2 = new ByteArrayOutputStream();
n2 = IOUtil.copyLargeStreamRange(new ByteArrayInputStream(body2), out2, 0, 0);
page("copyLarge_len0", n2 + "|" + out2.size());
out2 = new ByteArrayOutputStream();
n2 = IOUtil.copyLargeStreamRangeBuf(new ByteArrayInputStream(body2), out2, 5, 5, new Array<number>(3).fill(0));
page("copyLarge_buf3_len5", n2 + "|" + out2.size());
out2 = new ByteArrayOutputStream();
n2 = IOUtil.copyLargeStreamBuf(null, out2, new Array<number>(8).fill(0));
page("copyLarge_nullInput", n2 + "|" + out2.size());
out2 = new ByteArrayOutputStream();
try {
  IOUtil.copyLargeStreamRange(new ByteArrayInputStream(body2), out2, 10001, 5);
  page("copyLarge_skipPastEof", "no-exception");
} catch (error) {
  page("copyLarge_skipPastEof", ex(error));
}
out2 = new ByteArrayOutputStream();
n2 = IOUtil.copyLargeStreamRange(new ByteArrayInputStream(body2), out2, 9995, 100);
page("copyLarge_skip9995_len100", n2 + "|" + out2.size());

// s3 字符流 copy / copyLarge
scenario("s3_copy_chars");
let sw: StringWriter = new StringWriter();
let cn3: number = IOUtil.copyReaderToWriter(new StringReader("hello world"), sw);
page("copy_reader_writer", cn3 + "|" + sw.toString());
let sb: StringBuilder = new StringBuilder();
cn3 = IOUtil.copyReaderToAppendable(new StringReader("h\u00e9llo \u4e2d\u6587"), sb);
page("copy_reader_appendable", cn3 + "|" + sb.toString());
sb = new StringBuilder();
cn3 = IOUtil.copyReaderToAppendableBuf(new StringReader("abcdefghij"), sb, CharBuffer.allocate(4));
page("copy_reader_appendable_buf4", cn3 + "|" + sb.toString());
let out3: ByteArrayOutputStream = new ByteArrayOutputStream();
IOUtil.copyReaderToOutputStreamCharset(new StringReader("h\u00e9llo"), out3, Charset.forName("UTF-8"));
page("copy_reader_ostream_utf8", hex(out3.toByteArray()));
out3 = new ByteArrayOutputStream();
IOUtil.copyReaderToOutputStreamName(new StringReader("AB"), out3, "UTF-16LE");
page("copy_reader_ostream_utf16le", hex(out3.toByteArray()));
out3 = new ByteArrayOutputStream();
IOUtil.copyReaderToOutputStream(new StringReader("h\u00e9llo"), out3);
page("copy_reader_ostream_default", hex(out3.toByteArray()));
sw = new StringWriter();
cn3 = IOUtil.copyLargeReaderWriterBuf(new StringReader("abcdefg"), sw, new Array<number>(3).fill(0));
page("copyLarge_reader_writer_buf3", cn3 + "|" + sw.toString());
sw = new StringWriter();
cn3 = IOUtil.copyLargeReaderWriterRange(new StringReader("abcdefg"), sw, 2, 3);
page("copyLarge_reader_off2_len3", cn3 + "|" + sw.toString());
sw = new StringWriter();
try {
  IOUtil.copyLargeReaderWriterRange(new StringReader("abc"), sw, 10, 2);
  page("copyLarge_reader_skipPastEof", "no-exception");
} catch (error) {
  page("copyLarge_reader_skipPastEof", ex(error));
}
sw = new StringWriter();
cn3 = IOUtil.copyLargeReaderWriterRange(new StringReader("abc"), sw, 1, -1);
page("copyLarge_reader_off1_lenAll", cn3 + "|" + sw.toString());
sw = new StringWriter();
cn3 = IOUtil.copyLargeReaderWriterRange(new StringReader("abc"), sw, 0, 0);
page("copyLarge_reader_len0", cn3 + "|" + sw.toString());
sw = new StringWriter();
cn3 = IOUtil.copyLargeReaderWriterRangeBuf(new StringReader("abcdefg"), sw, 1, 4, new Array<number>(2).fill(0));
page("copyLarge_reader_buf2_off1_len4", cn3 + "|" + sw.toString());
sw = new StringWriter();
const rn3: number = IOUtil.copyReaderToWriter(new StringReader("xyz"), sw);
page("copy_reader_int", rn3 + "|" + sw.toString());

// s4 skip / skipFully / length
scenario("s4_skip_length");
const ten: number[] = [0, 10, 20, 30, 40, 50, 60, 70, 80, 90];
let in4: InputStream = new ByteArrayInputStream(ten);
page("skip_in_0", String(IOUtil.skipStream(in4, 0)));
page("skip_in_3", String(IOUtil.skipStream(in4, 3)));
page("after_skip_read", String(in4.read()));
page("skip_in_100", String(IOUtil.skipStream(new ByteArrayInputStream(ten), 100)));
try {
  IOUtil.skipStream(new ByteArrayInputStream(ten), -1);
  page("skip_in_neg", "no-exception");
} catch (error) {
  page("skip_in_neg", ex(error));
}
try {
  IOUtil.skipFullyStream(new ByteArrayInputStream(ten), -2);
  page("skipFully_in_neg", "no-exception");
} catch (error) {
  page("skipFully_in_neg", ex(error));
}
in4 = new ByteArrayInputStream(ten);
IOUtil.skipFullyStream(in4, 5);
page("skipFully_in_5_next", String(in4.read()));
try {
  IOUtil.skipFullyStream(new ByteArrayInputStream(ten), 100);
  page("skipFully_in_100", "no-exception");
} catch (error) {
  page("skipFully_in_100", ex(error));
}
let r4: StringReader = new StringReader("abcdefghij");
page("skip_reader_3", String(IOUtil.skipReader(r4, 3)));
page("after_reader_skip_read", String.fromCharCode(r4.read()));
page("skip_reader_100", String(IOUtil.skipReader(new StringReader("abc"), 100)));
try {
  IOUtil.skipReader(new StringReader("abc"), -1);
  page("skip_reader_neg", "no-exception");
} catch (error) {
  page("skip_reader_neg", ex(error));
}
try {
  IOUtil.skipFullyReader(new StringReader("abc"), -1);
  page("skipFully_reader_neg", "no-exception");
} catch (error) {
  page("skipFully_reader_neg", ex(error));
}
try {
  IOUtil.skipFullyReader(new StringReader("abc"), 10);
  page("skipFully_reader_10", "no-exception");
} catch (error) {
  page("skipFully_reader_10", ex(error));
}
const ch4: ReadableByteChannel = new ByteArrayChannel(ten);
page("skip_channel_4", String(IOUtil.skipChannel(ch4, 4)));
const one: number[] = [0];
const oneBuf: ByteBuffer = ByteBuffer.wrap(one);
const oneRead: number = ch4.read(oneBuf);
page("channel_after_skip", oneRead + ":" + (one[0] & 0xff));
try {
  IOUtil.skipChannel(new ByteArrayChannel(ten), -1);
  page("skip_channel_neg", "no-exception");
} catch (error) {
  page("skip_channel_neg", ex(error));
}
try {
  IOUtil.skipFullyChannel(new ByteArrayChannel(ten), 50);
  page("skipFully_channel_50", "no-exception");
} catch (error) {
  page("skipFully_channel_50", ex(error));
}
const ch2: ReadableByteChannel = new ByteArrayChannel(ten);
IOUtil.skipFullyChannel(ch2, 6);
const two: number[] = [0, 0, 0, 0];
const cn2: number = ch2.read(ByteBuffer.wrap(two));
page("skipFully_channel_6_next", cn2 + ":" + (two[0] & 0xff) + "," + (two[1] & 0xff) + "," + (two[2] & 0xff) + "," + (two[3] & 0xff));
page("length_byte_null", String(IOUtil.lengthBytes(null)));
page("length_byte_3", String(IOUtil.lengthBytes([0, 0, 0])));
page("length_char_null", String(IOUtil.lengthChars(null)));
page("length_char_4", String(IOUtil.lengthChars([0, 0, 0, 0])));
page("length_csq_null", String(IOUtil.lengthCharSequence(null)));
page("length_csq_str", String(IOUtil.lengthCharSequence("abc")));
page("length_csq_sb", String(IOUtil.lengthCharSequence(new StringBuilder("xy"))));
page("length_obj_null", String(IOUtil.lengthObjects(null)));
page("length_obj_2", String(IOUtil.lengthObjects([null, null])));

// s5 close 各重载与 URLConnection
scenario("s5_close");
IOUtil.close(null);
page("close_null", "ok");
const closed: boolean[] = [false];
const c: Closeable = { close(): void { closed[0] = true; } };
IOUtil.close(c);
page("close_one", closed[0] ? "true" : "false");
const log5: StringBuilder = new StringBuilder();
const c1: Closeable = { close(): void { log5.appendText("c1;"); } };
const c2: Closeable = { close(): void { log5.appendText("c2;"); } };
IOUtil.closeAll(null);
page("close_array_null", "ok|" + log5.toString());
IOUtil.closeAll([null, c1, c2]);
page("close_array", log5.toString());
const log2: StringBuilder = new StringBuilder();
const throwing: Closeable = { close(): void { log2.appendText("throw;"); throw new IOException("close-boom"); } };
const after: Closeable = { close(): void { log2.appendText("after;"); } };
try {
  IOUtil.closeAll([throwing, after]);
  page("close_array_throw", "no-exception|" + log2.toString());
} catch (error) {
  page("close_array_throw", ex(error) + "|" + log2.toString());
}
const seen: StringBuilder = new StringBuilder();
const bad: Closeable = { close(): void { throw new IOException("boom"); } };
IOUtil.closeWithConsumer(bad, newIOConsumer<IOException>((e: IOException): void => {
  seen.appendText("consumer:" + (e.javaMessage === null ? "null" : e.javaMessage));
}));
page("close_consumer", seen.toString());
IOUtil.closeWithConsumer(bad, null);
page("close_consumer_null", "ok");
const seen3: StringBuilder = new StringBuilder();
IOUtil.closeWithConsumer(null, newIOConsumer<IOException>((e: IOException): void => { seen3.appendText("x"); }));
page("close_consumer_closeable_null", "ok|" + seen3.toString());
const seen4: StringBuilder = new StringBuilder();
IOUtil.closeWithConsumer({ close(): void { seen4.appendText("closed"); } },
  newIOConsumer<IOException>((e: IOException): void => { seen4.appendText("err"); }));
page("close_consumer_ok", seen4.toString());
const plain: URLConnection = new PlainConn();
IOUtil.closeConnection(plain);
page("close_plain_conn", "ok");
IOUtil.closeConnection(null);
page("close_null_conn", "ok");
const http: FakeHttp = new FakeHttp();
IOUtil.closeConnection(http);
page("close_http_conn", http.disconnected ? "true" : "false");

// s6 calcNewNrReadSize
scenario("s6_calc_new_nr_read_size");
page("5,-1", String(IOUtil.calcNewNrReadSize(5, -1)));
page("5,0", String(IOUtil.calcNewNrReadSize(5, 0)));
page("0,7", String(IOUtil.calcNewNrReadSize(0, 7)));
page("7,3", String(IOUtil.calcNewNrReadSize(7, 3)));
page("1,2147483647", String(IOUtil.calcNewNrReadSize(1, 2147483647)));
page("2147483647,0", String(IOUtil.calcNewNrReadSize(2147483647, 0)));
page("2147483647,1", String(IOUtil.calcNewNrReadSize(2147483647, 1)));
page("1,2147483646", String(IOUtil.calcNewNrReadSize(1, 2147483646)));
page("0,2147483647", String(IOUtil.calcNewNrReadSize(0, 2147483647)));

// s7 IOConsumer andThen
scenario("s7_ioconsumer");
const log7: StringBuilder = new StringBuilder();
const first: IOConsumer<string> = newIOConsumer<string>((s: string): void => {
  log7.appendText("first:");
  log7.appendText(s);
  log7.appendText(";");
});
const second: IOConsumer<string> = newIOConsumer<string>((s: string): void => {
  log7.appendText("second:");
  log7.appendText(s);
  log7.appendText(";");
});
const third: IOConsumer<string> = newIOConsumer<string>((s: string): void => {
  log7.appendText("third:");
  log7.appendText(s);
  log7.appendText(";");
});
const composed: IOConsumer<string> = first.andThen(second);
composed.accept("a");
page("andThen2", log7.toString());
composed.accept("b");
page("andThen2_reuse", log7.toString());
log7.setLength(0);
const chain: IOConsumer<string> = first.andThen(second).andThen(third);
chain.accept("c");
page("andThen3", log7.toString());
log7.setLength(0);
const thrower: IOConsumer<string> = newIOConsumer<string>((s: string): void => {
  log7.appendText("thrower:");
  log7.appendText(s);
  log7.appendText(";");
  throw new IOException("stop-" + s);
});
const tail: IOConsumer<string> = newIOConsumer<string>((s: string): void => {
  log7.appendText("tail:");
  log7.appendText(s);
  log7.appendText(";");
});
try {
  thrower.andThen(tail).accept("x");
  page("first_throws", "no-exception|" + log7.toString());
} catch (error) {
  page("first_throws", ex(error) + "|" + log7.toString());
}
log7.setLength(0);
try {
  first.andThen(thrower).accept("y");
  page("second_throws", "no-exception|" + log7.toString());
} catch (error) {
  page("second_throws", ex(error) + "|" + log7.toString());
}
try {
  first.andThen(null);
  page("andThen_null", "no-exception");
} catch (error) {
  page("andThen_null", ex(error));
}
const nums: StringBuilder = new StringBuilder();
const ints: IOConsumer<number> = newIOConsumer<number>((n: number): void => {
  nums.appendText(String(n * 2));
  nums.appendText(",");
});
ints.andThen(newIOConsumer<number>((n: number): void => {
  nums.appendText(String(n + 1));
})).accept(5);
page("integer", nums.toString());

// s8 XmlStreamReaderException 构造与 getter
scenario("s8_xml_stream_reader_exception");
const e4: XmlStreamReaderException = new XmlStreamReaderException("bad bom", "UTF-8", "UTF-16LE", "UTF-16BE");
page("e4.message", javaStr(e4.javaMessage));
page("e4.isIOException", e4 instanceof IOException ? "true" : "false");
page("e4.bom", javaStr(e4.getBomEncoding()));
page("e4.guess", javaStr(e4.getXmlGuessEncoding()));
page("e4.xml", javaStr(e4.getXmlEncoding()));
page("e4.mime", javaStr(e4.getContentTypeMime()));
page("e4.ctEnc", javaStr(e4.getContentTypeEncoding()));
const e6: XmlStreamReaderException = new XmlStreamReaderException("m6", "text/xml", "utf-8", "BOM", "G", "X");
page("e6.message", javaStr(e6.javaMessage));
page("e6.bom", javaStr(e6.getBomEncoding()));
page("e6.guess", javaStr(e6.getXmlGuessEncoding()));
page("e6.xml", javaStr(e6.getXmlEncoding()));
page("e6.mime", javaStr(e6.getContentTypeMime()));
page("e6.ctEnc", javaStr(e6.getContentTypeEncoding()));
const eN: XmlStreamReaderException = new XmlStreamReaderException(null, null, null, null);
page("eN.message", javaStr(eN.javaMessage));
page("eN.bom", javaStr(eN.getBomEncoding()));
const eN6: XmlStreamReaderException = new XmlStreamReaderException(null, null, null, null, null, null);
page("eN6.message", javaStr(eN6.javaMessage));
page("eN6.mime", javaStr(eN6.getContentTypeMime()));
try {
  throw e4;
} catch (caught) {
  page("caughtAsIOException", javaStr((caught as IOException).javaMessage));
}

// s9 Stream2String
scenario("s9_stream2string");
page("utf8", javaStr(IOUtil.Stream2String(new ByteArrayInputStream([104, -61, -87, 108, 108, 111]))));
page("empty", javaStr(IOUtil.Stream2String(new ByteArrayInputStream([]))));
page("throws", javaStr(IOUtil.Stream2String(new ThrowingInputStream())));

flush();
console.log(JSON.stringify(scenarios));
