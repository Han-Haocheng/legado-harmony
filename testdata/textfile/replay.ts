// 保真重放：读 golden.json 的场景表，用 ts/TextFile.ts 重跑，按 src/Main.kt 的渲染格式
// 输出 [{ scenario, pages: [{ text }] }] 到 actual.json。
//
// 场景输入逐字复制 src/Main.kt 的 19 个场景（文件、charset、tocUrl、规则、探测结果、旋钮全同）；
// golden 里有、这里没有的场景 → 直接失败，避免“没得比就通过”。
//
// 运行：node replay.ts [golden.json] [actual.json] [implModule]
//   默认 golden.json / actual.json 在本目录，implModule 默认 ts/TextFile.ts；
//   传 ets-parity/TextFile.ts 即可对 ArkTS 版（.ets 的 .ts 副本）做同一份重放。

import { readFileSync, writeFileSync } from "node:fs";
import { createHash } from "node:crypto";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";
import { Book, BookChapter, TxtTocRule } from "./ts/Models.ts";
import { InputStream } from "./ts/Utils.ts";

interface GoldenEntry {
  scenario: string;
  pages: { text: string }[];
}

interface TextFileApi {
  getChapterList(): BookChapter[];
  getContent(chapter: BookChapter): string;
}

interface TextFileCtor {
  new (
    book: Book,
    openStream: () => InputStream,
    tocRules: TxtTocRule[],
    maxLengthWithNoTocSetting: number,
    detectCharset: (bytes: Uint8Array) => string,
    txtBufferSize?: number,
  ): TextFileApi;
}

interface ImplModule {
  TextFile: TextFileCtor;
}

const here: string = dirname(fileURLToPath(import.meta.url));
const goldenPath: string = process.argv[2] !== undefined ? process.argv[2] : join(here, "golden.json");
const actualPath: string = process.argv[3] !== undefined ? process.argv[3] : join(here, "actual.json");
const implPath: string = process.argv[4] !== undefined ? process.argv[4] : join(here, "ts", "TextFile.ts");
const dataDir: string = join(here, "data");

// 与 src/Main.kt 完全一致的规则常量
const RULE_CH = "^第[零一二三四五六七八九十百千万0-9]+[章节回卷集部篇].*$";
const RULE_LOOSE = "^第.章.*$";
const RULE_INVALID = "第[";
const RULE_NO_MATCH = "^第[0-9]+节";
const VOLUME_RULE = "^第[零一二三四五六七八九十]+卷.*$";

function ruleCh(serial: number): TxtTocRule {
  return new TxtTocRule(serial, "ch" + serial, RULE_CH, "", null, serial, true);
}

function ruleChVolume(serial: number): TxtTocRule {
  return new TxtTocRule(serial, "chvol" + serial, RULE_CH, VOLUME_RULE, null, serial, true);
}

function ruleLoose(serial: number): TxtTocRule {
  return new TxtTocRule(serial, "loose" + serial, RULE_LOOSE, "", null, serial, true);
}

function ruleInvalid(serial: number): TxtTocRule {
  return new TxtTocRule(serial, "invalid" + serial, RULE_INVALID, "", null, serial, true);
}

function ruleNoMatch(serial: number): TxtTocRule {
  return new TxtTocRule(serial, "nomatch" + serial, RULE_NO_MATCH, "", null, serial, true);
}

class Ctx {
  readonly file: string;
  readonly book: Book;
  readonly textFile: TextFileApi;

  constructor(
    file: string,
    charset: string | null,
    tocUrl: string,
    rules: TxtTocRule[],
    detected: string,
    split: boolean = false,
    modified: boolean = false,
    txtBufferSize: number = 8 * 1024 * 1024,
    maxNoToc: number = 3000,
  ) {
    this.file = file;
    const book = new Book(
      "file:///textfile-case/" + file,
      file,
      file,
      charset,
      tocUrl,
      null,
      null,
      0,
      false,
      null,
      false,
      modified,
    );
    book.setSplitLongChapter(split);
    this.book = book;
    const TextFileImpl: TextFileCtor = (implModule as ImplModule).TextFile;
    this.textFile = new TextFileImpl(
      book,
      (): InputStream => new InputStream(new Uint8Array(readFileSync(join(dataDir, file)))),
      rules,
      maxNoToc,
      (_bytes: Uint8Array): string => detected,
      txtBufferSize,
    );
  }

  toc(): BookChapter[] {
    return this.textFile.getChapterList();
  }

  content(toc: BookChapter[], i: number): string {
    return this.textFile.getContent(toc[i]);
  }
}

function esc(s: string | null): string {
  if (s === null) {
    return "null";
  }
  let out = "\"";
  for (let i = 0; i < s.length; i++) {
    const c = s.charAt(i);
    const code = s.charCodeAt(i);
    if (c === "\\") {
      out += "\\\\";
    } else if (c === "\"") {
      out += "\\\"";
    } else if (c === "\n") {
      out += "\\n";
    } else if (c === "\r") {
      out += "\\r";
    } else if (c === "\t") {
      out += "\\t";
    } else if (code < 0x20) {
      let hex = code.toString(16);
      while (hex.length < 4) {
        hex = "0" + hex;
      }
      out += "\\u" + hex;
    } else {
      out += c;
    }
  }
  return out + "\"";
}

function sha256(s: string): string {
  return createHash("sha256").update(Buffer.from(s, "utf8")).digest("hex");
}

function bookPage(book: Book, toc: BookChapter[]): string {
  return "book|n=" + toc.length + "|wc=" + esc(book.wordCount) + "|cs=" + esc(book.charset)
    + "|tu=" + esc(book.tocUrl) + "|intro=" + esc(book.intro);
}

function chapterPage(i: number, ch: BookChapter): string {
  return "ch|i=" + i + "|t=" + esc(ch.title) + "|s=" + ch.start + "|e=" + ch.end
    + "|w=" + esc(ch.wordCount) + "|v=" + ch.isVolume + "|l=" + ch.tocLevel
    + "|u=" + esc(ch.url) + "|b=" + esc(ch.bookUrl) + "|x=" + ch.index;
}

function contentPage(i: number, text: string): string {
  const body = text.length <= 200
    ? "|txt=" + esc(text)
    : "|sha=" + sha256(text) + "|head=" + esc(text.substring(0, 60));
  return "ct|i=" + i + "|len=" + text.length + body;
}

function errorPage(e: Error): string {
  return "err|" + (e as object).constructor.name;
}

const implUrl: string = pathToFileURL(resolve(process.cwd(), implPath)).href;
const implModule: unknown = await import(implUrl);

const golden: GoldenEntry[] = JSON.parse(readFileSync(goldenPath, "utf8")) as GoldenEntry[];
const pagesByName: Map<string, string[]> = new Map<string, string[]>();

function emit(name: string, pages: string[]): void {
  pagesByName.set(name, pages);
}

function tocScenario(name: string, ctx: Ctx, contentIndexes: number[] = []): void {
  const toc = ctx.toc();
  const pages: string[] = [bookPage(ctx.book, toc)];
  for (let i = 0; i < toc.length; i++) {
    pages.push(chapterPage(i, toc[i]));
  }
  for (let i = 0; i < contentIndexes.length; i++) {
    pages.push(contentPage(contentIndexes[i], ctx.content(toc, contentIndexes[i])));
  }
  emit(name, pages);
}

function errorScenario(name: string, ctx: Ctx): void {
  try {
    ctx.toc();
    emit(name, ["no-error"]);
  } catch (e) {
    emit(name, [errorPage(e as Error)]);
  }
}

// ---- 与 src/Main.kt 的 19 个场景一一对应（顺序、输入全同）----
tocScenario("s01_utf8_probe",
  new Ctx("utf8_chapters.txt", "UTF-8", "", [ruleCh(1), ruleLoose(2)], "UTF-8"));
tocScenario("s02_utf8_fastpath",
  new Ctx("utf8_chapters.txt", "UTF-8", RULE_CH, [ruleCh(1)], "UTF-8"));
tocScenario("s03_gbk_detect",
  new Ctx("gbk_chapters.txt", null, "", [ruleCh(1)], "GBK"), [0, 1, 2]);
tocScenario("s04_gbk_notoc",
  new Ctx("gbk_chapters.txt", "GBK", "", [ruleNoMatch(1)], "GBK"));
tocScenario("s05_utf8_bom",
  new Ctx("utf8_bom.txt", "UTF-8", RULE_CH, [ruleCh(1)], "UTF-8"));
tocScenario("s06_utf8_bom_notoc",
  new Ctx("utf8_bom.txt", "UTF-8", "", [ruleNoMatch(1)], "UTF-8"));
tocScenario("s07_crlf",
  new Ctx("crlf_chapters.txt", "UTF-8", RULE_CH, [ruleCh(1)], "UTF-8"), [0, 1]);
tocScenario("s08_no_chapters",
  new Ctx("no_chapters.txt", "UTF-8", "", [], "UTF-8"));
errorScenario("s09_empty", new Ctx("empty.txt", "UTF-8", "", [], "UTF-8"));
tocScenario("s10_longline",
  new Ctx("longline.txt", "UTF-8", "", [], "UTF-8"), [0, 1]);
tocScenario("s11_large_split",
  new Ctx("large.txt", "UTF-8", RULE_CH, [ruleCh(1)], "UTF-8", true));
tocScenario("s12_large_split_last",
  new Ctx("large_last.txt", "UTF-8", RULE_CH, [ruleCh(1)], "UTF-8", true));
tocScenario("s13_volume_rule",
  new Ctx("volume.txt", "UTF-8", RULE_CH, [ruleChVolume(1)], "UTF-8"));
tocScenario("s14_volume_norule",
  new Ctx("volume.txt", "UTF-8", RULE_CH, [ruleCh(1)], "UTF-8"));
tocScenario("s15_invalid_rule",
  new Ctx("utf8_chapters.txt", "UTF-8", "", [ruleInvalid(1), ruleCh(2)], "UTF-8"));
tocScenario("s16_content_buffer",
  new Ctx("no_chapters.txt", "UTF-8", "", [], "UTF-8", false, false, 1000), [0, 3, 1, 4]);
tocScenario("s17_modified",
  new Ctx("utf8_chapters.txt", "UTF-8", RULE_CH, [ruleCh(1)], "UTF-8", false, true));
tocScenario("s18_long_preface",
  new Ctx("long_preface.txt", "UTF-8", RULE_CH, [ruleCh(1)], "UTF-8"));
tocScenario("s19_content_in_buffer",
  new Ctx("utf8_chapters.txt", "UTF-8", RULE_CH, [ruleCh(1)], "UTF-8", false, false, 1000), [0, 1, 2]);

const actual: object[] = [];
for (let i = 0; i < golden.length; i++) {
  const name = golden[i].scenario;
  const pages = pagesByName.get(name);
  if (pages === undefined) {
    throw new Error("golden 里的场景没有对应的重放输入：" + name);
  }
  actual.push({
    scenario: name,
    pages: pages.map((text: string): object => ({ text: text })),
  });
}

writeFileSync(actualPath, JSON.stringify(actual) + "\n", "utf8");
console.log("replay: " + actual.length + " 个场景  impl=" + implPath + "  -> " + actualPath);
