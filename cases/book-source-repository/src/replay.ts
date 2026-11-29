// 重放：与 harness/Main.kt 的 16 个场景一一对应，输入相同、行格式相同（73 项）。
// 本文件不含期望值：期望值冻结在 golden.json，由 verify-fidelity 比对。
import {
  BookSourceGroups,
  BookSourcePartGroups,
  BookSourceRepository,
  BookSourceDaoStub,
  SourceHelp,
  makeBookSource,
  makeBookSourcePart,
} from "./store.ts";
import type { BookSource, BookSourcePart } from "./store.ts";

const URL_A = "https://a.example";
const URL_B = "https://b.example";
const URL_C = "https://c.example";

interface Scenario {
  scenario: string;
  pages: { text: string }[];
}

const out: Scenario[] = [];

/** 同一个 scenario 名必须往同一个 pages 里追加（harness 的 LinkedHashMap 口径），否则场景会被拆散。 */
function scenario(name: string, lines: string[]): void {
  let entry: Scenario | undefined = out.find((it: Scenario) => it.scenario === name);
  if (entry === undefined) {
    entry = { scenario: name, pages: [] };
    out.push(entry);
  }
  for (const line of lines) entry.pages.push({ text: line });
}

class Fixture {
  dao: BookSourceDaoStub = new BookSourceDaoStub();
  sourceHelp: SourceHelp = new SourceHelp();
  repository: BookSourceRepository;

  constructor() {
    this.repository = new BookSourceRepository(this.dao, this.sourceHelp);
    this.seed();
  }

  /** 与 harness/Main.kt 的 fixture() 同一份种子。 */
  private seed(): void {
    this.dao.seed(
      makeBookSource({
        bookSourceUrl: URL_A,
        bookSourceName: "书源甲",
        bookSourceGroup: "comic,novel",
        customOrder: 10,
        enabled: true,
        enabledExplore: true,
        bookSourceType: 0,
        bookUrlPattern: "pattern-a",
        loginUrl: "https://a.example/login",
        exploreUrl: "https://a.example/explore",
        homepageModules: "mod-a",
      }),
      makeBookSource({
        bookSourceUrl: URL_B,
        bookSourceName: "书源乙",
        bookSourceGroup: "novel",
        customOrder: 20,
        enabled: false,
        enabledExplore: false,
        bookSourceType: 0,
        bookUrlPattern: null,
        loginUrl: null,
        exploreUrl: "  ",
        homepageModules: null,
      }),
      makeBookSource({
        bookSourceUrl: URL_C,
        bookSourceName: "书源丙",
        bookSourceGroup: null,
        customOrder: 30,
        enabled: true,
        enabledExplore: true,
        bookSourceType: 1,
        bookUrlPattern: "NONE",
        loginUrl: "  ",
        exploreUrl: "https://c.example/e",
        homepageModules: "mod-c",
      }),
    );
    this.sourceHelp.reset();
  }
}

function fixture(): Fixture {
  return new Fixture();
}

function part(url: string, name: string, group: string | null, customOrder: number): BookSourcePart {
  return makeBookSourcePart({
    bookSourceUrl: url,
    bookSourceName: name,
    bookSourceGroup: group,
    customOrder: customOrder,
  });
}

function newSource(url: string, name: string, group: string | null, customOrder: number): BookSource {
  return makeBookSource({
    bookSourceUrl: url,
    bookSourceName: name,
    bookSourceGroup: group,
    customOrder: customOrder,
  });
}

function routes(rows: BookSource[]): string {
  return rows.map((it: BookSource) => it.bookSourceUrl).join(";");
}

function fmtPart(it: BookSourcePart): string {
  return [
    it.bookSourceUrl,
    String(it.customOrder),
    String(it.enabled),
    String(it.hasLoginUrl),
    String(it.hasExploreUrl),
  ].join("|");
}

function scenario01(): void {
  const s = "01 Flow 转发面：6 个 flow* 直接返回 DAO 的 Flow";
  const f = fixture();
  const all: BookSourcePart[] = f.repository.flowAll();
  scenario(s, [
    "flowAll.count=" + String(all.length),
    "flowAll.rows=" + all.map(fmtPart).join(";"),
    "flowEnabled.count=" + String(f.repository.flowEnabled().length),
    "flowGroups.rows=" + f.repository.flowGroups().join(","),
    "flowHomepageModules.rows=" + routes(f.repository.flowHomepageModules()),
    "flowExploreSources.count=" + String(f.repository.flowExploreSources().length),
    "flowExploreSourceParts.count=" + String(f.repository.flowExploreSourceParts().length),
  ]);
}

function scenario02(): void {
  const s = "02 单点读取：getBookSource / Part / Sync / has / getBookSourceAddBook 的 withContext 转发";
  const f = fixture();
  const hit: BookSource | null = f.repository.getBookSource(URL_A);
  const miss: BookSource | null = f.repository.getBookSource("https://nope");
  const partB: BookSourcePart | null = f.repository.getBookSourcePart(URL_B);
  const syncC: BookSource | null = f.repository.getBookSourceSync(URL_C);
  const addBookB: BookSource | null = f.repository.getBookSourceAddBook(URL_B);
  const addBookA: BookSource | null = f.repository.getBookSourceAddBook(URL_A);
  scenario(s, [
    "get.hit=" + (hit === null ? "null" : hit.bookSourceName),
    "get.miss=" + (miss === null ? "null" : miss.bookSourceUrl),
    "part.rows=" + (partB === null ? "null" : fmtPart(partB)),
    "sync.type=" + (syncC === null ? "null" : String(syncC.bookSourceType)),
    "has=" + String(f.repository.has(URL_B)),
    "has.miss=" + String(f.repository.has("https://nope")),
    "addBook.disabled=" + (addBookB === null ? "null" : addBookB.bookSourceUrl),
    "addBook.hit=" + (addBookA === null ? "null" : addBookA.bookSourceUrl),
  ]);
}

function scenario03(): void {
  const s = "03 列表投影：hasBookUrlPattern / allEnabledPart / allPart / allTextEnabledPart";
  const f = fixture();
  scenario(s, [
    "pattern.rows=" + f.repository.getHasBookUrlPattern().map((it: BookSourcePart) => it.bookSourceUrl).join(";"),
    "enabledPart.count=" + String(f.repository.getAllEnabledPart().length),
    "part.count=" + String(f.repository.getAllPart().length),
    "textPart.rows=" + f.repository.getAllTextEnabledPart().map((it: BookSourcePart) => it.bookSourceUrl).join(";"),
  ]);
}

function scenario04(): void {
  const s = "04 moveToEdge 置顶：按 customOrder 排序后从 minOrder-size 起连续编号";
  const f = fixture();
  f.repository.moveToEdge([part(URL_B, "书源乙", "novel", 20), part(URL_A, "书源甲", "comic,novel", 10)], true);
  const a: BookSource | null = f.repository.getBookSource(URL_A);
  const b: BookSource | null = f.repository.getBookSource(URL_B);
  scenario(s, [
    "table=" + f.dao.dump(),
    "a.order=" + (a === null ? "null" : String(a.customOrder)),
    "b.order=" + (b === null ? "null" : String(b.customOrder)),
  ]);
}

function scenario05(): void {
  const s = "05 moveToEdge 置底：从 maxOrder+1 起连续编号，表顺序随之重排";
  const f = fixture();
  f.repository.moveToEdge([part(URL_A, "书源甲", "comic,novel", 10), part(URL_B, "书源乙", "novel", 20)], false);
  const c: BookSource | null = f.repository.getBookSource(URL_C);
  scenario(s, ["table=" + f.dao.dump(), "c.order=" + (c === null ? "null" : String(c.customOrder))]);
}

function scenario06(): void {
  const s = "06 topSources：minOrder-1 递减，入参先按 customOrder 排序";
  const f = fixture();
  f.repository.topSources([part(URL_C, "书源丙", null, 30), part(URL_A, "书源甲", "comic,novel", 10)]);
  scenario(s, ["table=" + f.dao.dump()]);
}

function scenario07(): void {
  const s = "07 bottomSources：maxOrder+1 递增，入参先按 customOrder 排序";
  const f = fixture();
  f.repository.bottomSources([
    part(URL_C, "书源丙", null, 30),
    part(URL_A, "书源甲", "comic,novel", 10),
    part(URL_B, "书源乙", "novel", 20),
  ]);
  scenario(s, ["table=" + f.dao.dump()]);
}

function scenario08(): void {
  const s = "08 删除转发：deleteSourceParts / deleteSource 只转发给 SourceHelp，仓储层不动表";
  const f = fixture();
  f.repository.deleteSourceParts([part(URL_A, "书源甲", "comic,novel", 10), part(URL_B, "书源乙", "novel", 20)]);
  f.repository.deleteSource(URL_C);
  scenario(s, [
    "parts.calls=" + f.sourceHelp.deletePartsCalls.map((it: string[]) => it.join(",")).join(";"),
    "source.calls=" + f.sourceHelp.deleteSourceCalls.join(","),
    "table.count=" + String(f.dao.allCount()),
    "dao.deleteKeys=" + String(f.dao.deleteByKeyCalls.length),
  ]);
}

function scenario09(): void {
  const s = "09 disableSource：命中则置 enabled=false 并 update，未命中无副作用";
  const f = fixture();
  f.repository.disableSource(URL_A);
  const a: BookSource | null = f.repository.getBookSource(URL_A);
  scenario(s, [
    "a.enabled=" + (a === null ? "null" : String(a.enabled)),
    "enabled.count=" + String(f.repository.getAllEnabledPart().length),
  ]);
  f.repository.disableSource("https://nope");
  scenario(s, ["table.count=" + String(f.dao.allCount())]);
}

function scenario10(): void {
  const s = "10 moveSourceToTop / Bottom：走 DAO 默认方法，返回新 customOrder 或 null";
  const f = fixture();
  const topB: number | null = f.repository.moveSourceToTop(URL_B);
  const bottomC: number | null = f.repository.moveSourceToBottom(URL_C);
  const topMiss: number | null = f.repository.moveSourceToTop("https://nope");
  scenario(s, [
    "top.b=" + (topB === null ? "null" : String(topB)),
    "bottom.c=" + (bottomC === null ? "null" : String(bottomC)),
    "top.miss=" + (topMiss === null ? "null" : String(topMiss)),
    "table=" + f.dao.dump(),
  ]);
}

function scenario11(): void {
  const s = "11 单条写面：updateSources(vararg) / setEnabled(url) / updateGroups";
  const f = fixture();
  const current: BookSource | null = f.repository.getBookSource(URL_A);
  if (current === null) throw new Error("fixture 缺少 A");
  f.repository.updateSources([{ ...current, bookSourceName: "书源甲改" }]);
  const renamed: BookSource | null = f.repository.getBookSource(URL_A);
  f.repository.setEnabled(URL_A, false);
  const disabled: BookSource | null = f.repository.getBookSource(URL_A);
  f.repository.updateGroups([part(URL_A, "书源甲", "comic", 10), part(URL_C, "书源丙", null, 30)]);
  const a: BookSource | null = f.repository.getBookSource(URL_A);
  const c: BookSource | null = f.repository.getBookSource(URL_C);
  scenario(s, [
    "a.name=" + (renamed === null ? "null" : renamed.bookSourceName),
    "a.enabled=" + (disabled === null ? "null" : String(disabled.enabled)),
    "a.group=" + (a === null || a.bookSourceGroup === null ? "null" : a.bookSourceGroup),
    "c.group=" + (c === null || c.bookSourceGroup === null ? "null" : c.bookSourceGroup),
  ]);
}

function scenario12(): void {
  const s = "12 批量写面：setEnabled(Boolean,List) / setExploreEnabled(Boolean,List) 逐项转发";
  const f = fixture();
  f.repository.setEnabledParts(false, [part(URL_A, "书源甲", "comic,novel", 10), part(URL_B, "书源乙", "novel", 20)]);
  const a1: BookSource | null = f.repository.getBookSource(URL_A);
  const b1: BookSource | null = f.repository.getBookSource(URL_B);
  f.repository.setExploreEnabled(false, [part(URL_A, "书源甲", "comic,novel", 10), part(URL_C, "书源丙", null, 30)]);
  const a2: BookSource | null = f.repository.getBookSource(URL_A);
  const c2: BookSource | null = f.repository.getBookSource(URL_C);
  const b2: BookSource | null = f.repository.getBookSource(URL_B);
  scenario(s, [
    "enabled.a=" + (a1 === null ? "null" : String(a1.enabled)),
    "enabled.b=" + (b1 === null ? "null" : String(b1.enabled)),
    "explore.a=" + (a2 === null ? "null" : String(a2.enabledExplore)),
    "explore.c=" + (c2 === null ? "null" : String(c2.enabledExplore)),
    "explore.b=" + (b2 === null ? "null" : String(b2.enabledExplore)),
  ]);
}

function scenario13(): void {
  const s = "13 全表查询族：getAll / Enabled / Disabled / Login / NoGroup / Explore 两档";
  const f = fixture();
  scenario(s, [
    "all.count=" + String(f.repository.getAll().length),
    "enabled.count=" + String(f.repository.getAllEnabled().length),
    "disabled.count=" + String(f.repository.getAllDisabled().length),
    "login.rows=" + routes(f.repository.getAllLogin()),
    "noGroup.rows=" + routes(f.repository.getAllNoGroup()),
    "exploreEnabled.count=" + String(f.repository.getAllExploreEnabled().length),
    "exploreDisabled.count=" + String(f.repository.getAllExploreDisabled().length),
    "byGroup.rows=" + routes(f.repository.getByGroup("comic")),
    "searchByGroup.rows=" + routes(f.repository.searchByGroup("novel")),
  ]);
}

function scenario14(): void {
  const s = "14 检索三口径：getByGroup 子串 / searchByGroup 逗号边界 / search 四字段";
  const f = fixture();
  scenario(s, [
    "byGroup.sub=" + routes(f.repository.getByGroup("nov")),
    "searchByGroup.boundary=" + routes(f.repository.searchByGroup("comi")),
    "search.name=" + routes(f.repository.search("乙")),
    "search.url=" + routes(f.repository.search("https://c")),
    "noGroup.rows=" + routes(f.repository.getNoGroup()),
  ]);
}

function scenario15(): void {
  const s = "15 insert / delete：单条入库、按主键删、按列表走 DAO 默认方法逐项删";
  const f = fixture();
  const ding: BookSource = makeBookSource({
    bookSourceUrl: "https://d.example",
    bookSourceName: "书源丁",
    bookSourceGroup: "comic",
    customOrder: 40,
    enabled: true,
    enabledExplore: false,
    bookSourceType: 0,
    bookUrlPattern: "p",
  });
  f.repository.insert(ding);
  const afterInsert: number = f.dao.allCount();
  f.repository.delete(ding);
  const afterDelete: number = f.dao.allCount();
  f.repository.deleteSourceParts([]);
  f.dao.deleteParts([part(URL_A, "书源甲", "comic,novel", 10), part(URL_B, "书源乙", "novel", 20)]);
  scenario(s, [
    "insert.count=" + String(afterInsert),
    "delete.count=" + String(afterDelete),
    "defaultDelete.keys=" + f.dao.deleteByKeyCalls.join(","),
    "table=" + f.dao.dump(),
  ]);
}

function scenario16(): void {
  const s = "16 分组字符串纯函数：addGroup/removeGroup 走 splitNotBlank + HashSet + TextUtils.join";
  const f = fixture();
  const blank: BookSourcePart = part("https://x.example", "书源戊", null, 0);
  BookSourcePartGroups.addGroup(blank, "comic");
  const start: string = blank.bookSourceGroup ?? "null";
  BookSourcePartGroups.addGroup(blank, "novel");
  const second: string = blank.bookSourceGroup ?? "null";
  BookSourcePartGroups.addGroup(blank, "novel");
  const again: string = blank.bookSourceGroup ?? "null";
  BookSourcePartGroups.removeGroup(blank, "comic");
  const removed: string = blank.bookSourceGroup ?? "null";
  const grouped: BookSource = newSource("https://y.example", "书源己", "comic,novel", 1);
  const plain: BookSource = newSource("https://y.example", "书源己", null, 1);
  const invalid: BookSource = newSource("https://y.example", "书源己", "comic,失效", 1);
  scenario(s, [
    "add.null.start=" + start,
    "add.second=" + second,
    "add.again=" + again,
    "remove=" + removed,
    "hasGroup.hit=" + String(BookSourceGroups.hasGroup(grouped, "novel")),
    "hasGroup.miss=" + String(BookSourceGroups.hasGroup(grouped, "comi")),
    "display.name=" + BookSourceGroups.getDisPlayNameGroup(plain),
    "display.group=" + BookSourceGroups.getDisPlayNameGroup(grouped),
    "invalid=" + BookSourceGroups.getInvalidGroupNames(invalid),
  ]);
}

scenario01();
scenario02();
scenario03();
scenario04();
scenario05();
scenario06();
scenario07();
scenario08();
scenario09();
scenario10();
scenario11();
scenario12();
scenario13();
scenario14();
scenario15();
scenario16();

process.stdout.write(JSON.stringify(out) + "\n");
