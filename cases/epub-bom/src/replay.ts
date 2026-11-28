// 与 harness/Main.java 的 10 个场景、125 项逐条对应；同一 scenario 的页面追加进同一个 pages。
import {
  ByteOrderMark, UTF_16BE, UTF_16LE, UTF_32BE, UTF_32LE, UTF_8, UTF_BOM,
  bomPrefixOf, hexUpper,
} from "./byteOrderMark.ts";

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

function boolText(value: boolean): string {
  return value ? "true" : "false";
}

/** 对应 harness 的 signedBytes：按有符号整数打印。 */
function signedBytesText(values: number[]): string {
  const parts: string[] = [];
  for (let i: number = 0; i < values.length; i++) {
    parts.push(String(values[i]));
  }
  return "[" + parts.join(",") + "]";
}

/** 对应 harness 的 ints。 */
function intsText(values: number[]): string {
  return signedBytesText(values);
}

/** 对应 harness 的 dump。 */
function dumpRow(name: string, bom: ByteOrderMark): void {
  page(name + ".charsetName", bom.getCharsetName());
  page(name + ".length", String(bom.length()));
  for (let i: number = 0; i < bom.length(); i++) {
    page(name + ".get(" + String(i) + ")", String(bom.get(i)));
  }
  page(name + ".getBytes", signedBytesText(bom.getBytes()));
}

/** 对应 harness 的 ctor：成功记 name/len/bytes，失败记异常简单类名 + message。 */
function ctorRow(label: string, charsetName: string | null, bytes: number[] | null): void {
  let text: string = "";
  try {
    const bom: ByteOrderMark = new ByteOrderMark(charsetName, bytes);
    text = "ok name=" + bom.getCharsetName() + " len=" + String(bom.length())
      + " bytes=" + signedBytesText(bom.getBytes());
  } catch (error) {
    const e: Error = error as Error;
    text = "throws " + e.name + ": " + e.message;
  }
  page(label, text);
}

function eqRow(label: string, a: ByteOrderMark, b: ByteOrderMark): void {
  page(label, boolText(a.equals(b)));
}

function getOutOfBand(label: string, bom: ByteOrderMark, pos: number): void {
  let text: string = "";
  try {
    text = "ok " + String(bom.get(pos));
  } catch (error) {
    const e: Error = error as Error;
    text = "throws " + e.name;
  }
  page(label, text);
}

const ALL: ByteOrderMark[] = [UTF_8, UTF_16BE, UTF_16LE, UTF_32BE, UTF_32LE];
const NAMES: string[] = ["UTF_8", "UTF_16BE", "UTF_16LE", "UTF_32BE", "UTF_32LE"];

// s1 常量表
scenario("s1_bom_constants");
for (let i: number = 0; i < ALL.length; i++) {
  dumpRow(NAMES[i], ALL[i]);
}

// s2 UTF_BOM 字符常量
scenario("s2_utf_bom_char");
page("UTF_BOM.codePoint", String(UTF_BOM));
page("UTF_BOM.hex", "0x" + hexUpper(UTF_BOM));

// s3 构造校验
scenario("s3_ctor_validation");
ctorRow("new('',[0x41])", "", [0x41]);
ctorRow("new(null,[0x41])", null, [0x41]);
ctorRow("new(null,[])", null, []);
ctorRow("new('X',[])", "X", []);
ctorRow("new('X',[0x41])", "X", [0x41]);
ctorRow("new('UTF-32BE',[0,0,0xFE,0xFF])", "UTF-32BE", [0x00, 0x00, 0xfe, 0xff]);

// s4 equals 矩阵
scenario("s4_equals_matrix");
eqRow("UTF_8.eq(UTF_8)", UTF_8, UTF_8);
eqRow("UTF_8.eq(new('UTF-8',EF,BB,BF))", UTF_8, new ByteOrderMark("UTF-8", [0xef, 0xbb, 0xbf]));
eqRow("UTF_8.eq(new('X',EF,BB,BF))", UTF_8, new ByteOrderMark("X", [0xef, 0xbb, 0xbf]));
eqRow("UTF_8.eq(new('UTF-8',EF,BB))", UTF_8, new ByteOrderMark("UTF-8", [0xef, 0xbb]));
eqRow("UTF_16BE.eq(UTF_16LE)", UTF_16BE, UTF_16LE);
eqRow("UTF_16LE.eq(UTF_16BE)", UTF_16LE, UTF_16BE);
eqRow("UTF_16BE.eq(UTF_32BE)", UTF_16BE, UTF_32BE);
eqRow("UTF_16LE.eq(UTF_32LE)", UTF_16LE, UTF_32LE);
eqRow("UTF_32BE.eq(UTF_32LE)", UTF_32BE, UTF_32LE);
eqRow("new('P',FF,FE).eq(UTF_16LE)", new ByteOrderMark("P", [0xff, 0xfe]), UTF_16LE);
eqRow("new('P',0,0).eq(UTF_32BE)", new ByteOrderMark("P", [0x00, 0x00]), UTF_32BE);
page("UTF_8.eq(null)", boolText(UTF_8.equals(null)));
page("UTF_8.eq(String x)", boolText(UTF_8.equals("x")));
page("UTF_8.eq(Integer 7)", boolText(UTF_8.equals(7)));
eqRow("Y.eq(UTF_8) same bytes", new ByteOrderMark("Y", [0xef, 0xbb, 0xbf]), UTF_8);

// s5 toString
scenario("s5_to_string");
for (let i: number = 0; i < ALL.length; i++) {
  page(NAMES[i] + ".toString", ALL[i].toString());
}
page("new('X',[0x00]).toString", new ByteOrderMark("X", [0x00]).toString());
page("new('N',[-1]).toString", new ByteOrderMark("N", [-1]).toString());
page("new('N',[0x1FF]).toString", new ByteOrderMark("N", [0x1ff]).toString());
page("new('N',[0x0A,0xBC]).toString", new ByteOrderMark("N", [0x0a, 0xbc]).toString());

// s6 拷贝语义
scenario("s6_copy_semantics");
const src: number[] = [0x41];
const copyBom: ByteOrderMark = new ByteOrderMark("A", src);
page("after_ctor.get(0)", String(copyBom.get(0)));
src[0] = 0x42;
page("input_after_mutate", String(src[0]));
page("bom_after_input_mutate.get(0)", String(copyBom.get(0)));
const returned: number[] = copyBom.getBytes();
returned[0] = 0x7f;
page("bom_after_returned_mutate.get(0)", String(copyBom.get(0)));
page("returned_after_mutate", String(returned[0]));

// s7 掩码与符号
scenario("s7_byte_masking");
const wide: ByteOrderMark = new ByteOrderMark("W", [0x1ff, -1, 0x100, 0xff, 0x00]);
page("W.length", String(wide.length()));
for (let i: number = 0; i < wide.length(); i++) {
  page("W.get(" + String(i) + ")", String(wide.get(i)));
}
page("W.getBytes", signedBytesText(wide.getBytes()));
page("W.toString", wide.toString());
page("W.rawInts", intsText([wide.get(0), wide.get(1)]));

// s8 get 越界
scenario("s8_get_out_of_bounds");
getOutOfBand("UTF_8.get(3)", UTF_8, 3);
getOutOfBand("UTF_8.get(-1)", UTF_8, -1);
getOutOfBand("UTF_16BE.get(2)", UTF_16BE, 2);
getOutOfBand("new('X',[0x41]).get(1)", new ByteOrderMark("X", [0x41]), 1);

// s9 前缀碰撞
scenario("s9_prefix_collision");
for (let i: number = 0; i < ALL.length; i++) {
  for (let j: number = 0; j < ALL.length; j++) {
    if (i !== j) {
      page("prefix(" + NAMES[i] + "," + NAMES[j] + ")", boolText(bomPrefixOf(ALL[i], ALL[j])));
    }
  }
}

// s10 getBytes 往返
scenario("s10_bytes_roundtrip");
for (let i: number = 0; i < ALL.length; i++) {
  const raw: number[] = ALL[i].getBytes();
  const back: ByteOrderMark = new ByteOrderMark(ALL[i].getCharsetName(), raw);
  page(NAMES[i] + ".roundtrip.get(0)", String(back.get(0)));
  page(NAMES[i] + ".roundtrip.equals", boolText(back.equals(ALL[i])));
  page(NAMES[i] + ".roundtrip.toString", back.toString());
}

flush();
console.log(JSON.stringify(scenarios));
