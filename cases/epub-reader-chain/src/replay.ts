// 与 harness/Main.java 的 6 个场景逐条对应。
// 平台替身：XML 走 src/xml.ts 注入；zip 解压走 node:zlib.inflateRawSync 注入；
// java.util.zip.ZipInputStream / ZipFile 由 FixtureZipStream / JdkZipFileStandin（基于 epubZip 转写）承载。
import { inflateRawSync } from "node:zlib";
import { EpubReader, LazyResource } from "./epubReader.ts";
import { EpubBook, Resources, Resource, MediaTypes } from "./epubDomain.ts";
import { setXmlDocumentParser } from "./epubXmlBridge.ts";
import { AndroidZipFile, ZipFileWrapper, setZipInflater } from "./epubZip.ts";
import type { ByteStream, JdkZipEntryLike, JdkZipFileLike, SeekableByteSource, ZipInflater } from "./epubZip.ts";
import type { StreamZipEntry, ZipInputStreamLike } from "./epubReaderTypes.ts";
import type { DomDocument } from "./epubDomUtil.ts";
import { parseXml } from "./xml.ts";

setXmlDocumentParser({ parse: (text: string): DomDocument => parseXml(text) });
const inflater: ZipInflater = {
  inflateRaw: (compressed: number[]): number[] => Array.from(inflateRawSync(Buffer.from(compressed))),
};
setZipInflater(inflater);

const EPUB2_HEX = "504b0304140000000000831822506f61ab2c1400000014000000080000006d696d65747970656170706c69636174696f6e2f657075622b7a6970504b03041400000008008318225047a0c0e892000000c8000000160000004d4554412d494e462f636f6e7461696e65722e786d6c4dcdb10ec2300c04d05f89b2a21258a3a6031233487c81495d88486c2b7151f97b440760bbe1ee5d1f99141261354fac2d3105bbdfeeac594aa616ec5cc933b4d43c41c1e6357a16a491e35c90d4af35ff45ecd057669d52c6f68b669a73ee04f41eece978385fdc6780a45b96c99a8263824e5f82c182484e11343139c6abb44e203ee0869ba564eb86defdf92bb3fe0e6f504b03041400000008008318225085d640bc66010000fa020000110000004f454250532f636f6e74656e742e6f70669d92cf6ee4200cc65f0571ad264c72a91411a4b60fb1670a4ee29618963833e9dbaf42e68f66777be90dfbb37ffe0ce864dda71d40ac53a0b99323736a953a9fcf15fad457310faa391e9f554cbd1427c83346ea64531da558087f2f70400fc4d823e44e2ee8a5d113b0f596ed0e6dbdbb71d39243617aa720c004c4b3aaab5a49a3bd6b193980791b2d92788df153ab5b72935d06cb319b97800ec4af8c0cb9945c85ade86e47a0bf385a32b538bf53eb36f4a12e4df7c2d2172c0d8b1dc00015f9166b75ddc7e8c912f630b3d1c83095016eaca51833f4dbd126865c57ebc8539062028ff6c05f093a69530ae82c632455e4a7750a523d809abf40cdcf40e4d62b88a3ab4af82de1e0f99ddcfaaf9b78bab98927c8d5471a1e3138d901d44782616b54f7ab991312088e6eb7b24333f402fd65bbfa3aea21db481190c0e64e522ccc42327a58d083d1197ac8400ec46ea0f892a2fc8f4ebeedd17f5f62635d20eaf2e1cd1f504b0304140000000800831822505967384ca2000000220100000d0000004f454250532f746f632e6e63788d8fc10ac23010447f25c4b3ddb6a2a824fd02450ffe404c830db49bd02c4df4eba5ad20d88ba71966967d8c409d58ea5a0c923744fe081063cc6a65c33373fd035e9bc37e07659e6f017502ce06d307eb50f2315b17bc12a886b3f2935e9d4562b6961cfda73aa9bb692b412651754123607202be9576480689855e4bae1be5c9f445961aea5a0ef3e5f477412897845b747f12ca99b022e77f28a39d068d8bab37504b0304140000000800831822501fdc2f483c00000041000000140000004f454250532f63686170746572312e7868746d6cb3c928c9cdb1b349ca4fa9b4b3c930b473ce482c28492d52f0cf4bb5d1cf30b4b329b0f348cdc9c95748ce48ccccd3b3d12fb0b3d187a8d6076b0500504b030414000000000083182250e9fe73373900000039000000140000004f454250532f63686170746572322e7868746d6c3c68746d6c3e3c626f64793e3c68313e436861707465722054776f3c2f68313e3c703e4279652e3c2f703e3c2f626f64793e3c2f68746d6c3e504b030414000000000083182250c2f8d38606000000060000000f0000004f454250532f636f7665722e6a7067ffd8ffe00010504b01021403140000000000831822506f61ab2c14000000140000000800000000000000000000008001000000006d696d6574797065504b010214031400000008008318225047a0c0e892000000c800000016000000000000000000000080013a0000004d4554412d494e462f636f6e7461696e65722e786d6c504b010214031400000008008318225085d640bc66010000fa0200001100000000000000000000008001000100004f454250532f636f6e74656e742e6f7066504b01021403140000000800831822505967384ca2000000220100000d00000000000000000000008001950200004f454250532f746f632e6e6378504b01021403140000000800831822501fdc2f483c000000410000001400000000000000000000008001620300004f454250532f63686170746572312e7868746d6c504b0102140314000000000083182250e9fe733739000000390000001400000000000000000000008001d00300004f454250532f63686170746572322e7868746d6c504b0102140314000000000083182250c2f8d38606000000060000000f000000000000000000000080013b0400004f454250532f636f7665722e6a7067504b05060000000007000700b50100006e0400000000";
const EPUB3_HEX = "504b0304140000000000831822506f61ab2c1400000014000000080000006d696d65747970656170706c69636174696f6e2f657075622b7a6970504b03041400000008008318225047a0c0e892000000c8000000160000004d4554412d494e462f636f6e7461696e65722e786d6c4dcdb10ec2300c04d05f89b2a21258a3a6031233487c81495d88486c2b7151f97b440760bbe1ee5d1f99141261354fac2d3105bbdfeeac594aa616ec5cc933b4d43c41c1e6357a16a491e35c90d4af35ff45ecd057669d52c6f68b669a73ee04f41eece978385fdc6780a45b96c99a8263824e5f82c182484e11343139c6abb44e203ee0869ba564eb86defdf92bb3fe0e6f504b030414000000080083182250806820b52001000038020000110000004f454250532f636f6e74656e742e6f70668d92c16ec3200c865f05719d129af53029225cf60ebb5370126be050e2b4d9db4f254dbb1d26ed86f9fd7fbf2d5927eb3eed00628d81e64e8ecca955ea7abdd6e8535f4f7950af87c39b9a522fc505f28c1375f2581fa45808cf0b54e881187b84dcc905bd343a025b6fd96ed0d6bb07372d3914a6770a0244209e5553374a1aed5dcbc801ccfb6891c4c751abc7d74d7ce608f4f7a825538bf3895a77f3549be5d9587cc1d2b0d8010c50911fb556fba046474bd8c3cc4623432c016e6ca41833f4b7a74d0cb9a9d79163902282475bf157824eda94023acb38912af2cb1a83543f40642f3b88ece5ff0c91f2942033c2bc417e41ddba4379727529ff44569e4fe4d67d32f5dc764e482078721b710bc8d00bf4f7cd9be2287d46abfbb9986f504b03041400000008008318225081641503aa000000110100000f0000004f454250532f6e61762e7868746d6c758e410e82301045afd2d43d23b0309061361ec08589fb02d59294b68191eaed4de9c2b87037f979efcf47c3b315afd9bab5938639b40031c622d6855f1e50364d03afc4c80cb53a3cfb1f721ac37d67abe3f1043eac92d0683512f2c4561323e40321c7bd1fdf844e6d2275b5fc0eba93ec0749e82da19d0895308bbe7772302ab05eca224fa05b2dce391217a711142124febf7358ab5dbbea8127efbe0aa45fe0d446087911249e3e504b0304140000000000831822505967384c22010000220100000d0000004f454250532f746f632e6e63783c6e637820786d6c6e733d22687474703a2f2f7777772e64616973792e6f72672f7a333938362f323030352f6e63782f222076657273696f6e3d22323030352d31223e3c6e61764d61703e3c6e6176506f696e742069643d226e7031223e3c6e61764c6162656c3e3c746578743e4f6e653c2f746578743e3c2f6e61764c6162656c3e3c636f6e74656e74207372633d2263686170746572312e7868746d6c222f3e3c2f6e6176506f696e743e3c6e6176506f696e742069643d226e7032223e3c6e61764c6162656c3e3c746578743e54776f3c2f746578743e3c2f6e61764c6162656c3e3c636f6e74656e74207372633d2263686170746572322e7868746d6c23746f70222f3e3c2f6e6176506f696e743e3c2f6e61764d61703e3c2f6e63783e504b0304140000000800831822501fdc2f483c00000041000000140000004f454250532f63686170746572312e7868746d6cb3c928c9cdb1b349ca4fa9b4b3c930b473ce482c28492d52f0cf4bb5d1cf30b4b329b0f348cdc9c95748ce48ccccd3b3d12fb0b3d187a8d6076b0500504b01021403140000000000831822506f61ab2c14000000140000000800000000000000000000008001000000006d696d6574797065504b010214031400000008008318225047a0c0e892000000c800000016000000000000000000000080013a0000004d4554412d494e462f636f6e7461696e65722e786d6c504b0102140314000000080083182250806820b520010000380200001100000000000000000000008001000100004f454250532f636f6e74656e742e6f7066504b010214031400000008008318225081641503aa000000110100000f000000000000000000000080014f0200004f454250532f6e61762e7868746d6c504b01021403140000000000831822505967384c22010000220100000d00000000000000000000008001260300004f454250532f746f632e6e6378504b01021403140000000800831822501fdc2f483c000000410000001400000000000000000000008001730400004f454250532f63686170746572312e7868746d6c504b0506000000000600060073010000e10400000000";
const CONTAINER_XML = "<container version=\"1.0\" xmlns=\"urn:oasis:names:tc:opendocument:xmlns:container\"><rootfiles><rootfile full-path=\"OEBPS/content.opf\" media-type=\"application/oebps-package+xml\"/></rootfiles></container>";
const OPF2 = "<package xmlns=\"http://www.idpf.org/2007/opf\" version=\"2.0\" unique-identifier=\"uid\"><metadata xmlns:dc=\"http://purl.org/dc/elements/1.1/\"><dc:title>Chain Book</dc:title><dc:creator>Alice Writer</dc:creator><dc:identifier id=\"uid\">urn:isbn:chain-1</dc:identifier><dc:language>en</dc:language></metadata><manifest><item id=\"ch1\" href=\"chapter1.xhtml\" media-type=\"application/xhtml+xml\"/><item id=\"ch2\" href=\"chapter2.xhtml\" media-type=\"application/xhtml+xml\"/><item id=\"ncx\" href=\"toc.ncx\" media-type=\"application/x-dtbncx+xml\"/><item id=\"cov\" href=\"cover.jpg\" media-type=\"image/jpeg\"/></manifest><spine toc=\"ncx\"><itemref idref=\"ch1\"/><itemref idref=\"ch2\" linear=\"no\"/></spine><guide><reference type=\"cover\" title=\"Cover\" href=\"chapter1.xhtml\"/></guide></package>";
const NCX2 = "<ncx xmlns=\"http://www.daisy.org/z3986/2005/ncx/\" version=\"2005-1\"><navMap><navPoint id=\"np1\"><navLabel><text>One</text></navLabel><content src=\"chapter1.xhtml\"/></navPoint><navPoint id=\"np2\"><navLabel><text>Two</text></navLabel><content src=\"chapter2.xhtml#top\"/></navPoint></navMap></ncx>";
const CH1 = "<html><body><h1>Chapter One</h1><p>Hello chain.</p></body></html>";
const CH2 = "<html><body><h1>Chapter Two</h1><p>Bye.</p></body></html>";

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
function javaStr(v: string | null | undefined): string {
  return v === null || v === undefined ? "null" : v;
}
function hexToBytes(hex: string): number[] {
  const out: number[] = [];
  for (let i: number = 0; i < hex.length; i += 2) {
    out.push(parseInt(hex.substring(i, i + 2), 16));
  }
  return out;
}

class BufferSource implements SeekableByteSource {
  private data: Buffer;
  private pos: number = 0;
  constructor(bytes: number[]) { this.data = Buffer.from(bytes); }
  lseek(offset: number, whence: number): number {
    if (whence === 0) this.pos = offset;
    else if (whence === 1) this.pos = this.pos + offset;
    else if (whence === 2) this.pos = this.data.length + offset;
    return this.pos;
  }
  fstatSize(): number { return this.data.length; }
  readBytes(bytes: number[], offset: number, length: number): number {
    if (this.pos >= this.data.length) return -1;
    const n: number = Math.min(length, this.data.length - this.pos);
    for (let i: number = 0; i < n; i++) bytes[offset + i] = this.data[this.pos + i] & 0xff;
    this.pos += n;
    return n;
  }
  close(): void { this.pos = this.data.length; }
}

function makeAndroidFile(bytes: number[]): AndroidZipFile {
  return new AndroidZipFile(new BufferSource(bytes), "fixture.epub");
}

class JdkZipEntryStandin implements JdkZipEntryLike {
  private nameValue: string;
  private sizeValue: number;
  private dirValue: boolean;
  constructor(name: string, size: number, dir: boolean) {
    this.nameValue = name; this.sizeValue = size; this.dirValue = dir;
  }
  isDirectory(): boolean { return this.dirValue; }
  getName(): string { return this.nameValue; }
  getSize(): number { return this.sizeValue; }
}

class JdkZipFileStandin implements JdkZipFileLike {
  private inner: AndroidZipFile;
  private nameValue: string = "fixture.epub";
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
    const es = this.inner.entries() as AndroidZipEntryList;
    for (const e of es) out.push(new JdkZipEntryStandin(e.getName(), e.getSize(), e.isDirectory()));
    return out;
  }
  getInputStream(entry: JdkZipEntryLike): ByteStream {
    const e = this.inner.getEntry(entry.getName());
    return this.inner.getInputStream(e as AndroidZipEntryLike);
  }
  close(): void { this.inner.close(); }
}

type AndroidZipEntryList = AndroidZipEntryLike[];
type AndroidZipEntryLike = ReturnType<AndroidZipFile["getEntry"]>;

class StreamEntryImpl implements StreamZipEntry {
  private nameValue: string;
  private dirValue: boolean;
  constructor(name: string, dir: boolean) { this.nameValue = name; this.dirValue = dir; }
  getName(): string { return this.nameValue; }
  isDirectory(): boolean { return this.dirValue; }
}

class FixtureZipStream implements ZipInputStreamLike {
  private inner: AndroidZipFile;
  private entries: ReturnType<AndroidZipFile["entries"]>;
  private idx: number = -1;
  private currentName: string = "";
  constructor(bytes: number[]) {
    this.inner = new AndroidZipFile(new BufferSource(bytes), "fixture.epub");
    this.entries = this.inner.entries();
  }
  getNextEntry(): StreamZipEntry | null {
    this.idx += 1;
    const list = this.entries as AndroidZipEntryList;
    if (this.idx >= list.length) return null;
    const e = list[this.idx];
    this.currentName = e.getName();
    return new StreamEntryImpl(e.getName(), e.isDirectory());
  }
  readEntryBytes(): number[] {
    const e = this.inner.getEntry(this.currentName);
    return this.inner.getInputStream(e as AndroidZipEntryLike).readAll();
  }
  closeEntry(): void {
  }
}

function res(resources: Resources, href: string, text: string): void {
  resources.add(Resource.ofDataHref(text, href));
}

function directResources(withContainer: boolean, withMimetype: boolean): Resources {
  const r: Resources = new Resources();
  if (withMimetype) res(r, "mimetype", "application/epub+zip");
  if (withContainer) res(r, "META-INF/container.xml", CONTAINER_XML);
  res(r, "OEBPS/content.opf", OPF2);
  res(r, "OEBPS/toc.ncx", NCX2);
  res(r, "OEBPS/chapter1.xhtml", CH1);
  res(r, "OEBPS/chapter2.xhtml", CH2);
  res(r, "OEBPS/cover.jpg", "not-a-real-jpeg");
  res(r, "extra.txt", "hello extra");
  return r;
}

function tocRows(book: EpubBook): string {
  const out: string[] = [];
  collectToc(book.getTableOfContents().getTocReferences(), 0, out);
  return out.join(";");
}
function collectToc(refs, depth: number, out: string[]): void {
  for (const r of refs) {
    const resource = r.getResource();
    out.push(String(depth) + "|" + javaStr(r.getTitle()) + "|frag=" + javaStr(r.getFragmentId()) + "|href=" + (resource === null ? "<null>" : resource.getHref() as string) + "|children=" + String(r.getChildren().length));
    collectToc(r.getChildren(), depth + 1, out);
  }
}
function guideRows(book: EpubBook): string {
  const out: string[] = [];
  for (const gr of book.getGuide().getReferences()) {
    const r = gr.getResource();
    out.push(javaStr(gr.getType()) + "|" + javaStr(gr.getTitle()) + "|frag=" + javaStr(gr.getFragmentId()) + "|complete=" + javaStr(gr.getCompleteHref()) + "|res=" + (r === null ? "<null>" : r.getHref() as string));
  }
  return out.join(";");
}
function className(r: Resource): string {
  return r instanceof LazyResource ? "LazyResource" : "Resource";
}
function resourceRows(book: EpubBook): string {
  const out: string[] = [];
  for (const r of book.getResources().getAll()) {
    const m = r.getMediaType();
    const mt = m === null ? "<null>" : (m.getName() === null ? "<null>" : m.getName() as string);
    out.push(javaStr(r.getHref()) + "|" + javaStr(r.getId()) + "|" + mt + "|" + javaStr(r.getProperties()) + "|" + className(r));
  }
  out.sort();
  return out.join(";");
}
function spineRows(book: EpubBook): string {
  const out: string[] = [];
  for (const sr of book.getSpine().getSpineReferences()) {
    out.push(javaStr((sr.getResource() as Resource).getHref()) + "|linear=" + String(sr.isLinear()));
  }
  return out.join(";");
}
function describeBook(prefix: string, book: EpubBook): void {
  page(prefix + "version", book.getVersion());
  page(prefix + "isEpub3", String(book.isEpub3()));
  page(prefix + "title", book.getTitle());
  page(prefix + "language", book.getMetadata().getLanguage());
  const authors: string[] = [];
  for (const a of book.getMetadata().getAuthors()) {
    authors.push(javaStr(a.getFirstname()) + "," + javaStr(a.getLastname()) + "," + javaStr(a.getRelator().getCode()));
  }
  page(prefix + "authors", authors.join(";"));
  if (book.getMetadata().isAutoGeneratedId()) {
    page(prefix + "identifiers", "<auto-generated>");
  } else {
    const ids: string[] = [];
    for (const id of book.getMetadata().getIdentifiers()) {
      ids.push(javaStr(id.getScheme()) + ":" + javaStr(id.getValue()) + ":" + String(id.isBookId()));
    }
    page(prefix + "identifiers", ids.join(";"));
  }
  page(prefix + "resourceCount", String(book.getResources().size()));
  page(prefix + "resources", resourceRows(book));
  page(prefix + "spine", spineRows(book));
  const toc = book.getSpine().getTocResource();
  page(prefix + "tocResource", toc === null ? "<null>" : javaStr(toc.getHref()));
  page(prefix + "guide", guideRows(book));
  const cover = book.getCoverPage();
  page(prefix + "coverPage", cover === null ? "<null>" : javaStr(cover.getHref()));
  const coverImg = book.getCoverImage();
  page(prefix + "coverImage", coverImg === null ? "<null>" : javaStr(coverImg.getHref()));
  page(prefix + "toc", tocRows(book));
  const opf = book.getOpfResource();
  page(prefix + "opfResource", opf === null ? "<null>" : javaStr(opf.getHref()));
  const ncx = book.getNcxResource();
  page(prefix + "ncxResource", ncx === null ? "<null>" : javaStr(ncx.getHref()));
}
function chapterState(prefix: string, book: EpubBook, href: string): void {
  const ch = book.getResources().getByHref(href);
  if (ch === null) { page(prefix + "chapter", "<null>"); return; }
  const before = ch instanceof LazyResource ? String(ch.isInitialized()) : "n/a";
  const data = ch.getData();
  const after = ch instanceof LazyResource ? String(ch.isInitialized()) : "n/a";
  page(prefix + "chapter", className(ch) + "|before=" + before + "|after=" + after + "|text=" + javaStr(data));
}

const epub2: number[] = hexToBytes(EPUB2_HEX);
const epub3: number[] = hexToBytes(EPUB3_HEX);
const reader: EpubReader = new EpubReader();

// s1
scenario("s1_lazy_all");
const az1 = makeAndroidFile(epub2);
const b1 = reader.readEpubLazy(az1, "UTF-8");
describeBook("s1.", b1);
chapterState("s1.", b1, "OEBPS/chapter1.xhtml");
az1.close();

// s2
scenario("s2_zip_stream");
const b2 = reader.readEpubZipStream(new FixtureZipStream(epub2), "UTF-8");
describeBook("s2.", b2);
chapterState("s2.", b2, "OEBPS/chapter1.xhtml");

// s3
scenario("s3_zipfile_jdk");
const b3 = reader.readEpubZipFile(new JdkZipFileStandin(epub2), "UTF-8");
describeBook("s3.", b3);
chapterState("s3.", b3, "OEBPS/chapter1.xhtml");

// s4
scenario("s4_lazy_subset");
const az4 = makeAndroidFile(epub2);
const b4 = reader.readEpubLazy(az4, "UTF-8", [MediaTypes.XHTML]);
describeBook("s4.", b4);
chapterState("s4.", b4, "OEBPS/chapter1.xhtml");
az4.close();

// s5
scenario("s5_resources_paths");
const r5a = directResources(true, true);
const b5a = reader.readEpub(r5a);
describeBook("s5a.", b5a);
chapterState("s5a.", b5a, "OEBPS/chapter1.xhtml");
page("s5a.remainingInput", r5a.getAllHrefs().slice().sort().join(","));
page("s5a.mimetypeRemoved", String(r5a.getByHref("mimetype") === null));
page("s5a.containerRemoved", String(r5a.getByHref("META-INF/container.xml") === null));
const r5b = directResources(false, true);
const b5b = reader.readEpub(r5b);
describeBook("s5b.", b5b);
page("s5b.mimetypeRemoved", String(r5b.getByHref("mimetype") === null));
page("s5b.remainingInput", r5b.getAllHrefs().slice().sort().join(","));
const r5c = new Resources();
res(r5c, "META-INF/container.xml", CONTAINER_XML);
res(r5c, "OEBPS/content.opf", "<package");
const b5c = reader.readEpub(r5c);
describeBook("s5c.", b5c);
const r5d = directResources(true, true);
const existing = new EpubBook();
existing.setVersion("0.0");
const b5d = reader.readEpub(r5d, existing);
page("s5d.sameInstance", String(b5d === existing));
describeBook("s5d.", b5d);

// s6
scenario("s6_epub3_nav");
const az6 = makeAndroidFile(epub3);
const b6 = reader.readEpubLazy(az6, "UTF-8");
describeBook("s6.", b6);
chapterState("s6.", b6, "OEBPS/chapter1.xhtml");
az6.close();

flush();
process.stdout.write(JSON.stringify(scenarios));
