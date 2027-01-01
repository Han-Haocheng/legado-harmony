// 与 harness/Main.java 的 7 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
import type { InputStream, Reader } from "./javaIo.ts";
import {
  ByteArrayInputStream,
  JavaException,
  StringBuilder,
  URL,
  URLConnection,
  encodeChars,
  stringToChars,
} from "./javaIo.ts";
import { ByteOrderMark, UTF_16BE, UTF_16LE, UTF_32BE, UTF_32LE, UTF_8 } from "./byteOrderMark.ts";
import { ClassResources, InputSource } from "./xmlDom.ts";
import { XmlStreamReader } from "./xmlStreamReader.ts";
import { EpubProcessorSupport } from "./epubProcessorSupport.ts";
import { XmlStreamReaderException } from "./ioUtil.ts";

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

function boolText(b: boolean): string {
  return b ? "true" : "false";
}

function javaStr(v: string | null): string {
  return v === null ? "null" : v;
}

function ex(error: unknown): string {
  const e: JavaException = error as JavaException;
  const m: string | null = e.javaMessage === undefined ? e.message : e.javaMessage;
  return e.name + "|" + (m === null ? "<null>" : m);
}

function xmlEx(error: unknown): string {
  if (error instanceof XmlStreamReaderException) {
    return error.name + "|" + javaStr(error.javaMessage) + "|" + javaStr(error.getBomEncoding()) + "|"
      + javaStr(error.getXmlGuessEncoding()) + "|" + javaStr(error.getXmlEncoding()) + "|"
      + javaStr(error.getContentTypeMime()) + "|" + javaStr(error.getContentTypeEncoding());
  }
  return ex(error);
}

function ascii(s: string): number[] {
  return encodeChars(stringToChars(s), "UTF-8");
}

function utf8(s: string): number[] {
  return encodeChars(stringToChars(s), "UTF-8");
}

function utf16be(s: string): number[] {
  return encodeChars(stringToChars(s), "UTF-16BE");
}

function utf16le(s: string): number[] {
  return encodeChars(stringToChars(s), "UTF-16LE");
}

function utf32be(s: string): number[] {
  return encodeChars(stringToChars(s), "UTF-32BE");
}

function utf32le(s: string): number[] {
  return encodeChars(stringToChars(s), "UTF-32LE");
}

function cat(parts: number[][]): number[] {
  let out: number[] = [];
  for (let i: number = 0; i < parts.length; i++) {
    out = out.concat(parts[i]);
  }
  return out;
}

function readAllChars(r: Reader): string {
  let sb: string = "";
  const buf: number[] = new Array<number>(16).fill(0);
  let n: number = 0;
  while ((n = r.read(buf, 0, buf.length)) !== -1) {
    sb += String.fromCharCode.apply(null, buf.slice(0, n));
  }
  return sb;
}

function probe(bytes: number[], lenient: boolean): string {
  const r: XmlStreamReader = new XmlStreamReader(new ByteArrayInputStream(bytes), lenient);
  const enc: string = r.getEncoding();
  const def: string = javaStr(r.getDefaultEncoding());
  const text: string = readAllChars(r);
  r.close();
  return enc + "|" + def + "|" + text;
}

function rawRow(inst: XmlStreamReader, label: string, bomEnc: string | null, guess: string | null, xmlEnc: string | null): void {
  try {
    page(label, inst.calculateRawEncoding(bomEnc, guess, xmlEnc));
  } catch (error) {
    page(label, xmlEx(error));
  }
}

function httpRow(inst: XmlStreamReader, label: string, ct: string | null, bomEnc: string | null, guess: string | null,
                 xmlEnc: string | null, lenient: boolean): void {
  try {
    page(label, inst.calculateHttpEncoding(ct, bomEnc, guess, xmlEnc, lenient));
  } catch (error) {
    page(label, xmlEx(error));
  }
}

function matchEncoding(xml: string): string {
  const m: RegExpExecArray | null = XmlStreamReader.ENCODING_PATTERN.exec(xml);
  if (m === null) {
    return "<none>";
  }
  return m[1];
}

function ctProbe(bytes: number[], ct: string, lenient: boolean, defEnc: string | null): string {
  let r: XmlStreamReader;
  if (defEnc === null && lenient) {
    r = new XmlStreamReader(new ByteArrayInputStream(bytes), ct);
  } else if (defEnc === null) {
    r = new XmlStreamReader(new ByteArrayInputStream(bytes), ct, lenient);
  } else {
    r = new XmlStreamReader(new ByteArrayInputStream(bytes), ct, lenient, defEnc);
  }
  const enc: string = r.getEncoding();
  const def: string = javaStr(r.getDefaultEncoding());
  const text: string = readAllChars(r);
  r.close();
  return enc + "|" + def + "|" + text;
}

class DocConn extends URLConnection {
  private readonly bytes: number[];
  public constructor(bytes: number[], contentType: string | null) {
    super();
    this.bytes = bytes;
    this.setContentType(contentType);
  }
  public getInputStream(): InputStream {
    return new ByteArrayInputStream(this.bytes);
  }
}

// s1 原始流编码探测
scenario("s1_raw_stream_encodings");
const docUtf8: string = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><root>h\u00e9</root>";
const docUtf16: string = "<?xml version=\"1.0\" encoding=\"UTF-16BE\"?><root>hi</root>";
const docUtf16le: string = "<?xml version=\"1.0\" encoding=\"UTF-16LE\"?><root>hi</root>";
const docUtf32be: string = "<?xml version=\"1.0\" encoding=\"UTF-32BE\"?><root>hi</root>";
const docUtf32le: string = "<?xml version=\"1.0\" encoding=\"UTF-32LE\"?><root>hi</root>";
page("utf8_no_bom", probe(utf8(docUtf8), true));
page("utf8_bom", probe(cat([UTF_8.getBytes(), utf8(docUtf8)]), true));
page("utf16be_bom", probe(cat([UTF_16BE.getBytes(), utf16be(docUtf16)]), true));
page("utf16le_bom", probe(cat([UTF_16LE.getBytes(), utf16le(docUtf16le)]), true));
page("utf32be_bom", probe(cat([UTF_32BE.getBytes(), utf32be(docUtf32be)]), true));
page("utf32le_bom", probe(cat([UTF_32LE.getBytes(), utf32le(docUtf32le)]), true));
page("utf16be_no_bom", probe(utf16be(docUtf16), true));
page("utf16le_no_bom", probe(utf16le(docUtf16le), true));
page("utf32be_no_bom", probe(utf32be(docUtf32be), true));
page("utf32le_no_bom", probe(utf32le(docUtf32le), true));
const conflict: number[] = cat([UTF_8.getBytes(), ascii("<?xml version=\"1.0\" encoding=\"ISO-8859-1\"?><root/>")]);
try {
  page("utf8_bom_prolog_iso_nonlenient", probe(conflict, false));
} catch (error) {
  page("utf8_bom_prolog_iso_nonlenient", xmlEx(error));
}
page("utf8_bom_prolog_iso_lenient", probe(conflict, true));

// s2 calculateRawEncoding 真值表
scenario("s2_raw_calculate_matrix");
const plain: number[] = ascii("<?xml version=\"1.0\"?><r/>");
const inst: XmlStreamReader = new XmlStreamReader(new ByteArrayInputStream(plain));
const instDef: XmlStreamReader = new XmlStreamReader(new ByteArrayInputStream(plain), true, "ISO-8859-1");
rawRow(inst, "null_null_null", null, null, null);
rawRow(inst, "null_utf8_null", null, "UTF-8", null);
rawRow(inst, "null_utf8_iso", null, "UTF-8", "ISO-8859-1");
rawRow(inst, "null_utf16be_utf16", null, "UTF-16BE", "UTF-16");
rawRow(inst, "null_utf16le_utf16", null, "UTF-16LE", "UTF-16");
rawRow(inst, "null_utf16be_utf16le", null, "UTF-16BE", "UTF-16LE");
rawRow(inst, "null_utf16be_null", null, "UTF-16BE", null);
rawRow(inst, "utf8_utf8_utf8", "UTF-8", "UTF-8", "UTF-8");
rawRow(inst, "utf8_utf16be_utf8", "UTF-8", "UTF-16BE", "UTF-8");
rawRow(inst, "utf8_utf8_utf16be", "UTF-8", "UTF-8", "UTF-16BE");
rawRow(inst, "utf8_null_null", "UTF-8", null, null);
rawRow(inst, "utf16be_utf16be_utf16", "UTF-16BE", "UTF-16BE", "UTF-16");
rawRow(inst, "utf16be_utf16le_null", "UTF-16BE", "UTF-16LE", null);
rawRow(inst, "utf16be_utf16be_iso", "UTF-16BE", "UTF-16BE", "ISO-8859-1");
rawRow(inst, "utf16be_utf16be_utf16le", "UTF-16BE", "UTF-16BE", "UTF-16LE");
rawRow(inst, "utf16le_utf16le_utf16le", "UTF-16LE", "UTF-16LE", "UTF-16LE");
rawRow(inst, "utf32be_utf32be_utf32", "UTF-32BE", "UTF-32BE", "UTF-32");
rawRow(inst, "utf32le_utf32le_null", "UTF-32LE", "UTF-32LE", null);
rawRow(inst, "utf32le_utf32le_utf16le", "UTF-32LE", "UTF-32LE", "UTF-16LE");
rawRow(inst, "utf32be_utf32le_utf32be", "UTF-32BE", "UTF-32LE", "UTF-32BE");
rawRow(inst, "cp1047_null_null", "CP1047", null, null);
rawRow(inst, "cp1047_utf8_null", "CP1047", "UTF-8", null);
rawRow(instDef, "def_null_null_null", null, null, null);
rawRow(instDef, "def_null_utf16be_null", null, "UTF-16BE", null);
rawRow(instDef, "def_null_null_utf16be", null, null, "UTF-16BE");

// s3 calculateHttpEncoding 真值表
scenario("s3_http_calculate_matrix");
const inst3: XmlStreamReader = new XmlStreamReader(new ByteArrayInputStream(plain));
const instDef3: XmlStreamReader = new XmlStreamReader(new ByteArrayInputStream(plain), true, "ISO-8859-1");
httpRow(inst3, "app_xml_guess_utf8_null_xml", "application/xml", null, "UTF-8", null, false);
httpRow(inst3, "app_xml_all_null", "application/xml", null, null, null, false);
httpRow(inst3, "text_xml_all_null", "text/xml", null, null, null, false);
httpRow(instDef3, "text_xml_def_all_null", "text/xml", null, null, null, false);
httpRow(instDef3, "app_xml_def_all_null", "application/xml", null, null, null, false);
httpRow(inst3, "text_xml_charset_iso", "text/xml; charset=ISO-8859-1", null, null, null, false);
httpRow(inst3, "text_xml_charset_utf8_lower", "text/xml; charset=utf-8", null, null, null, false);
httpRow(inst3, "text_xml_charset_quoted_utf16be", "text/xml; charset='UTF-16BE'", null, null, null, false);
httpRow(inst3, "text_xml_charset_utf16be_bom_le", "text/xml; charset=UTF-16BE", "UTF-16LE", null, null, false);
httpRow(inst3, "text_xml_charset_utf16_bom_le", "text/xml; charset=UTF-16", "UTF-16LE", null, null, false);
httpRow(inst3, "text_xml_charset_utf16_nobom", "text/xml; charset=UTF-16", null, null, null, false);
httpRow(inst3, "text_xml_charset_utf32_nobom", "text/xml; charset=UTF-32", null, null, null, false);
httpRow(inst3, "text_xml_charset_utf32be_nobom", "text/xml; charset=UTF-32BE", null, null, null, false);
httpRow(inst3, "text_xml_charset_utf32le_bom_le", "text/xml; charset=UTF-32LE", "UTF-32LE", null, null, false);
httpRow(inst3, "image_png_nonlenient", "image/png", null, null, null, false);
httpRow(inst3, "image_png_lenient_no_xml", "image/png", null, null, null, true);
httpRow(inst3, "image_png_lenient_with_xml", "image/png", null, null, "ISO-8859-1", true);
httpRow(inst3, "app_xhtml_xml", "application/xhtml+xml", null, "UTF-8", null, false);
httpRow(inst3, "text_xml_external", "text/xml-external-parsed-entity", null, null, null, false);
httpRow(inst3, "text_foo_xml", "text/foo+xml", null, null, null, false);
httpRow(inst3, "app_xml_dtd", "application/xml-dtd", null, null, null, false);
httpRow(inst3, "text_xml_lenient_xml_enc", "text/xml", null, null, "UTF-16LE", true);
httpRow(inst3, "text_xml_charset_utf8_bom_utf8", "text/xml; charset=UTF-8", "UTF-8", "UTF-8", "UTF-8", false);
httpRow(inst3, "app_xml_charset_utf8", "application/xml; charset=UTF-8", null, null, null, false);
httpRow(inst3, "no_ct_nonlenient", null, null, null, null, false);

// s4 content-type 工具与 ENCODING_PATTERN
scenario("s4_content_type_helpers");
const cts: (string | null)[] = [null, "text/xml", " text/xml ; charset=UTF-8", "text/xml; charset='utf-8'",
  "text/xml;charset=utf-8;foo=bar", "application/xml;charset=\"ISO-8859-1\"", "text/html", ""];
for (let i: number = 0; i < cts.length; i++) {
  page("ct" + i, javaStr(XmlStreamReader.getContentTypeMime(cts[i])) + "|" + javaStr(XmlStreamReader.getContentTypeEncoding(cts[i])));
}
const mimes: (string | null)[] = [null, "application/xml", "application/xml-dtd", "application/xml-external-parsed-entity",
  "application/foo+xml", "text/xml", "text/xml-external-parsed-entity", "text/foo+xml", "image/png", ""];
for (let i: number = 0; i < mimes.length; i++) {
  page("mime" + i, boolText(XmlStreamReader.isAppXml(mimes[i])) + "|" + boolText(XmlStreamReader.isTextXml(mimes[i])));
}
page("pat_double", matchEncoding("<?xml version=\"1.0\" encoding=\"UTF-8\"?>"));
page("pat_single", matchEncoding("<?xml version='1.0' encoding='iso-8859-1'?>"));
page("pat_spaces", matchEncoding("<?xml encoding = \"X\" ?>"));
page("pat_none", matchEncoding("<?xml version=\"1.0\"?>"));
page("pat_multiline", matchEncoding("<?xml version=\"1.0\"\n encoding=\"UTF-16\"?>"));

// s5 HTTP/URL 构造器
scenario("s5_http_stream_constructors");
const plainDoc: number[] = ascii("<?xml version=\"1.0\"?><root>hi</root>");
const noEncDoc: number[] = utf8("<?xml version=\"1.0\"?><root>hi</root>");
page("ct_app_xml", ctProbe(plainDoc, "application/xml", true, null));
page("ct_text_xml", ctProbe(plainDoc, "text/xml", true, null));
page("ct_text_xml_charset_iso", ctProbe(plainDoc, "text/xml; charset=ISO-8859-1", true, null));
page("ct_text_html_lenient", ctProbe(plainDoc, "text/html", true, null));
page("ct_image_png_lenient", ctProbe(plainDoc, "image/png", true, null));
page("ct_app_xhtml", ctProbe(plainDoc, "application/xhtml+xml", true, null));
page("ct_app_xml_nonlenient_def", ctProbe(plainDoc, "application/xml", false, "ISO-8859-1"));
page("ct_app_xml_nonlenient_nodef", ctProbe(plainDoc, "application/xml", false, null));
page("ct_text_xml_utf16be", ctProbe(utf16be("<?xml version=\"1.0\"?><root>hi</root>"), "text/xml; charset=UTF-16BE", false, null));
try {
  page("ct_image_png_nonlenient", ctProbe(plainDoc, "image/png", false, null));
} catch (error) {
  page("ct_image_png_nonlenient", xmlEx(error));
}
try {
  page("ct_text_html_nonlenient", ctProbe(plainDoc, "text/html", false, null));
} catch (error) {
  page("ct_text_html_nonlenient", xmlEx(error));
}
try {
  page("ct_text_xml_utf16_nobom_nonlenient", ctProbe(plainDoc, "text/xml; charset=UTF-16", false, null));
} catch (error) {
  page("ct_text_xml_utf16_nobom_nonlenient", xmlEx(error));
}
const c1: DocConn = new DocConn(plainDoc, null);
const r1: XmlStreamReader = new XmlStreamReader(c1, null);
page("conn_no_ct", r1.getEncoding() + "|" + javaStr(r1.getDefaultEncoding()) + "|" + readAllChars(r1));
const c2: DocConn = new DocConn(plainDoc, "text/xml; charset=UTF-8");
const r2: XmlStreamReader = new XmlStreamReader(c2, null);
page("conn_ct", r2.getEncoding() + "|" + javaStr(r2.getDefaultEncoding()) + "|" + readAllChars(r2));
const c3: DocConn = new DocConn(plainDoc, null);
const r3: XmlStreamReader = new XmlStreamReader(c3, "ISO-8859-1");
page("conn_no_ct_def", r3.getEncoding() + "|" + javaStr(r3.getDefaultEncoding()) + "|" + readAllChars(r3));
const r4: XmlStreamReader = new XmlStreamReader(new URL(new DocConn(plainDoc, "text/xml; charset=UTF-8")));
page("url_ct", r4.getEncoding() + "|" + javaStr(r4.getDefaultEncoding()) + "|" + readAllChars(r4));

// s6 read/close/defaultEncoding
scenario("s6_read_close_default_encoding");
const docWithEnc: number[] = ascii("<?xml version=\"1.0\" encoding=\"UTF-8\"?><root>hi</root>");
const r6: XmlStreamReader = new XmlStreamReader(new ByteArrayInputStream(docWithEnc), "application/xml", true, "ISO-8859-1");
page("default_encoding", javaStr(r6.getDefaultEncoding()));
page("encoding", r6.getEncoding());
let chunks: string = "";
const buf6: number[] = [0, 0, 0];
let n6: number = 0;
while ((n6 = r6.read(buf6, 1, 2)) !== -1) {
  for (let i: number = 1; i < 1 + n6; i++) {
    chunks += String.fromCharCode(buf6[i]);
  }
}
page("read_chunks", chunks);
r6.close();
page("closed", "ok");
const r62: XmlStreamReader = new XmlStreamReader(new ByteArrayInputStream(docWithEnc), false, "ISO-8859-1");
page("raw_default_encoding", javaStr(r62.getDefaultEncoding()) + "|" + r62.getEncoding());
try {
  page("zero_len_read", String(r62.read(new Array<number>(4).fill(0), 0, 0)));
} catch (error) {
  page("zero_len_read", ex(error));
}
page("first_char_read", String(r62.read()));
r62.close();

// s7 EpubProcessorSupport
scenario("s7_epub_processor_support");
const sup: EpubProcessorSupport = new EpubProcessorSupport();
const f1 = sup.getDocumentBuilderFactory();
const f1b = sup.getDocumentBuilderFactory();
page("factory", boolText(f1 !== null && f1 !== undefined) + "|" + boolText(f1.isNamespaceAware()) + "|" + boolText(f1.isValidating()) + "|" + boolText(f1 === f1b));
ClassResources.put("dtd/example.invalid/dtd/foo.dtd", "<!ELEMENT root ANY>");
ClassResources.put("dtd/example.invalid/dtd/bar.dtd", "[BAR]");
const db = EpubProcessorSupport.createDocumentBuilder();
page("builder", boolText(db !== null));
const er1 = EpubProcessorSupport.getEntityResolver();
const er2 = EpubProcessorSupport.getEntityResolver();
page("resolver_new_each", boolText(er1 !== er2) + "|" + boolText(er1 !== null));
const er = EpubProcessorSupport.getEntityResolver();
const is1 = er.resolveEntity(null, "http://example.invalid/dtd/foo.dtd");
page("resolve_http", javaStr(is1.getContent()));
const is2 = er.resolveEntity(null, "sub/bar.dtd");
page("resolve_relative", javaStr(is2.getContent()));
try {
  er.resolveEntity(null, "sub/missing.dtd");
  page("resolve_missing", "no-exception");
} catch (error) {
  page("resolve_missing", ex(error));
}
try {
  if (db === null) {
    page("builder_parse", "RuntimeException|database-builder-null");
  } else {
    db.parse(new InputSource("<!DOCTYPE root SYSTEM \"http://example.invalid/dtd/foo.dtd\"><root/>"));
    page("builder_parse", "ok");
  }
} catch (error) {
  page("builder_parse", ex(error));
}

flush();
console.log(JSON.stringify(scenarios));
