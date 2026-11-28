// 与 harness/Main.java 的 9 个场景逐条对应；同一 scenario 的页面追加进同一个 pages。
import { endsWithIgnoreCase, javaStringHashCode, MediaType, MediaTypes, NullPointerException } from "./mediaTypes.ts";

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

function repr(value: string | null): string {
  return value === null ? "<null>" : value;
}

function bool(value: boolean): string {
  return value ? "true" : "false";
}

function exts(mediaType: MediaType): string {
  let result: string = "";
  for (const extension of mediaType.getExtensions()) {
    if (result.length > 0) {
      result += "|";
    }
    result += repr(extension);
  }
  return result;
}

function nameOf(mediaType: MediaType | null): string {
  return mediaType === null ? "<null>" : repr(mediaType.getName());
}

function constFor(index: number): MediaType | null {
  const constants: MediaType[] = [
    MediaTypes.XHTML, MediaTypes.EPUB, MediaTypes.JPG, MediaTypes.PNG, MediaTypes.GIF,
    MediaTypes.WEBP, MediaTypes.CSS, MediaTypes.SVG, MediaTypes.TTF, MediaTypes.NCX,
    MediaTypes.XPGT, MediaTypes.OPENTYPE, MediaTypes.WOFF, MediaTypes.SMIL, MediaTypes.PLS,
    MediaTypes.JAVASCRIPT, MediaTypes.MP3, MediaTypes.MP4, MediaTypes.OGG, MediaTypes.UNKNOWN,
  ];
  return index < constants.length ? constants[index] : null;
}

/** Java 异常在 TS 侧是带类名的 Error 子类：先用 instanceof 取类名，再退回按 message 里的全限定名取末段。 */
function javaClassName(error: Error): string {
  if (error instanceof NullPointerException) {
    return "NullPointerException";
  }
  const message: string = error.message;
  const dot: number = message.lastIndexOf(".");
  return dot >= 0 ? message.slice(dot + 1) : message;
}

const table: MediaType[] = MediaTypes.mediaTypes;

// s1 表注册表逐项枚举
scenario("s1_table_registry");
page("table.length", String(table.length));
page("byName.size", String(MediaTypes.mediaTypesByName.size));
for (let i: number = 0; i < table.length; i++) {
  const mediaType: MediaType = table[i];
  page("types[" + i + "]", nameOf(mediaType)
    + "|default=" + repr(mediaType.getDefaultExtension())
    + "|exts=" + exts(mediaType)
    + "|isConst=" + bool(mediaType === constFor(i)));
}
let ordered: number = 0;
MediaTypes.mediaTypesByName.forEach((value: MediaType, key: string): void => {
  page("byName.order[" + ordered + "]", repr(key) + "|sameValue=" + bool(value === table[ordered]));
  ordered += 1;
});
page("byName.order.count", String(ordered));

// s2 正查
scenario("s2_determine_by_extension");
let pairs: number = 0;
for (const mediaType of table) {
  for (const extension of mediaType.getExtensions()) {
    const filename: string = "book" + extension;
    const got: MediaType | null = MediaTypes.determineMediaType(filename);
    page("determine(" + filename + ")", nameOf(got)
      + "|expected=" + nameOf(mediaType)
      + "|same=" + bool(got === mediaType));
    pairs += 1;
  }
}
page("determine.pairs", String(pairs));

// s3 反查
scenario("s3_by_name_reverse");
for (const mediaType of table) {
  const name: string | null = mediaType.getName();
  const got: MediaType | null = MediaTypes.getMediaTypeByName(name);
  page("byName(" + repr(name) + ")", nameOf(got) + "|same=" + bool(got === mediaType));
}
const unknownNames: (string | null)[] = [
  null, "", "text/plain", "APPLICATION/EPUB+ZIP", " text/css", "text/css ",
  "application/xhtml+xml;charset=utf-8",
];
for (const name of unknownNames) {
  page("byName(unknown:" + repr(name) + ")", nameOf(MediaTypes.getMediaTypeByName(name)));
}

// s4 大小写 / 点号前缀 / 目录前缀 / 后缀边界
scenario("s4_case_and_dot_prefix");
const caseNames: string[] = [
  "BOOK.HTML", "book.Html", "a.JPEG", "x.PNG", "b.Gif", "c.WEBP", "d.CSS", "e.SVG",
  "f.TTF", "g.NCX", "h.XPGT", "i.OTF", "j.WOFF", "k.SMIL", "l.PLS", "m.JS",
  "n.MP3", "o.MP4", "p.OGG", "q.EPUB", "书.HTML", "书.Htm",
  ".jpg", ".JPG", ".xhtml", "XHTML", "html", "htm",
  "dir/sub/book.html", "a.b.c.xhtml", "book.JpEg", "book.HTM",
];
for (const filename of caseNames) {
  page("determine(" + filename + ")", nameOf(MediaTypes.determineMediaType(filename)));
}

// s5 未知扩展名 / 无扩展名
scenario("s5_unknown_and_no_extension");
const oddNames: string[] = [
  "a.txt", "a.zip", "a.md", "a.htmlx", "a.htmx", "book", "book.", "BOOK.",
  "a.jpg.png", "a.png.jpg", "a.xhtml5", "a.js2", "", "   ", ".", "..",
  "a.b", "a.htm ", "  a.htm", "a/htm", "a\\htm", "no_ext_no_dot",
];
for (const filename of oddNames) {
  const got: MediaType | null = MediaTypes.determineMediaType(filename);
  page("determine(" + repr(filename) + ")", nameOf(got) + "|isUnknown=" + bool(got === MediaTypes.UNKNOWN));
}

// s6 同名多扩展名 + 构造器形态
scenario("s6_multi_extension_same_type");
const xhtmlExtensions: string[] = [".htm", ".html", ".xhtml"];
for (const extension of xhtmlExtensions) {
  const got: MediaType | null = MediaTypes.determineMediaType("chapter" + extension);
  page("xhtml(" + extension + ")", nameOf(got) + "|isXHTML=" + bool(got === MediaTypes.XHTML));
}
const jpgExtensions: string[] = [".jpg", ".jpeg"];
for (const extension of jpgExtensions) {
  const got: MediaType | null = MediaTypes.determineMediaType("plate" + extension);
  page("jpg(" + extension + ")", nameOf(got) + "|isJPG=" + bool(got === MediaTypes.JPG));
}
page("xhtml.exts", exts(MediaTypes.XHTML));
page("xhtml.extCount", String(MediaTypes.XHTML.getExtensions().length));
page("xhtml.default", repr(MediaTypes.XHTML.getDefaultExtension()));
page("xhtml.defaultInExts", bool(MediaTypes.XHTML.getExtensions().includes(MediaTypes.XHTML.getDefaultExtension())));
page("jpg.exts", exts(MediaTypes.JPG));
page("jpg.extCount", String(MediaTypes.JPG.getExtensions().length));
page("jpg.default", repr(MediaTypes.JPG.getDefaultExtension()));
page("jpg.defaultInExts", bool(MediaTypes.JPG.getExtensions().includes(MediaTypes.JPG.getDefaultExtension())));
page("css.exts", exts(MediaTypes.CSS));
page("css.extCount", String(MediaTypes.CSS.getExtensions().length));
const ctor2: MediaType = new MediaType("text/x-ctor2", ".ctor2");
page("ctor2.exts", exts(ctor2));
page("ctor2.extCount", String(ctor2.getExtensions().length));
page("ctor2.default", repr(ctor2.getDefaultExtension()));
const ctor3: MediaType = new MediaType("text/x-ctor3", ".c3a", [".c3a", ".c3b", ".c3c"]);
page("ctor3.exts", exts(ctor3));
page("ctor3.extCount", String(ctor3.getExtensions().length));
page("ctor3.default", repr(ctor3.getDefaultExtension()));
page("ctor3.notInTable", nameOf(MediaTypes.determineMediaType("a.c3b")));

// s7 空串 / null 边界 + endsWithIgnoreCase 原始行为
scenario("s7_empty_null_primitives");
page("determine(null)", nameOf(MediaTypes.determineMediaType(null))
  + "|isUnknown=" + bool(MediaTypes.determineMediaType(null) === MediaTypes.UNKNOWN));
page("determine(empty)", nameOf(MediaTypes.determineMediaType(""))
  + "|isUnknown=" + bool(MediaTypes.determineMediaType("") === MediaTypes.UNKNOWN));
page("byName(null)", nameOf(MediaTypes.getMediaTypeByName(null)));
page("byName(empty)", nameOf(MediaTypes.getMediaTypeByName("")));
const primitiveInputs: (string | null)[][] = [
  [null, ""], ["", ""], [null, ".a"], ["", "x"], ["a", ""], ["a", null],
  ["A", "a"], ["a", "A"], ["a.b", ".B"], [".htm", ".htm"], ["htm", ".htm"],
  ["book.html", "html"], ["book.html", ".html"], ["book.htm", ".html"],
];
for (const input of primitiveInputs) {
  const source: string | null = input[0];
  const suffix: string | null = input[1];
  page("endsWith(" + repr(source) + "," + repr(suffix) + ")", bool(endsWithIgnoreCase(source, suffix)));
}

// s8 共轭判定
scenario("s8_image_predicates");
for (const mediaType of table) {
  page("isBitmap(" + nameOf(mediaType) + ")", bool(MediaTypes.isBitmapImage(mediaType)));
  page("isImage(" + nameOf(mediaType) + ")", bool(MediaTypes.isImage(mediaType)));
}
page("isBitmap(null)", bool(MediaTypes.isBitmapImage(null)));
page("isImage(null)", bool(MediaTypes.isImage(null)));
const lookalike: MediaType = new MediaType("image/jpeg", ".jpg");
page("isBitmap(lookalike)", bool(MediaTypes.isBitmapImage(lookalike)));
page("isImage(lookalike)", bool(MediaTypes.isImage(lookalike)));

// s9 值对象
scenario("s9_value_object");
for (let i: number = 0; i < table.length; i++) {
  const mediaType: MediaType = table[i];
  const name: string | null = mediaType.getName();
  page("getName[" + i + "]", repr(mediaType.getName()));
  page("getDefault[" + i + "]", repr(mediaType.getDefaultExtension()));
  page("getExtensions[" + i + "]", exts(mediaType));
  page("hash[" + i + "]", String(mediaType.hashCode()));
  page("hashEqName[" + i + "]", bool(mediaType.hashCode() === (name === null ? 0 : javaStringHashCode(name))));
  page("toString[" + i + "]", repr(mediaType.toString()));
}
const xhtml: MediaType = MediaTypes.XHTML;
page("eq(same)", bool(xhtml.equals(xhtml)));
page("eq(copySameName)", bool(xhtml.equals(new MediaType("application/xhtml+xml", ".x", [".x"]))));
page("eq(diffName)", bool(xhtml.equals(MediaTypes.EPUB)));
page("eq(null)", bool(xhtml.equals(null)));
page("eq(string)", bool(xhtml.equals("application/xhtml+xml")));
const nullName: MediaType = new MediaType(null, ".n");
page("nullName.hash", String(nullName.hashCode()));
page("nullName.default", repr(nullName.getDefaultExtension()));
page("nullName.exts", exts(nullName));
page("nullName.getName", repr(nullName.getName()));
page("nullName.toString", repr(nullName.toString()));
try {
  page("nullName.equals", bool(nullName.equals(xhtml)));
} catch (error) {
  page("nullName.equals", "throws:" + javaClassName(error as Error));
}
const chinese: MediaType = new MediaType("中文/类型", ".cn");
page("cn.hash", String(chinese.hashCode()));
page("cn.toString", repr(chinese.toString()));
page("cn.eqSameName", bool(chinese.equals(new MediaType("中文/类型", ".other"))));
const shared: string[] = [".s1"];
const byCollection: MediaType = new MediaType("text/x-coll", ".s1", shared);
page("coll.exts", exts(byCollection));
page("coll.sameRef", bool(byCollection.getExtensions() === shared));

flush();
process.stdout.write(JSON.stringify(scenarios));
