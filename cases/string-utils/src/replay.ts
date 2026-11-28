import type { GzipProvider, GzipReaderHandle, GzipWriterHandle } from "./stringUtils.ts";
import {
  ByteArrayInputStream,
  ByteSink,
  StringResult,
  StringUtils,
  setGzipProvider,
} from "./stringUtils.ts";
import { gzipSync, gunzipSync } from "node:zlib";

// ---- 平台能力实现（replay 侧）：模拟 java.util.zip.GZIPOutputStream / GZIPInputStream ----
// JDK 的 GZIPOutputStream 构造即向底层写 10 字节头；write() 只喂 Deflater，finish/close 才落 trailer。
// 上游 StringUtils.compress 在 close 之前取 ByteArrayOutputStream，因此只能拿到这 10 字节（照抄的上游行为）。
// JDK GZIPOutputStream 实测头（golden s13 的 b64=H4sIAAAAAAAA/w== → 末字节 0xff）
const GZIP_HEADER: Uint8Array = new Uint8Array([0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff]);

class ReplayGzipWriter implements GzipWriterHandle {
  private readonly sink: ByteSink;
  private pending: Uint8Array[] = [];

  constructor(sink: ByteSink) {
    this.sink = sink;
    this.sink.write(GZIP_HEADER);
  }

  write(bytes: Uint8Array): void {
    this.pending.push(bytes);
  }

  close(): void {
    let total = 0;
    for (const chunk of this.pending) {
      total += chunk.length;
    }
    const joined = new Uint8Array(total);
    let offset = 0;
    for (const chunk of this.pending) {
      joined.set(chunk, offset);
      offset += chunk.length;
    }
    this.sink.write(gzipSync(joined));
  }
}

class ReplayGzipReader implements GzipReaderHandle {
  private readonly input: ByteArrayInputStream;

  constructor(input: ByteArrayInputStream) {
    this.input = input;
  }

  copyTo(sink: ByteSink): void {
    const bytes = this.input.getBytes();
    // 10 字节头 + 无 deflate/trailer：JVM 侧 GZIPInputStream 读到流尾抛 EOFException
    if (bytes.length <= GZIP_HEADER.length) {
      throw new Error("EOFException: Unexpected end of ZLIB input stream");
    }
    sink.write(gunzipSync(bytes));
  }

  close(): void {
  }
}

const provider: GzipProvider = {
  openWriter: (sink: ByteSink): GzipWriterHandle => new ReplayGzipWriter(sink),
  openReader: (input: ByteArrayInputStream): GzipReaderHandle => new ReplayGzipReader(input),
};
setGzipProvider(provider);

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];

function push(name: string, rows: string[]): void {
  scenarios.push({ scenario: name, pages: rows.map((text) => ({ text })) });
}

function show(value: string | null): string {
  return value === null ? "<null>" : "[" + value + "]";
}

// s01
push("s01_half_to_full", ["abc 123", "", "中文", "~!@", "　"].map((input) =>
  "in=" + show(input) + " out=" + show(StringUtils.halfToFull(input))));

// s02
push("s02_full_to_half", ["ＡＢＣ　１２３", "中文", "", "ａｂｃ！"].map((input) =>
  "in=" + show(input) + " out=" + show(StringUtils.fullToHalf(input))));

// s03
push("s03_to_first_capital", ["hello", "Hello world", "1abc", "中文abc"].map((input) =>
  "in=" + show(input) + " out=" + show(StringUtils.toFirstCapital(input))));

// s04
push("s04_chinese_num_to_int", ["一零二五", "一千零二十五", "一千二", "十二", "一百二十三", "五万", "三亿", "abc"].map((input) =>
  "in=" + show(input) + " out=" + StringUtils.chineseNumToInt(input).toString()));

// s05
const s05Rows: string[] = ["123", " 12 3 ", "１２３", "一百二十三", "-42", "abc", ""].map((input) =>
  "in=" + show(input) + " out=" + StringUtils.stringToInt(input).toString());
s05Rows.push("in=<null> out=" + StringUtils.stringToInt(null).toString());
push("s05_string_to_int", s05Rows);

// s06
push("s06_contain_number", ["abc123", "abc", "", "１２３"].map((input) =>
  "in=" + show(input) + " out=" + StringUtils.isContainNumber(input).toString()));

// s07
push("s07_numeric", ["123", "-123", "+123", "12a", "", "１２３"].map((input) =>
  "in=" + show(input) + " out=" + StringUtils.isNumeric(input).toString()));

// s08
push("s08_word_count_int", [0, -5, 500, 10000, 10001, 15000, 20000, 12345, 16777217].map((words) =>
  "in=" + words.toString() + " out=" + show(StringUtils.wordCountFormat(words))));

// s09
const s09Rows: string[] = ["123", "15000", "abc", "", "１２３", "10000"].map((input) =>
  "in=" + show(input) + " out=" + show(StringUtils.wordCountFormat(input)));
s09Rows.push("in=<null> out=" + show(StringUtils.wordCountFormat(null)));
push("s09_word_count_str", s09Rows);

// s10
push("s10_trim", [" a b ", "　全角　", "", "   ", "\tabc\n"].map((input) =>
  "in=" + show(input) + " out=" + show(StringUtils.trim(input))));

// s11
const repeatInputs: string[] = ["ab", "", "x", "y"];
const repeatCounts: number[] = [3, 5, 1, 0];
const s11Rows: string[] = [];
for (let i = 0; i < repeatInputs.length; i++) {
  s11Rows.push("in=" + show(repeatInputs[i]) + "x" + repeatCounts[i].toString() + " out=" + show(StringUtils.repeat(repeatInputs[i], repeatCounts[i])));
}
push("s11_repeat", s11Rows);

// s12
const s12Rows: string[] = ["\\u4e2d\\u6587", "no-escape", "\\u0041", "\\uZZZZ"].map((input) =>
  "in=" + show(input) + " out=" + show(StringUtils.removeUTFCharacters(input)));
s12Rows.push("in=<null> out=" + show(StringUtils.removeUTFCharacters(null)));
push("s12_remove_utf", s12Rows);

// s13
const s13Rows: string[] = [];
for (const input of ["hello", "中文字符串 abc", StringUtils.repeat("repeat-", 32)]) {
  const compressed: StringResult = StringUtils.compress(input);
  const b64len: number = compressed.map((value: string): string => value.length.toString()).getOrDefault("-1") === "-1"
    ? -1
    : compressed.getOrThrow().length;
  const roundtrip: string = compressed.fold(
    (value: string): string => StringUtils.unCompress(value).isSuccess() ? "success" : "failure",
    (error: string): string => "skip",
  );
  s13Rows.push("in=" + show(input) + " compressed=" + (compressed.isSuccess() ? "success" : "failure") +
    " b64len=" + b64len.toString() + " b64=" + show(compressed.getOrDefault("")) + " roundtrip=" + roundtrip);
}
push("s13_gzip_roundtrip", s13Rows);

// s14
const s14Inputs: string[] = ["2020-01-01 00:00", "1999-12-31 00:00", "not-a-date"];
const s14Patterns: string[] = ["yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm"];
const s14Rows: string[] = [];
for (let i = 0; i < s14Inputs.length; i++) {
  s14Rows.push("in=" + show(s14Inputs[i]) + " pattern=" + s14Patterns[i] +
    " out=" + show(StringUtils.dateConvert(s14Inputs[i], s14Patterns[i])));
}
push("s14_date_convert", s14Rows);

// s15
const s15Inputs: string[] = ["2020-01-01", "2025-06-15"];
const s15Rows: string[] = [];
for (const input of s15Inputs) {
  s15Rows.push("in=" + show(input) + " pattern=yyyy-MM-dd out=" + show(StringUtils.formatFriendlyDate(input, "yyyy-MM-dd")));
}
push("s15_format_friendly_date", s15Rows);

console.log(JSON.stringify(scenarios));
