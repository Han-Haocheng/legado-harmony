// cases/pdf-book-parser/src/replay.ts
// 用 Node 重放 src/pdfFile.ts，产出的 actual.json 与 harness/Main.kt 的 golden 同 shape、同行。
// 注意：这证明 TS 语义等价，不是 ArkTS 运行时等价（PIPELINE 硬性规则 8）。

import { Book, BookChapter, PageSource, PdfFile } from "./pdfFile.ts";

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

/** 手写页号区间 → <img src="N" > 行，不复用实现里的 stride 公式。 */
function imgs(from: number, to: number): string {
  let out = "";
  for (let page = from; page <= to; page++) {
    out += "<img src=" + "\"" + page + "\"" + " >" + "\n";
  }
  return out;
}

function book(url: string, name: string, origin: string): Book {
  const b = new Book();
  b.bookUrl = url;
  b.name = name;
  b.originName = origin;
  return b;
}

function chapter(index: number): BookChapter {
  const c = new BookChapter();
  c.index = index;
  return c;
}

function dump(s: string, file: PdfFile, expectedChapters: number, content: Map<number, string>): BookChapter[] {
  const list = file.getChapterList();
  row(s, "chapters=" + expect(s, "chapters", String(list.length), String(expectedChapters)));
  for (let i = 0; i < list.length; i++) {
    row(s, "ch" + i + "=" + expect(s, "ch" + i, list[i].title + "|" + list[i].url, "分段_" + i + "|pdf_" + i));
  }
  content.forEach((exp, i) => {
    // 章数为 0 时也要能探正文边界：用裸 index 造一个 chapter，不依赖 chapterList 长度
    const target = i < list.length ? list[i] : chapter(i);
    const got = file.getContent(target);
    row(s, "ctx" + i + "=" + expect(s, "ctx" + i, got === null ? "null" : got, exp));
  });
  return list;
}

// ---------- 01 pageCount=0 ----------
{
  const s = "01 pageCount=0：pageCount>0 守卫挡住，0 章";
  const f = new PdfFile(book("pdf://0", "", "空.pdf"), new PageSource(0));
  dump(s, f, 0, new Map<number, string>([[0, ""]]));
  void chapter(0);
}

// ---------- 02 pageCount=1 ----------
{
  const s = "02 pageCount=1：1 章，单页";
  const f = new PdfFile(book("pdf://1", "", "单页.pdf"), new PageSource(1));
  dump(s, f, 1, new Map<number, string>([[0, imgs(0, 0)]]));
}

// ---------- 03 pageCount=9 ----------
{
  const s = "03 pageCount=9：1 章（不足 PAGE_SIZE）";
  const f = new PdfFile(book("pdf://9", "", "九页.pdf"), new PageSource(9));
  dump(s, f, 1, new Map<number, string>([[0, imgs(0, 8)]]));
}

// ---------- 04 pageCount=10 ----------
{
  const s = "04 pageCount=10：1 章（整除边界，不是 2 章）";
  const f = new PdfFile(book("pdf://10", "", "十页.pdf"), new PageSource(10));
  dump(s, f, 1, new Map<number, string>([[0, imgs(0, 9)]]));
}

// ---------- 05 pageCount=11 ----------
{
  const s = "05 pageCount=11：2 章，末章仅 1 页";
  const f = new PdfFile(book("pdf://11", "", "十一页.pdf"), new PageSource(11));
  dump(s, f, 2, new Map<number, string>([[0, imgs(0, 9)], [1, imgs(10, 10)]]));
}

// ---------- 06 pageCount=20 ----------
{
  const s = "06 pageCount=20：2 章（整除边界）";
  const f = new PdfFile(book("pdf://20", "", "二十页.pdf"), new PageSource(20));
  dump(s, f, 2, new Map<number, string>([[0, imgs(0, 9)], [1, imgs(10, 19)]]));
}

// ---------- 07 pageCount=1334 ----------
{
  const s = "07 pageCount=1334：134 章（真机样本 kourindou.pdf）";
  const f = new PdfFile(book("pdf://1334", "神霊廟", "kourindou.pdf"), new PageSource(1334));
  dump(
    s,
    f,
    134,
    new Map<number, string>([
      [0, imgs(0, 9)],
      [1, imgs(10, 19)],
      [132, imgs(1320, 1329)],
      [133, imgs(1330, 1333)],
    ]),
  );
}

// ---------- 08 pageCount=-1 ----------
{
  const s = "08 pageCount=-1：非法页数，0 章";
  const f = new PdfFile(book("pdf://neg1", "", "负一.pdf"), new PageSource(-1));
  dump(s, f, 0, new Map<number, string>([[0, ""]]));
}

// ---------- 09 pageCount=-10 ----------
{
  const s = "09 pageCount=-10：非法页数，0 章";
  const f = new PdfFile(book("pdf://neg10", "", "负十.pdf"), new PageSource(-10));
  dump(s, f, 0, new Map<number, string>([[0, ""]]));
}

// ---------- 10 渲染器不可用 ----------
{
  const s = "10 渲染器不可用（非 PDF/损坏）：0 章 + intro=书籍导入异常 + name 不改写";
  const b = book("pdf://null", "", "文本.txt");
  const f = new PdfFile(b, null);
  dump(s, f, 0, new Map<number, string>([[0, "null"]]));
  const nameBefore = b.name;
  const callsBefore = f.coverCalls;
  f.upBookInfo();
  const calls = f.coverCalls - callsBefore;
  row(s, "nameBefore=" + expect(s, "nameBefore", nameBefore, ""));
  row(s, "intro=" + expect(s, "intro", b.intro === null ? "null" : b.intro, "书籍导入异常"));
  row(s, "coverCalls=" + expect(s, "coverCalls", String(calls), "0"));
}

// ---------- 11 name 为空 ----------
{
  const s = "11 upBookInfo：name 为空 → originName 去掉 .pdf";
  const b = book("pdf://11n", "", "未命名.pdf");
  const f = new PdfFile(b, new PageSource(1));
  const nameBefore = b.name;
  const callsBefore = f.coverCalls;
  f.upBookInfo();
  const calls = f.coverCalls - callsBefore;
  row(s, "nameBefore=" + expect(s, "nameBefore", nameBefore, ""));
  row(s, "intro=" + expect(s, "intro", b.intro === null ? "null" : b.intro, "null"));
  row(s, "coverCalls=" + expect(s, "coverCalls", String(calls), "1"));
  row(s, "nameAfter=" + expect(s, "nameAfter", b.name, "未命名"));
}

// ---------- 12 name 非空 ----------
{
  const s = "12 upBookInfo：name 非空 → 保持原书名";
  const b = book("pdf://12n", "已有书名", "已有书名.pdf");
  const f = new PdfFile(b, new PageSource(1));
  const nameBefore = b.name;
  const callsBefore = f.coverCalls;
  f.upBookInfo();
  const calls = f.coverCalls - callsBefore;
  row(s, "nameBefore=" + expect(s, "nameBefore", nameBefore, "已有书名"));
  row(s, "intro=" + expect(s, "intro", b.intro === null ? "null" : b.intro, "null"));
  row(s, "coverCalls=" + expect(s, "coverCalls", String(calls), "1"));
  row(s, "nameAfter=" + expect(s, "nameAfter", b.name, "已有书名"));
  row(s, "originAfter=" + expect(s, "originAfter", b.originName, "已有书名.pdf"));
}

void chapter;
process.stdout.write(JSON.stringify(scenarios) + "\n");
