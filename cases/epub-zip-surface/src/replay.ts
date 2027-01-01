// 与 harness/Main.java 的 6 个场景逐条对应。
// 平台替身：SeekableByteSource 用 Buffer 承载 Android ParcelFileDescriptor+Os；Inflater 用 node:zlib.inflateRawSync。
import { inflateRawSync } from "node:zlib";
import {
  AndroidZipEntry, AndroidZipFile, PfdHelper, ZipConstants, ZipEntryWrapper, ZipFileWrapper,
  setZipInflater, EOFException,
} from "./epubZip.ts";
import type { ByteStream, JdkZipEntryLike, JdkZipFileLike, SeekableByteSource, ZipInflater } from "./epubZip.ts";

const FIXTURE_HEX = "504b030414000000000083182250000000000000000000000000090000004d4554412d494e462f504b03041400000000008318225054995f930c0000000c000000160000004d4554412d494e462f636f6e7461696e65722e786d6c3c636f6e7461696e65722f3e504b030414000000080083182250db0706bd1f00000017010000110000004f454250532f636f6e74656e742e6f7066b329484cce4e4c4fb54bcacfcfd64dcecf2b49cd2bd11da11c1b7d58680000504b0304140000000000831822505528799a0800000008000000140000004f454250532f696d616765732f7069632e62696e000102fffe0a0d00504b030414000008080083182250192395230c0000000a000000100000006e6f7465732fe8afbbe688912e7478747bb277c1d3a57b15aa320b00504b0102140314000000000083182250000000000000000000000000090000000000000000000000ed41000000004d4554412d494e462f504b010214031400000000008318225054995f930c0000000c0000001600000000000000000000008001270000004d4554412d494e462f636f6e7461696e65722e786d6c504b0102140314000000080083182250db0706bd1f000000170100001100000000000000000000008001670000004f454250532f636f6e74656e742e6f7066504b01021403140000000000831822505528799a08000000080000001400000000000000000000008001b50000004f454250532f696d616765732f7069632e62696e504b0102140314000008080083182250192395230c0000000a0000001000000000000000000000008001ef0000006e6f7465732fe8afbbe688912e747874504b050600000000050005003a010000290100000000";

interface Page { text: string }
interface Scenario { scenario: string; pages: Page[] }
const scenarios: Scenario[] = [];
let rows: string[] = [];
let current: string = "";

function flush(): void {
  if (current === "") return;
  scenarios.push({ scenario: current, pages: rows.map((text: string): Page => ({ text })) });
  rows = [];
}
function scenario(name: string): void {
  flush();
  current = name;
}
function page(label: string, value: string | null): void {
  rows.push(label + "=" + (value === null ? "<null>" : value));
}

const inflater: ZipInflater = {
  inflateRaw: (compressed: number[]): number[] => Array.from(inflateRawSync(Buffer.from(compressed))),
};
setZipInflater(inflater);

class BufferSource implements SeekableByteSource {
  private data: Buffer;
  private pos: number = 0;
  constructor(bytes: number[]) {
    this.data = Buffer.from(bytes);
  }
  lseek(offset: number, whence: number): number {
    if (whence === 0) this.pos = offset;
    else if (whence === 1) this.pos = this.pos + offset;
    else if (whence === 2) this.pos = this.data.length + offset;
    return this.pos;
  }
  fstatSize(): number {
    return this.data.length;
  }
  readBytes(bytes: number[], offset: number, length: number): number {
    if (this.pos >= this.data.length) return -1;
    const n: number = Math.min(length, this.data.length - this.pos);
    for (let i: number = 0; i < n; i++) {
      bytes[offset + i] = this.data[this.pos + i] & 0xff;
    }
    this.pos += n;
    return n;
  }
  close(): void {
    this.pos = this.data.length;
  }
}

function hexToBytes(hex: string): number[] {
  const out: number[] = [];
  for (let i: number = 0; i < hex.length; i += 2) {
    out.push(parseInt(hex.substring(i, i + 2), 16));
  }
  return out;
}
function toHex(bytes: number[]): string {
  let out: string = "";
  for (const x of bytes) {
    const s: string = (x & 0xff).toString(16);
    out += s.length < 2 ? "0" + s : s;
  }
  return out;
}
function readStream(stream: ByteStream): number[] {
  return stream.readAll();
}
function errName(fn: () => void): string {
  try {
    fn();
    return "no-exception";
  } catch (e) {
    return (e as Error).name;
  }
}
function errNameMsg(fn: () => void): string {
  try {
    fn();
    return "no-exception";
  } catch (e) {
    const err = e as Error;
    return err.name + ":" + err.message;
  }
}
function entryDesc(e: AndroidZipEntry): string {
  return e.getName() + "|" + String(e.getMethod()) + "|" + String(e.getSize()) + "|" + String(e.getCompressedSize())
    + "|" + String(e.getCrc()) + "|dir=" + String(e.isDirectory()) + "|nameLen=" + String(e.getNameLen())
    + "|comment=" + String(e.getComment());
}
function entryRows(entries: AndroidZipEntry[]): string {
  const list: string[] = [];
  for (const e of entries) list.push(entryDesc(e));
  list.sort();
  return list.join(";");
}

class JdkZipEntryStandin implements JdkZipEntryLike {
  private nameValue: string;
  private sizeValue: number;
  private dirValue: boolean;
  constructor(name: string, size: number, dir: boolean) {
    this.nameValue = name;
    this.sizeValue = size;
    this.dirValue = dir;
  }
  isDirectory(): boolean { return this.dirValue; }
  getName(): string { return this.nameValue; }
  getSize(): number { return this.sizeValue; }
}

class JdkZipFileStandin implements JdkZipFileLike {
  private inner: AndroidZipFile;
  private nameValue: string = "fixture.zip";
  constructor(bytes: number[]) {
    this.inner = new AndroidZipFile(new BufferSource(bytes), this.nameValue);
  }
  getName(): string { return this.nameValue; }
  getComment(): string | null { return null; }
  getEntry(name: string): JdkZipEntryLike | null {
    const e = this.inner.getEntry(name);
    return e === null ? null : new JdkZipEntryStandin(e.getName(), e.getSize(), e.isDirectory());
  }
  entries(): JdkZipEntryLike[] {
    const out: JdkZipEntryLike[] = [];
    for (const e of (this.inner.entries() as AndroidZipEntry[])) {
      out.push(new JdkZipEntryStandin(e.getName(), e.getSize(), e.isDirectory()));
    }
    return out;
  }
  getInputStream(entry: JdkZipEntryLike): ByteStream {
    const e = this.inner.getEntry(entry.getName());
    return this.inner.getInputStream(e as AndroidZipEntry);
  }
  close(): void { this.inner.close(); }
}

const fixtureBytes: number[] = hexToBytes(FIXTURE_HEX);

// s1
scenario("s1_entries_and_close");
const zf = new AndroidZipFile(new BufferSource(fixtureBytes), "fixture.zip");
page("size", String(zf.size()));
page("entries", entryRows(zf.entries() as AndroidZipEntry[]));
page("get.container", entryDesc(zf.getEntry("META-INF/container.xml") as AndroidZipEntry));
page("get.dir", entryDesc(zf.getEntry("META-INF/") as AndroidZipEntry));
page("get.missing.isNull", String(zf.getEntry("missing") === null));
const u = zf.getEntry("notes/读我.txt") as AndroidZipEntry;
page("get.utf8Name", u.getName() + "|" + String(u.getSize()) + "|" + String(u.getMethod()));
const p1 = zf.getEntry("OEBPS/images/pic.bin") as AndroidZipEntry;
p1.setSize(999);
const p2 = zf.getEntry("OEBPS/images/pic.bin") as AndroidZipEntry;
page("clone.originalSize", String(p2.getSize()));
zf.close();
page("closed.size", errName(() => { zf.size(); }));
page("closed.getEntry", errName(() => { zf.getEntry("META-INF/container.xml"); }));
page("closed.entries", errName(() => { zf.entries(); }));

// s2
scenario("s2_streams");
const zf2 = new AndroidZipFile(new BufferSource(fixtureBytes), "fixture.zip");
page("stored.container", toHex(readStream(zf2.getInputStream(zf2.getEntry("META-INF/container.xml") as AndroidZipEntry))));
page("deflated.opf", toHex(readStream(zf2.getInputStream(zf2.getEntry("OEBPS/content.opf") as AndroidZipEntry))));
page("deflated.utf8", toHex(readStream(zf2.getInputStream(zf2.getEntry("notes/读我.txt") as AndroidZipEntry))));
page("stored.bin", toHex(readStream(zf2.getInputStream(zf2.getEntry("OEBPS/images/pic.bin") as AndroidZipEntry))));
page("stored.bin.singleByte", toHex(readStream(zf2.getInputStream(zf2.getEntry("OEBPS/images/pic.bin") as AndroidZipEntry))));
page("dir.streamLen", String(readStream(zf2.getInputStream(zf2.getEntry("META-INF/") as AndroidZipEntry)).length));
page("missing.stream", errName(() => { zf2.getInputStream(new AndroidZipEntry("nope", 4)); }));
zf2.close();

// s3
scenario("s3_errors");
const notZipBytes: number[] = Array.from(Buffer.from("hello", "utf-8"));
const bad = new AndroidZipFile(new BufferSource(notZipBytes), "fixture.zip");
page("notZip.size", String(bad.size()));
page("notZip.entriesNull", String(bad.entries() === null));
page("notZip.getEntryNull", String(bad.getEntry("x") === null));
const corrupt: number[] = fixtureBytes.slice();
corrupt[39] = 0x58;
const zf3 = new AndroidZipFile(new BufferSource(corrupt), "corrupt.zip");
page("badLocalSig", errName(() => { zf3.getInputStream(zf3.getEntry("META-INF/container.xml") as AndroidZipEntry); }));
const zf3b = new AndroidZipFile(new BufferSource(fixtureBytes), "fixture.zip");
page("unknownEntry", errName(() => { zf3b.getInputStream(new AndroidZipEntry("nope", 4)); }));
zf3b.close();
page("closedStream", errName(() => { zf3b.getInputStream(new AndroidZipEntry("x", 1)); }));

// s4
scenario("s4_pfd_helper");
const pfd = new BufferSource(Array.from(Buffer.from("ABCDEFGHIJ", "utf-8")));
page("length", String(PfdHelper.length(pfd)));
page("read1", String(PfdHelper.readByte(pfd)));
const buf3: number[] = [0, 0, 0];
page("read3.count", String(PfdHelper.read(pfd, buf3, 0, 3)));
page("read3.hex", toHex(buf3));
page("pointer.afterRead3", String(PfdHelper.getFilePointer(pfd)));
page("skip2", String(PfdHelper.skipBytes(pfd, 2)));
page("pointer.afterSkip", String(PfdHelper.getFilePointer(pfd)));
const buf4: number[] = [0, 0, 0, 0];
PfdHelper.readFully(pfd, buf4, 0, 4);
page("readFully4.hex", toHex(buf4));
PfdHelper.seek(pfd, 3);
page("pointer.afterSeek", String(PfdHelper.getFilePointer(pfd)));
const buf2: number[] = [0, 0];
page("read2.count", String(PfdHelper.readFull(pfd, buf2)));
page("read2.hex", toHex(buf2));
PfdHelper.seek(pfd, 8);
page("readFully.eof", errName(() => { PfdHelper.readFully(pfd, [0, 0, 0, 0], 0, 4); }));
pfd.close();

// s5
scenario("s5_wrappers");
const zw = new AndroidZipFile(new BufferSource(fixtureBytes), "fixture.zip");
const wA = new ZipFileWrapper(zw);
page("android.nameMatches", String(wA.getName() === zw.getName()));
page("android.commentIsName", String(wA.getComment() === wA.getName()));
const wEntries: string[] = [];
const enA = wA.entries() as Object[];
for (const o of enA) {
  const ae = o as AndroidZipEntry;
  wEntries.push(ae.getName() + "|" + String(ae.getSize()) + "|" + String(ae.isDirectory()));
}
wEntries.sort();
page("android.entries", wEntries.join(";"));
const got = wA.getEntry("OEBPS/images/pic.bin") as ZipEntryWrapper;
page("android.getEntry", (got.getName() as string) + "|" + String(got.getSize()) + "|" + String(got.getAndroidZipEntry() !== null));
page("android.stream", toHex(readStream(wA.getInputStream(got))));
page("android.missingNull", String(wA.getEntry("missing") === null));
wA.close();
page("android.closed", errName(() => { wA.getEntry("META-INF/"); }));
page("entryWrapper.badType", errNameMsg(() => { new ZipEntryWrapper(new Object()); }));
page("fileWrapper.nullArg", errNameMsg(() => { new ZipFileWrapper(null); }));
const jzf = new JdkZipFileStandin(fixtureBytes);
const wJ = new ZipFileWrapper(jzf);
page("jdk.nameMatches", String(wJ.getName() === jzf.getName()));
page("jdk.commentNull", String(wJ.getComment() === null));
const wEntriesJ: string[] = [];
const enJ = wJ.entries() as Object[];
for (const o of enJ) {
  const je = o as JdkZipEntryLike;
  wEntriesJ.push(je.getName() + "|" + String(je.getSize()) + "|" + String(je.isDirectory()));
}
wEntriesJ.sort();
page("jdk.entries", wEntriesJ.join(";"));
const gotJ = wJ.getEntry("notes/读我.txt") as ZipEntryWrapper;
page("jdk.getEntry", (gotJ.getName() as string) + "|" + String(gotJ.getSize()) + "|" + String(gotJ.getZipEntry() !== null));
page("jdk.stream", toHex(readStream(wJ.getInputStream(gotJ))));
wJ.close();
jzf.close();

// s6
scenario("s6_entry_unit");
const e = new AndroidZipEntry("abc.txt", 7);
page("defaults", e.getName() + "|" + String(e.getNameLen()) + "|" + String(e.getSize()) + "|" + String(e.getCompressedSize()) + "|" + String(e.getCrc()) + "|" + String(e.getMethod()) + "|" + String(e.getComment()) + "|" + String(e.getExtra()) + "|" + String(e.isDirectory()));
page("toString", e.toString());
page("hashCode", String(e.hashCode()));
e.setSize(5);
e.setCompressedSize(3);
e.setCrc(123);
e.setMethod(8);
e.setComment("cmt");
e.setExtra([1, 2, 3]);
page("afterSet", String(e.getSize()) + "|" + String(e.getCompressedSize()) + "|" + String(e.getCrc()) + "|" + String(e.getMethod()) + "|" + String(e.getComment()) + "|" + toHex(e.getExtra() as number[]));
e.setExtra(null);
page("extraNull", String(e.getExtra() === null));
const e2 = new AndroidZipEntry("dir/", 4);
page("dir", String(e2.isDirectory()));
const e3 = e.clone();
e3.setSize(77);
page("cloneIndependent", String(e.getSize()) + "|" + String(e3.getSize()));
page("badMethod", errName(() => { e.setMethod(5); }));
page("negSize", errName(() => { e.setSize(-1); }));
page("bigSize", errName(() => { e.setSize(0x100000000); }));
page("bigCrc", errName(() => { e.setCrc(0x100000000); }));
page("bigExtra", errName(() => { e.setExtra(new Array(65536).fill(0)); }));
page("bigNameLen", errNameMsg(() => { new AndroidZipEntry("x", 65536); }));

flush();
process.stdout.write(JSON.stringify(scenarios));
