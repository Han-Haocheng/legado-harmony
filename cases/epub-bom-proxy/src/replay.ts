// 与 harness/Main.java 的 7 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
import type { InputStream } from "./javaIo.ts";
import { ByteArrayInputStream, ByteArrayOutputStream, IOException, JavaException, StringBuilder, toSignedByte } from "./javaIo.ts";
import { ByteOrderMark, UTF_8, UTF_16BE, UTF_16LE, UTF_32BE, UTF_32LE } from "./byteOrderMark.ts";
import { BOMInputStream, Build, ProxyInputStream } from "./epubBomProxy.ts";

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

function ex(error: unknown): string {
  const e: JavaException = error as JavaException;
  const m: string | null = e.javaMessage === undefined ? e.message : e.javaMessage;
  return e.name + "|" + (m === null ? "<null>" : m);
}

function withBom(bom: ByteOrderMark, content: string): number[] {
  const bomBytes: number[] = bom.getBytes();
  const text: number[] = [];
  for (let i: number = 0; i < content.length; i++) {
    text.push(toSignedByte(content.charCodeAt(i)));
  }
  return bomBytes.concat(text);
}

function readAll(input: InputStream): number[] {
  const out: ByteArrayOutputStream = new ByteArrayOutputStream();
  let b: number = 0;
  while ((b = input.read()) !== -1) {
    out.writeByte(b);
  }
  return out.toByteArray();
}

class TrackStream extends ByteArrayInputStream {
  public closed: boolean = false;
  public markCalled: boolean = false;
  public lastMarkLimit: number = -1;
  public constructor(data: number[]) {
    super(data);
  }
  public close(): void {
    this.closed = true;
  }
  public mark(readlimit: number): void {
    this.markCalled = true;
    this.lastMarkLimit = readlimit;
    super.mark(readlimit);
  }
}

class FailingStream implements InputStream {
  private readonly failRead: boolean;
  private readonly failSkip: boolean;
  private readonly failAvailable: boolean;
  private readonly failReset: boolean;
  private readonly failClose: boolean;
  public constructor(failRead: boolean, failSkip: boolean, failAvailable: boolean, failReset: boolean, failClose: boolean) {
    this.failRead = failRead;
    this.failSkip = failSkip;
    this.failAvailable = failAvailable;
    this.failReset = failReset;
    this.failClose = failClose;
  }
  private maybe(flag: boolean, msg: string): void {
    if (flag) {
      throw new IOException(msg);
    }
  }
  public read(buf?: number[], off: number = 0, len: number = -1): number {
    this.maybe(this.failRead, "read-fail");
    return -1;
  }
  public skip(n: number): number {
    this.maybe(this.failSkip, "skip-fail");
    return 0;
  }
  public available(): number {
    this.maybe(this.failAvailable, "available-fail");
    return 0;
  }
  public close(): void {
    this.maybe(this.failClose, "close-fail");
  }
  public mark(readlimit: number): void {
  }
  public reset(): void {
    this.maybe(this.failReset, "reset-fail");
  }
  public markSupported(): boolean {
    return false;
  }
}

class PlainProxy extends ProxyInputStream {
  public constructor(input: InputStream) {
    super(input);
  }
}

class RecordingProxy extends ProxyInputStream {
  public readonly events: StringBuilder = new StringBuilder();
  public swallow: boolean = false;
  public constructor(input: InputStream) {
    super(input);
  }
  protected beforeRead(n: number): void {
    this.events.appendText("before(" + n + ");");
  }
  protected afterRead(n: number): void {
    this.events.appendText("after(" + n + ");");
  }
  protected handleIOException(e: IOException): void {
    this.events.appendText("handle(" + (e.javaMessage === null ? "null" : e.javaMessage) + ");");
    if (!this.swallow) {
      super.handleIOException(e);
    }
  }
}

// s1 单 BOM 探测
scenario("s1_bom_detect_single");
const all: ByteOrderMark[] = [UTF_8, UTF_16BE, UTF_16LE, UTF_32BE, UTF_32LE];
const names: string[] = ["UTF_8", "UTF_16BE", "UTF_16LE", "UTF_32BE", "UTF_32LE"];
for (let i: number = 0; i < all.length; i++) {
  const exIn: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(all[i], "AB")), false, [all[i]]);
  page(names[i] + ".exclude", (exIn.hasBOM() ? "true" : "false") + "|" + (exIn.getBOMCharsetName() === null ? "null" : exIn.getBOMCharsetName()) + "|" + hex(readAll(exIn)));
  const incIn: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(all[i], "AB")), true, [all[i]]);
  page(names[i] + ".include", (incIn.hasBOM() ? "true" : "false") + "|" + (incIn.getBOMCharsetName() === null ? "null" : incIn.getBOMCharsetName()) + "|" + hex(readAll(incIn)));
}
const def1: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "AB")));
page("default", (def1.hasBOM() ? "true" : "false") + "|" + (def1.getBOMCharsetName() === null ? "null" : def1.getBOMCharsetName()) + "|" + hex(readAll(def1)));
const defInc1: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "AB")), true);
page("default_include", (defInc1.hasBOM() ? "true" : "false") + "|" + (defInc1.getBOMCharsetName() === null ? "null" : defInc1.getBOMCharsetName()) + "|" + hex(readAll(defInc1)));
const noBom1: BOMInputStream = new BOMInputStream(new ByteArrayInputStream([65, 66]), false);
page("no_bom", (noBom1.hasBOM() ? "true" : "false") + "|" + (noBom1.getBOMCharsetName() === null ? "null" : noBom1.getBOMCharsetName()) + "|" + hex(readAll(noBom1)));
const empty1: BOMInputStream = new BOMInputStream(new ByteArrayInputStream([]));
page("empty", (empty1.hasBOM() ? "true" : "false") + "|" + (empty1.getBOMCharsetName() === null ? "null" : empty1.getBOMCharsetName()) + "|" + String(empty1.read()) + "|" + String(empty1.read(new Array<number>(4).fill(0))));

// s2 多 BOM 与构造校验
scenario("s2_bom_multi_ctor_validation");
const multi: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_32BE, "XY")), false, [UTF_16LE, UTF_16BE, UTF_32LE, UTF_32BE]);
page("multi_32be", (multi.hasBOM() ? "true" : "false") + "|" + (multi.getBOMCharsetName() === null ? "null" : multi.getBOMCharsetName()) + "|" + hex(readAll(multi)));
const multi2: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_16BE, "XY")), false, [UTF_16LE, UTF_16BE, UTF_32LE, UTF_32BE]);
page("multi_16be", (multi2.hasBOM() ? "true" : "false") + "|" + (multi2.getBOMCharsetName() === null ? "null" : multi2.getBOMCharsetName()) + "|" + hex(readAll(multi2)));
try {
  new BOMInputStream(new ByteArrayInputStream([]), false, []);
  page("empty_boms", "no-exception");
} catch (error) {
  page("empty_boms", ex(error));
}
try {
  new BOMInputStream(new ByteArrayInputStream([]), false);
  page("empty_boms_include", "no-exception");
} catch (error) {
  page("empty_boms_include", ex(error));
}
const conf: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "Z")), false, [UTF_8, UTF_16LE]);
try {
  new BOMInputStream(new ByteArrayInputStream([])).hasBOM(UTF_16LE);
  page("hasBOM_unconfigured", "no-exception");
} catch (error) {
  page("hasBOM_unconfigured", ex(error));
}
page("hasBOM_utf8", conf.hasBOM(UTF_8) ? "true" : "false");
page("hasBOM_utf16le", conf.hasBOM(UTF_16LE) ? "true" : "false");
const idem: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_16LE, "Q")), false, [UTF_16LE]);
const g1: ByteOrderMark | null = idem.getBOM();
const g2: ByteOrderMark | null = idem.getBOM();
page("getBOM_identity", (g1 === g2 ? "true" : "false") + "|" + (g1 !== null ? g1.getCharsetName() : "null"));
const mixed: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "ABCDE")), false, [UTF_8, UTF_32BE, UTF_16BE]);
page("mixed_utf8", (mixed.hasBOM() ? "true" : "false") + "|" + (mixed.getBOMCharsetName() === null ? "null" : mixed.getBOMCharsetName()) + "|" + hex(readAll(mixed)));
const sameBytes: ByteOrderMark = new ByteOrderMark("X", [0xef, 0xbb, 0xbf]);
const alias: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "Z")), false, [UTF_8]);
page("hasBOM_alias_equal", alias.hasBOM(sameBytes) ? "true" : "false");

// s3 读重载
scenario("s3_read_overloads");
const data3: number[] = withBom(UTF_8, "ABCDEFGHIJ");
const r1: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(data3));
page("single_reads", hex(readAll(r1)));
const r2: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(data3));
const o2: ByteArrayOutputStream = new ByteArrayOutputStream();
const buf2: number[] = new Array<number>(4).fill(0);
let n3: number = 0;
while ((n3 = r2.read(buf2)) !== -1) {
  o2.write(buf2, 0, n3);
}
page("buf_reads", o2.size() + "|" + hex(o2.toByteArray()));
const r3: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(data3));
const o3: ByteArrayOutputStream = new ByteArrayOutputStream();
const buf3: number[] = new Array<number>(6).fill(0);
while ((n3 = r3.read(buf3, 1, 3)) !== -1) {
  o3.write(buf3, 1, n3);
}
page("range_reads", o3.size() + "|" + hex(o3.toByteArray()));
const inc3: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "AB")), true);
const small: number[] = new Array<number>(2).fill(0);
const c1: number = inc3.read(small);
page("include_small_1", c1 + "|" + hex(small));
const c2: number = inc3.read(small);
page("include_small_2", c2 + "|" + hex(small));
const c3: number = inc3.read();
page("include_small_3", String(c3));
const z: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(data3));
const zbuf: number[] = new Array<number>(4).fill(0);
page("zero_len", z.read(zbuf, 0, 0) + "|" + z.read());
const onlyBom: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(UTF_8.getBytes()));
page("only_bom", onlyBom.read() + "|" + onlyBom.read(new Array<number>(3).fill(0)));

// s4 mark/reset/skip/available/close
scenario("s4_mark_reset_skip_available_close");
const m1: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "ABCDEF")));
m1.mark(100);
const a1: number = m1.read();
const a2: number = m1.read();
m1.reset();
const a3: number = m1.read();
const a4: number = m1.read();
page("mark_reset_exclude", a1 + "," + a2 + "," + a3 + "," + a4 + "|" + hex(readAll(m1)));
const m2: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "ABCDE")), true);
m2.mark(100);
const b1: number = m2.read();
const b2: number = m2.read();
m2.reset();
const b3: number = m2.read();
page("mark_reset_include", b1 + "," + b2 + "," + b3 + "|" + hex(readAll(m2)));
const m3: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "ABCDE")));
const d1: number = m3.read();
m3.mark(10);
const d2: number = m3.read();
const d3: number = m3.read();
m3.reset();
const d4: number = m3.read();
page("mark_after_read", d1 + "," + d2 + "," + d3 + "," + d4 + "|" + hex(readAll(m3)));
const s1in: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "ABCDEF")), true);
page("skip_include_1", s1in.skip(1) + "|" + s1in.read());
page("skip_include_2", s1in.skip(2) + "|" + s1in.read());
page("skip_include_3", s1in.skip(100) + "|" + s1in.read());
const s2in: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "ABC")));
page("skip_exclude_zero", s2in.skip(0) + "|" + s2in.read());
page("skip_exclude_10", s2in.skip(10) + "|" + s2in.read());
const av1: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "ABCDE")));
page("available_before_bom", String(av1.available()));
av1.hasBOM();
page("available_after_bom", String(av1.available()));
const av2: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_8, "ABCDE")), true);
av2.hasBOM();
page("available_include_after_bom", av2.available() + "|" + hex(readAll(av2)));
const ts4: TrackStream = new TrackStream(withBom(UTF_8, "AB"));
const t4: BOMInputStream = new BOMInputStream(ts4);
page("markSupported", t4.markSupported() ? "true" : "false");
t4.mark(7);
page("mark_delegated", (ts4.markCalled ? "true" : "false") + "|" + ts4.lastMarkLimit);
t4.close();
page("close_delegated", ts4.closed ? "true" : "false");
const failClose: BOMInputStream = new BOMInputStream(new FailingStream(false, false, false, false, true));
try {
  failClose.close();
  page("close_throws", "no-exception");
} catch (error) {
  page("close_throws", ex(error));
}

// s5 Proxy 钩子
scenario("s5_proxy_hooks");
const p1: RecordingProxy = new RecordingProxy(new ByteArrayInputStream([97, 98, 99]));
page("read1_seq", p1.read() + "," + p1.read() + "," + p1.read() + "," + p1.read());
page("events_single", p1.events.toString());
const p2: RecordingProxy = new RecordingProxy(new ByteArrayInputStream([97, 98, 99, 100, 101, 102]));
const pb2: number[] = new Array<number>(2).fill(0);
const r21: number = p2.read(pb2);
page("read_buf", r21 + "|" + hex(pb2));
const pb3: number[] = new Array<number>(4).fill(0);
const r22: number = p2.read(pb3, 1, 2);
page("read_range", r22 + "|" + hex(pb3));
const r23: number = p2.read(pb3, 0, 0);
page("read_zero", String(r23));
page("events_buffer", p2.events.toString());
const ts5: TrackStream = new TrackStream([119, 120, 121, 122]);
const p3: RecordingProxy = new RecordingProxy(ts5);
page("available", String(p3.available()));
page("skip", String(p3.skip(2)));
p3.mark(5);
page("mark", "ok");
page("markSupported", p3.markSupported() ? "true" : "false");
p3.reset();
page("reset", "ok");
p3.close();
page("close_track", (ts5.closed ? "true" : "false") + "|" + (ts5.markCalled ? "true" : "false") + "|" + ts5.lastMarkLimit);
page("events_no_hooks", p3.events.toString());
const plain5: PlainProxy = new PlainProxy(new ByteArrayInputStream([111, 107]));
page("plain_read", plain5.read() + "|" + plain5.skip(1) + "|" + plain5.available());

// s6 Proxy IOException 路径
scenario("s6_proxy_io_exceptions");
const p6: PlainProxy = new PlainProxy(new FailingStream(true, true, true, true, true));
const buf6: number[] = new Array<number>(2).fill(0);
try {
  p6.read();
  page("plain.read", "no-exception");
} catch (error) {
  page("plain.read", ex(error));
}
try {
  p6.read(buf6);
  page("plain.readBuf", "no-exception");
} catch (error) {
  page("plain.readBuf", ex(error));
}
try {
  p6.read(buf6, 0, 2);
  page("plain.readRange", "no-exception");
} catch (error) {
  page("plain.readRange", ex(error));
}
try {
  p6.skip(1);
  page("plain.skip", "no-exception");
} catch (error) {
  page("plain.skip", ex(error));
}
try {
  p6.available();
  page("plain.available", "no-exception");
} catch (error) {
  page("plain.available", ex(error));
}
try {
  p6.reset();
  page("plain.reset", "no-exception");
} catch (error) {
  page("plain.reset", ex(error));
}
try {
  p6.close();
  page("plain.close", "no-exception");
} catch (error) {
  page("plain.close", ex(error));
}
const sw: RecordingProxy = new RecordingProxy(new FailingStream(true, true, true, true, true));
sw.swallow = true;
const sbuf: number[] = new Array<number>(2).fill(0);
page("swallow.read", sw.read() + "|" + sw.read(sbuf) + "|" + sw.read(sbuf, 0, 2));
page("swallow.skip", String(sw.skip(1)));
page("swallow.available", String(sw.available()));
sw.reset();
page("swallow.reset", "ok");
sw.close();
page("swallow.close", "ok");
page("swallow.events", sw.events.toString());
const rec: RecordingProxy = new RecordingProxy(new FailingStream(true, false, false, true, false));
rec.swallow = false;
try {
  rec.read();
  page("record.read", "no-exception");
} catch (error) {
  page("record.read", ex(error));
}
try {
  rec.reset();
  page("record.reset", "no-exception");
} catch (error) {
  page("record.reset", ex(error));
}
page("record.events", rec.events.toString());

// s7 SDK 排序分支
scenario("s7_sdk_sort_branch");
const four: ByteOrderMark[] = [UTF_16LE, UTF_16BE, UTF_32LE, UTF_32BE];
const stream32le: number[] = withBom(UTF_32LE, "AB");
Build.SDK_INT = 23;
const p23: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(stream32le), false, four);
page("sdk23_four", (p23.hasBOM() ? "true" : "false") + "|" + (p23.getBOMCharsetName() === null ? "null" : p23.getBOMCharsetName()) + "|" + hex(readAll(p23)));
const d23: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(stream32le));
page("sdk23_default", (d23.hasBOM() ? "true" : "false") + "|" + (d23.getBOMCharsetName() === null ? "null" : d23.getBOMCharsetName()) + "|" + hex(readAll(d23)));
Build.SDK_INT = 24;
const p24: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(stream32le), false, four);
page("sdk24_four", (p24.hasBOM() ? "true" : "false") + "|" + (p24.getBOMCharsetName() === null ? "null" : p24.getBOMCharsetName()) + "|" + hex(readAll(p24)));
const d24: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(stream32le));
page("sdk24_default", (d24.hasBOM() ? "true" : "false") + "|" + (d24.getBOMCharsetName() === null ? "null" : d24.getBOMCharsetName()) + "|" + hex(readAll(d24)));
const v24: BOMInputStream = new BOMInputStream(new ByteArrayInputStream(withBom(UTF_16LE, "CD")), false, four);
page("sdk24_varargs", (v24.hasBOM() ? "true" : "false") + "|" + (v24.getBOMCharsetName() === null ? "null" : v24.getBOMCharsetName()) + "|" + hex(readAll(v24)));

flush();
console.log(JSON.stringify(scenarios));
