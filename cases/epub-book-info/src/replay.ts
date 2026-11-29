// cases/epub-book-info/src/replay.ts
// 用 Node 重放 src/epubBookInfo.ts，产出的 actual.json 与 harness/Main.kt 的 golden 同 shape、同行。
// 注意：这证明 TS 语义等价，不是 ArkTS 运行时等价（PIPELINE 硬性规则 8）。

import { Author, Book, EpubBook, EpubFile, Metadata, readCreators } from "./epubBookInfo.ts";

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function row(name: string, line: string): void {
  for (const existing of scenarios) {
    if (existing.scenario === name) {
      existing.pages.push({ text: line });
      return;
    }
  }
  scenarios.push({ scenario: name, pages: [{ text: line }] });
}

function expect(s: string, label: string, actual: string, expected: string): string {
  if (actual !== expected) {
    throw new Error(s + " " + label + " 手算=" + expected + " 实际=" + actual);
  }
  return actual;
}

function expectInt(s: string, label: string, actual: number, expected: number): string {
  if (actual !== expected) {
    throw new Error(s + " " + label + " 手算=" + expected + " 实际=" + actual);
  }
  return String(actual);
}

function book(url: string, name: string, origin: string, intro: string | null = null): Book {
  const b = new Book();
  b.bookUrl = url;
  b.name = name;
  b.originName = origin;
  b.intro = intro;
  return b;
}

function metadata(titles: Array<string>, authors: Array<Author>, descriptions: Array<string>): Metadata {
  const m = new Metadata();
  m.titles = titles;
  m.authors = authors;
  m.descriptions = descriptions;
  return m;
}

function epub(m: Metadata | null): EpubBook | null {
  if (m === null) return null;
  const e = new EpubBook();
  e.metadata = m;
  return e;
}

function run1(s: string, b: Book, m: Metadata | null): number {
  const f = new EpubFile(b);
  f.epubBook = epub(m);
  f.upBookInfo();
  return f.coverCalls;
}

// ---------- 01 firstTitle 非空 ----------
{
  const s = "01 firstTitle 非空：name 取 firstTitle，作者/简介各取 [0]";
  const b = book("epub://01", "", "三体.epub");
  const calls = run1(s, b, metadata(["三体"], [new Author("刘慈欣")], ["科幻小说"]));
  row(s, "name=" + expect(s, "name", b.name, "三体"));
  row(s, "author=" + expect(s, "author", b.author, "刘慈欣"));
  row(s, "intro=" + expect(s, "intro", b.intro ?? "null", "科幻小说"));
  row(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1));
}

// ---------- 02 元数据全空 ----------
{
  const s = "02 元数据全空：name 回落 originName 去 .epub，author 不动，intro 保持 null";
  const b = book("epub://02", "", "无名.epub");
  const calls = run1(s, b, metadata([], [], []));
  row(s, "name=" + expect(s, "name", b.name, "无名"));
  row(s, "author=" + expect(s, "author", b.author, ""));
  row(s, "intro=" + expect(s, "intro", b.intro ?? "null", "null"));
  row(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1));
}

// ---------- 03 originName 含多个 .epub ----------
{
  const s = "03 originName 含多个 .epub：Kotlin String.replace 是全部替换";
  const b = book("epub://03", "", "a.epub.epub");
  run1(s, b, metadata([], [], []));
  row(s, "originName=" + expect(s, "originName", b.originName, "a.epub.epub"));
  row(s, "name=" + expect(s, "name", b.name, "a"));
}

// ---------- 04 titles 全空白 ----------
{
  const s = '04 titles 全空白：firstTitle 返回 ""，name 走 originName';
  const b = book("epub://04", "", "空白.epub");
  const calls = run1(s, b, metadata(["", "  ", "\t"], [], []));
  row(s, "name=" + expect(s, "name", b.name, "空白"));
  row(s, "author=" + expect(s, "author", b.author, ""));
  row(s, "intro=" + expect(s, "intro", b.intro ?? "null", "null"));
  row(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1));
}

// ---------- 05 titles 首个空白、次个非空 ----------
{
  const s = "05 titles 首个空白次个非空：取首个非空白且不 trim（前后各留一空格）";
  const b = book("epub://05", "", "红楼梦.epub");
  run1(s, b, metadata(["  ", " 红楼梦 "], [], []));
  row(s, "nameLen=" + expectInt(s, "nameLen", b.name.length, 5));
  row(s, "name=" + expect(s, "name", b.name, " 红楼梦 "));
}

// ---------- 06 多作者 ----------
{
  const s = "06 多作者：只用 authors[0]，第二个作者不参与";
  const b = book("epub://06", "", "多作者.epub");
  run1(s, b, metadata([], [new Author("甲"), new Author("乙", "丙")], []));
  row(s, "author=" + expect(s, "author", b.author, "甲"));
  row(s, "authorLen=" + expectInt(s, "authorLen", b.author.length, 1));
}

// ---------- 07 双字段作者 ----------
{
  const s = '07 双字段作者：toString = "姓, 名"，内部逗号保留（只吃行首/行尾 ", "）';
  const b = book("epub://07", "", "双字段.epub");
  run1(s, b, metadata([], [new Author("三", "张")], []));
  row(s, "author=" + expect(s, "author", b.author, "张, 三"));
  row(s, "authorLen=" + expectInt(s, "authorLen", b.author.length, 4));
}

// ---------- 08 多简介 ----------
{
  const s = "08 多简介：只用 descriptions[0]，第二段不参与";
  const b = book("epub://08", "", "多简介.epub");
  run1(s, b, metadata([], [], ["第一段", "第二段"]));
  row(s, "intro=" + expect(s, "intro", b.intro ?? "null", "第一段"));
  row(s, "introLen=" + expectInt(s, "introLen", b.intro?.length ?? -1, 3));
}

// ---------- 09 descriptions 为空 ----------
{
  const s = "09 descriptions 为空：intro 保持原值，不写任何回退文案";
  const b = book("epub://09", "", "保持.epub", "原简介");
  run1(s, b, metadata([], [], []));
  row(s, "intro=" + expect(s, "intro", b.intro ?? "null", "原简介"));
  row(s, "introLen=" + expectInt(s, "introLen", b.intro?.length ?? -1, 3));
}

// ---------- 10 epubBook 为 null ----------
{
  const s = "10 epubBook 为 null：intro=书籍导入异常，name/author 不改写，不取封面";
  const b = book("epub://10", "原名", "原名.epub");
  const f = new EpubFile(b);
  f.epubBook = null;
  EpubFile.eFile = f;
  const eFileBefore = EpubFile.eFile?.book?.bookUrl ?? "null";
  f.upBookInfo();
  const calls = f.coverCalls;
  const eFileAfter = EpubFile.eFile?.book?.bookUrl ?? "null";
  row(s, "eFileBefore=" + expect(s, "eFileBefore", eFileBefore, "epub://10"));
  row(s, "intro=" + expect(s, "intro", b.intro ?? "null", "书籍导入异常"));
  row(s, "name=" + expect(s, "name", b.name, "原名"));
  row(s, "author=" + expect(s, "author", b.author, ""));
  row(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 0));
  row(s, "eFileAfter=" + expect(s, "eFileAfter", eFileAfter, "null"));
}

// ---------- 11 描述为空串 ----------
{
  const s = "11 描述为空串：非空列表就写回，intro 被清成空串（不是 null）";
  const b = book("epub://11", "", "空串.epub", "原简介");
  run1(s, b, metadata([], [], [""]));
  row(s, "intro=" + expect(s, "intro", b.intro ?? "null", ""));
  row(s, "introLen=" + expectInt(s, "introLen", b.intro?.length ?? -1, 0));
}

// ---------- 12 作者两字段全空 ----------
{
  const s = '12 作者两字段全空：toString 得 ", "，行首正则吃掉后 author 为空串';
  const b = book("epub://12", "", "空作者.epub");
  run1(s, b, metadata([], [new Author("", "")], []));
  row(s, "author=" + expect(s, "author", b.author, ""));
  row(s, "authorLen=" + expectInt(s, "authorLen", b.author.length, 0));
}

// ---------- 13 简介形似标签但非 XML ----------
{
  const s = "13 简介形似标签但结尾不是 >：isXml=false，按纯文本原样写入";
  const b = book("epub://13", "", "半标签.epub");
  run1(s, b, metadata([], [], ["<未>完"]));
  row(s, "intro=" + expect(s, "intro", b.intro ?? "null", "<未>完"));
  row(s, "introLen=" + expectInt(s, "introLen", b.intro?.length ?? -1, 4));
}


// ---------- 14 dc:creator 单名 ----------
// 14-19 走的是转写出来的 readCreators / createAuthor（上游 PackageDocumentMetadataReader:145-196），
// 与 harness 里反射真跑上游 Java reader 的口径对齐：同一份 OPF 文本 → 同一 Author → 同一 toString。
{
  const s = "14 dc:creator 单名刘慈欣：走 Author(singleName)，toString 尾部逗号空格由正则吃掉";
  const b = book("epub://14", "", "三体.epub");
  const creators = readCreators(["刘慈欣"]);
  row(s, "creators=" + expectInt(s, "creators", creators.length, 1));
  row(s, "firstname=" + expect(s, "firstname", creators[0].firstname, ""));
  row(s, "lastname=" + expect(s, "lastname", creators[0].lastname, "刘慈欣"));
  row(s, "toString=" + expect(s, "toString", creators[0].toString(), "刘慈欣, "));
  const calls = run1(s, b, metadata([], creators, []));
  row(s, "author=" + expect(s, "author", b.author, "刘慈欣"));
  row(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1));
}

// ---------- 15 单个空格：只在最后一个空格处切 ----------
{
  const s = "15 dc:creator 张 三：lastIndexOf(空格) 切出 firstname=张 lastname=三，toString=三, 张";
  const b = book("epub://15", "", "张三.epub");
  const creators = readCreators(["张 三"]);
  row(s, "firstname=" + expect(s, "firstname", creators[0].firstname, "张"));
  row(s, "lastname=" + expect(s, "lastname", creators[0].lastname, "三"));
  row(s, "toString=" + expect(s, "toString", creators[0].toString(), "三, 张"));
  const calls = run1(s, b, metadata([], creators, []));
  row(s, "author=" + expect(s, "author", b.author, "三, 张"));
  row(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1));
}

// ---------- 16 多空格名：只切最后一个空格 ----------
{
  const s = "16 dc:creator J. K. Rowling：只切最后一个空格，firstname 保留 J. K.";
  const b = book("epub://16", "", "hp.epub");
  const creators = readCreators(["J. K. Rowling"]);
  row(s, "firstname=" + expect(s, "firstname", creators[0].firstname, "J. K."));
  row(s, "lastname=" + expect(s, "lastname", creators[0].lastname, "Rowling"));
  row(s, "toString=" + expect(s, "toString", creators[0].toString(), "Rowling, J. K."));
  const calls = run1(s, b, metadata([], creators, []));
  row(s, "author=" + expect(s, "author", b.author, "Rowling, J. K."));
  row(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1));
}

// ---------- 17 尾部空格：readCreators 先 javaTrim，空格撑不到 createAuthor ----------
{
  const s = "17 dc:creator 张三 带尾部空格：DOMUtil 取文本时已 trim，仍按单名处理";
  const b = book("epub://17", "", "张三.epub");
  const creators = readCreators(["张三 "]);
  row(s, "creators=" + expectInt(s, "creators", creators.length, 1));
  row(s, "lastname=" + expect(s, "lastname", creators[0].lastname, "张三"));
  row(s, "toString=" + expect(s, "toString", creators[0].toString(), "张三, "));
  const calls = run1(s, b, metadata([], creators, []));
  row(s, "author=" + expect(s, "author", b.author, "张三"));
  row(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1));
}

// ---------- 18 全空白作者：createAuthor 返回 null ----------
{
  const s = "18 dc:creator 全空白：createAuthor 返回 null，authors 为空，book.author 保持原值";
  const b = book("epub://18", "", "空白.epub");
  b.author = "原值";
  const creators = readCreators(["   "]);
  row(s, "creators=" + expectInt(s, "creators", creators.length, 0));
  // 与 harness 同序：先钉住调用前 author 未被改写，再跑 upBookInfo。
  row(s, "author=" + expect(s, "author", b.author, "原值"));
  const calls = run1(s, b, metadata([], creators, []));
  row(s, "name=" + expect(s, "name", b.name, "空白"));
  row(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1));
}

// ---------- 19 多作者：readCreators 全收，upBookInfo 只取 [0] ----------
{
  const s = "19 两个 dc:creator：readCreators 保序全收，upBookInfo 只消费 authors[0]";
  const b = book("epub://19", "", "合著.epub");
  const creators = readCreators(["甲 一", "乙 二"]);
  row(s, "creators=" + expectInt(s, "creators", creators.length, 2));
  row(s, "first=" + expect(s, "first", creators[0].toString(), "一, 甲"));
  row(s, "second=" + expect(s, "second", creators[1].toString(), "二, 乙"));
  const calls = run1(s, b, metadata([], creators, []));
  row(s, "author=" + expect(s, "author", b.author, "一, 甲"));
  row(s, "coverCalls=" + expectInt(s, "coverCalls", calls, 1));
}

process.stdout.write(JSON.stringify(scenarios) + "\n");
