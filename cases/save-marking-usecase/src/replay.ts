// 重放：与 harness/Main.kt 的 14 场景一一对应，输入相同、行格式相同（42 项）。
// 本文件不含期望值：期望值冻结在 golden.json，由 verify-fidelity 比对。
import { MarkingJson, Md5, SaveMarkingUseCase } from "./store.ts";
import type { BookMarking, BookMarkingGateway, TextProcessAnchor, TextProcessStyle } from "./store.ts";

interface Scenario {
  scenario: string;
  pages: { text: string }[];
}

const out: Scenario[] = [];

function scenario(name: string, lines: string[]): void {
  const pages: { text: string }[] = [];
  for (const line of lines) {
    pages.push({ text: line });
  }
  out.push({ scenario: name, pages: pages });
}

const UUID_RE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/u;

/** BookMarkingGateway 的内存替身：与 harness 的 MemoryGateway 同义（含调用流水）。 */
class MemoryGateway implements BookMarkingGateway {
  marks: BookMarking[] = [];
  calls: string[] = [];
  bookQueries: string[] = [];

  getByBook(bookName: string, bookAuthor: string, chapterIndex: number | null): BookMarking[] {
    this.calls.push("getByBook");
    this.bookQueries.push(bookName + "|" + bookAuthor + "|" + (chapterIndex === null ? "null" : String(chapterIndex)));
    const result: BookMarking[] = [];
    for (const mark of this.marks) {
      if (mark.bookName !== bookName || mark.bookAuthor !== bookAuthor) {
        continue;
      }
      if (chapterIndex !== null && mark.chapterIndex !== chapterIndex) {
        continue;
      }
      result.push(mark);
    }
    return result;
  }

  getById(id: string): BookMarking | null {
    this.calls.push("getById:" + mask(id));
    for (const mark of this.marks) {
      if (mark.id === id) {
        return mark;
      }
    }
    return null;
  }

  upsert(bookMarking: BookMarking): void {
    this.calls.push("upsert:" + mask(bookMarking.id));
    for (let i = 0; i < this.marks.length; i++) {
      if (this.marks[i].id === bookMarking.id) {
        this.marks[i] = bookMarking;
        return;
      }
    }
    this.marks.push(bookMarking);
  }

  setEnabled(id: string, enabled: boolean): void {
    this.calls.push("setEnabled:" + mask(id) + ":" + String(enabled));
  }

  delete(id: string): void {
    this.calls.push("delete:" + mask(id));
    const kept: BookMarking[] = [];
    for (const mark of this.marks) {
      if (mark.id !== id) {
        kept.push(mark);
      }
    }
    this.marks = kept;
  }
}

/** 调用流水里的 id 做遮蔽：新增标记的 uuid 是随机的，原值会让 golden 两次运行不一致。 */
function mask(id: string): string {
  return UUID_RE.test(id) ? "uuid" : id;
}

function style(
  underlineMode: number = 0,
  underlineColor: number | null = null,
  bgColor: number | null = null,
  textColor: number | null = null,
  underlineWidth: number = 1,
  underlineOffset: number = 2,
  underlineSvgPath: string | null = null,
): TextProcessStyle {
  return {
    textColor: textColor,
    bgColor: bgColor,
    underlineMode: underlineMode,
    underlineColor: underlineColor,
    underlineWidth: underlineWidth,
    underlineOffset: underlineOffset,
    underlineSvgPath: underlineSvgPath,
  };
}

function markLine(mark: BookMarking): string {
  return "url=" + mark.bookUrl + "|name=" + mark.bookName + "|author=" + mark.bookAuthor +
    "|ci=" + (mark.chapterIndex === null ? "null" : String(mark.chapterIndex)) +
    "|cn=" + mark.chapterName + "|note=" + mark.note + "|en=" + String(mark.enabled) +
    "|anchor=" + mark.anchorJson + "|style=" + (mark.styleJson === null ? "null" : mark.styleJson);
}

function idLine(mark: BookMarking): string {
  const version = mark.id.length === 36 ? mark.id.charAt(14) : "-";
  return "idLen=" + String(mark.id.length) + "|idShape=" + String(UUID_RE.test(mark.id)) + "|idVersion=" + version;
}

function timeLine(mark: BookMarking): string {
  return "createdEqUpdated=" + String(mark.createdAt === mark.updatedAt) +
    "|updatedGteCreated=" + String(mark.updatedAt >= mark.createdAt);
}

function seed(
  id: string,
  bookUrl: string,
  bookName: string,
  bookAuthor: string,
  chapterIndex: number,
  chapterPosition: number | null,
  selectedText: string,
  chapterName: string,
  note: string,
  markStyle: TextProcessStyle,
  enabled: boolean = true,
  createdAt: number = 1000,
  rawAnchorJson: string | null = null,
): BookMarking {
  const anchor: TextProcessAnchor = {
    chapterIndex: chapterIndex,
    chapterPosition: chapterPosition,
    selectedText: selectedText,
    contextBefore: "",
    contextAfter: "",
    normalizedTextHash: Md5.encode(selectedText),
  };
  return {
    id: id,
    bookUrl: bookUrl,
    bookName: bookName,
    bookAuthor: bookAuthor,
    chapterIndex: chapterIndex,
    anchorJson: rawAnchorJson === null ? MarkingJson.anchorJson(anchor) : rawAnchorJson,
    styleJson: MarkingJson.styleJson(markStyle),
    note: note,
    chapterName: chapterName,
    enabled: enabled,
    createdAt: createdAt,
    updatedAt: createdAt,
  };
}

async function run(): Promise<void> {
  // s1 新增：空白归一化 + anchor/style JSON 形状 + id 形状
  {
    const gw = new MemoryGateway();
    const uc = new SaveMarkingUseCase(gw);
    const mark = await uc.save("Book One", "Author A", "src-1", 1, 10, "  Hello World  ", style(), "第一章", "备注一", "前文", "后文");
    scenario("s1_save_new", [
      markLine(mark),
      "id=" + idLine(mark),
      "time=" + timeLine(mark),
      "normalized=" + (MarkingJson.parseAnchor(mark.anchorJson) === null ? "null" : (MarkingJson.parseAnchor(mark.anchorJson) as TextProcessAnchor).selectedText),
      "calls=" + gw.calls.join(",") + "|stored=" + String(gw.marks.length),
    ]);
  }

  // s2 同锚点已存在：原地更新
  {
    const gw = new MemoryGateway();
    gw.marks.push(seed("seed-1", "old-src", "Book One", "Author A", 1, 10, "Hello World", "旧章", "旧备注", style(1, 0xff0000ff), false));
    const uc = new SaveMarkingUseCase(gw);
    const mark = await uc.save("Book One", "Author A", "new-src", 1, 10, " Hello World ", style(3, 0xffff0000), "", "新备注", "新前文", "");
    scenario("s2_update_existing", [
      markLine(mark),
      "id=" + mark.id + "|createdAt=" + String(mark.createdAt) + "|updatedGtCreated=" + String(mark.updatedAt > mark.createdAt),
      "calls=" + gw.calls.join(",") + "|stored=" + String(gw.marks.length),
      "storedId=" + (gw.marks.length > 0 ? gw.marks[0].id : "null"),
    ]);
  }

  // s3 传了 chapterName 就用传入值
  {
    const gw = new MemoryGateway();
    gw.marks.push(seed("seed-2", "s", "B", "A", 2, 5, "Hello World", "旧章", "", style()));
    const uc = new SaveMarkingUseCase(gw);
    const mark = await uc.save("B", "A", "s", 2, 5, "Hello World", style(), "新章");
    scenario("s3_chapter_name_given", ["cn=" + mark.chapterName + "|id=" + mark.id + "|stored=" + String(gw.marks.length)]);
  }

  // s4 选中文本归一化后为空白：require 抛 IllegalArgumentException
  {
    const gw = new MemoryGateway();
    const uc = new SaveMarkingUseCase(gw);
    let text = "no-throw";
    try {
      await uc.save("B", "A", "u", 1, 2, "  \t \n  ", style());
    } catch (error) {
      const failure = error as Error;
      text = failure.name + "|msg=" + (failure.message === undefined ? "null" : failure.message);
    }
    scenario("s4_require_blank", ["ex=" + text, "calls=" + gw.calls.join(",") + "|stored=" + String(gw.marks.length)]);
  }

  // s5 归一化细节
  {
    const gw = new MemoryGateway();
    const uc = new SaveMarkingUseCase(gw);
    const mark = await uc.save("B", "A", "u", 1, 3, " a\tb \n c\u3000d ", style());
    const anchor = MarkingJson.parseAnchor(mark.anchorJson);
    const normalized = anchor === null ? "null" : anchor.selectedText;
    scenario("s5_normalize", [
      "normalized=" + normalized.split("\n").join("<LF>").split("\t").join("<TAB>"),
      markLine(mark),
    ]);
  }

  // s6 按锚点命中
  {
    const gw = new MemoryGateway();
    gw.marks.push(seed("seed-a", "s", "B", "A", 1, 10, "Hello World", "c", "", style()));
    const uc = new SaveMarkingUseCase(gw);
    const hit = await uc.find("B", "A", 1, 10, "\t Hello World\u3000");
    scenario("s6_find_hit", [
      "id=" + (hit === null ? "null" : hit.id),
      "anchor=" + (hit === null ? "null" : hit.anchorJson),
      "queries=" + gw.bookQueries.join(","),
    ]);
  }

  // s7 位置或章节不同：不命中
  {
    const gw = new MemoryGateway();
    gw.marks.push(seed("seed-b", "s", "B", "A", 1, 10, "Hello World", "c", "", style()));
    const uc = new SaveMarkingUseCase(gw);
    const byPosition = await uc.find("B", "A", 1, 11, "Hello World");
    const byChapter = await uc.find("B", "A", 2, 10, "Hello World");
    scenario("s7_find_miss", [
      "byPosition=" + (byPosition === null ? "null" : byPosition.id),
      "byChapter=" + (byChapter === null ? "null" : byChapter.id),
      "queries=" + gw.bookQueries.join(","),
    ]);
  }

  // s8 anchorJson 不可解析或缺字段
  {
    const gw = new MemoryGateway();
    gw.marks.push(seed("seed-broken", "s", "B", "A", 1, 10, "Hello World", "c", "", style(), true, 1000, "not-a-json"));
    gw.marks.push(seed("seed-empty", "s", "B", "A", 1, 10, "Hello World", "c", "", style(), true, 1000, "{}"));
    const uc = new SaveMarkingUseCase(gw);
    const hit = await uc.find("B", "A", 1, 10, "Hello World");
    scenario("s8_broken_anchor", ["id=" + (hit === null ? "null" : hit.id), "stored=" + String(gw.marks.length)]);
  }

  // s9 findById
  {
    const gw = new MemoryGateway();
    gw.marks.push(seed("seed-c", "u-9", "B", "A", 1, 1, "x", "c", "n", style()));
    const uc = new SaveMarkingUseCase(gw);
    const hit = await uc.findById("seed-c");
    const miss = await uc.findById("no-such-id");
    scenario("s9_find_by_id", [
      "hit=" + (hit === null ? "null" : hit.id + "|" + hit.bookUrl),
      "miss=" + (miss === null ? "null" : miss.id),
      "calls=" + gw.calls.join(","),
    ]);
  }

  // s10 delete
  {
    const gw = new MemoryGateway();
    gw.marks.push(seed("seed-d", "s", "B", "A", 1, 1, "x", "c", "", style()));
    const uc = new SaveMarkingUseCase(gw);
    await uc.delete("seed-d");
    scenario("s10_delete", ["stored=" + String(gw.marks.length) + "|calls=" + gw.calls.join(",")]);
  }

  // s11 MD5 向量
  scenario("s11_md5_vectors", [
    "empty=" + Md5.encode(""),
    "abc=" + Md5.encode("abc"),
    "cn=" + Md5.encode("中文标记"),
    "ws=" + Md5.encode("a\tb\nc"),
  ]);

  // s12 styleJson
  {
    const variants: { name: string; style: TextProcessStyle }[] = [
      { name: "solid", style: style(1, 0xff63c37d) },
      { name: "wave", style: style(3, 0xff00ff00, null, null, 1.5, 3.25) },
      { name: "bg", style: style(0, null, 0x3363c37d) },
      { name: "text", style: style(0, null, null, 0xff112233) },
      { name: "svg", style: style(2, null, null, null, 2, 2, "M0 0 L10 10") },
      { name: "defaults", style: style() },
    ];
    const lines: string[] = [];
    for (let index = 0; index < variants.length; index++) {
      const gw = new MemoryGateway();
      const uc = new SaveMarkingUseCase(gw);
      const mark = await uc.save("B", "A", "u", 1, 100 + index, "text-" + String(index), variants[index].style);
      lines.push(variants[index].name + "=" + (mark.styleJson === null ? "null" : mark.styleJson));
    }
    scenario("s12_style_json", lines);
  }

  // s13 同锚点连续两次保存
  {
    const gw = new MemoryGateway();
    const uc = new SaveMarkingUseCase(gw);
    const first = await uc.save("B", "A", "u", 1, 10, "Hello World", style(), "", "first");
    const second = await uc.save("B", "A", "u", 1, 10, "Hello World", style(1, 0xff00ff00), "", "second");
    scenario("s13_double_save", [
      "stored=" + String(gw.marks.length) + "|sameId=" + String(first.id === second.id) + "|idLen=" + String(second.id.length),
      markLine(second),
      "calls=" + gw.calls.join(","),
      "createdAtPreserved=" + String(first.createdAt === second.createdAt),
    ]);
  }

  // s14 作者不同不算同锚点
  {
    const gw = new MemoryGateway();
    gw.marks.push(seed("seed-e", "s", "B", "Author A", 1, 10, "Hello World", "c", "", style()));
    const uc = new SaveMarkingUseCase(gw);
    const mark = await uc.save("B", "Author B", "s", 1, 10, "Hello World", style());
    scenario("s14_author_isolation", [
      "stored=" + String(gw.marks.length) + "|newId=" + String(mark.id !== "seed-e") + "|author=" + mark.bookAuthor,
      "queries=" + gw.bookQueries.join(","),
    ]);
  }
}

await run();
process.stdout.write(JSON.stringify(out));
