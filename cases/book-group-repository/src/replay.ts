import { BookGroupRepository, type BookGroup, type BookGroupDao, type BookGroupFlow } from "./store.ts";

type Scenario = { scenario: string; pages: { text: string }[] };

const scenarios: Scenario[] = [];

function push(name: string, rows: string[]): void {
  const existing: Scenario | undefined = scenarios.find((item: Scenario) => item.scenario === name);
  if (existing !== undefined) {
    for (const text of rows) existing.pages.push({ text: text });
    return;
  }
  scenarios.push({ scenario: name, pages: rows.map((text: string) => ({ text: text })) });
}

function group(id: number, name: string, order: number): BookGroup {
  return {
    groupId: id,
    groupName: name,
    cover: null,
    order: order,
    enableRefresh: true,
    show: true,
    bookSort: -1,
    isPrivate: false,
  };
}

/** Flow 替身：只带行数，与 Kotlin harness 的 FakeFlow 同口径 */
class FakeFlow implements BookGroupFlow {
  readonly size: number;

  constructor(size: number) {
    this.size = size;
  }
}

class FakeDao implements BookGroupDao {
  readonly log: string[] = [];
  private readonly sumValue: number;
  private readonly orderValue: number;
  private readonly canAdd: boolean;
  private readonly groups: BookGroup[] = [
    group(1, "全部书籍", 0),
    { groupId: 2, groupName: "科幻", cover: null, order: 1, enableRefresh: true, show: false, bookSort: -1, isPrivate: false },
    { groupId: 5, groupName: "本地", cover: null, order: 2, enableRefresh: true, show: true, bookSort: 3, isPrivate: false },
  ];

  constructor(sumValue: number, orderValue: number, canAdd: boolean) {
    this.sumValue = sumValue;
    this.orderValue = orderValue;
    this.canAdd = canAdd;
  }

  get idsSum(): number {
    this.log.push("idsSum");
    return this.sumValue;
  }

  get maxOrder(): number {
    this.log.push("maxOrder");
    return this.orderValue;
  }

  get all(): BookGroup[] {
    this.log.push("all");
    return this.groups;
  }

  get canAddGroup(): boolean {
    this.log.push("canAddGroup");
    return this.canAdd;
  }

  getByID(id: number): BookGroup | null {
    this.log.push("getByID(" + String(id) + ")");
    for (const item of this.groups) {
      if (item.groupId === id) return item;
    }
    return null;
  }

  getByName(groupName: string): BookGroup | null {
    this.log.push("getByName(" + groupName + ")");
    for (const item of this.groups) {
      if (item.groupName === groupName) return item;
    }
    return null;
  }

  flowAll(): BookGroupFlow {
    this.log.push("flowAll()");
    return new FakeFlow(this.groups.length);
  }

  flowShow(): BookGroupFlow {
    this.log.push("flowShow()");
    let count: number = 0;
    for (const item of this.groups) {
      if (item.show) count = count + 1;
    }
    return new FakeFlow(count);
  }

  flowSelect(): BookGroupFlow {
    this.log.push("flowSelect()");
    return new FakeFlow(this.groups.length);
  }

  enableGroup(groupId: number): void {
    this.log.push("enableGroup(" + String(groupId) + ")");
  }

  getGroupNames(id: number): string[] {
    this.log.push("getGroupNames(" + String(id) + ")");
    const names: string[] = [];
    for (const item of this.groups) {
      if (item.groupId > 0 && (item.groupId & id) > 0) names.push(item.groupName);
    }
    return names;
  }

  insert(bookGroups: BookGroup[]): void {
    this.log.push("insert(" + ids(bookGroups) + ")");
  }

  deleteAll(): void {
    this.log.push("deleteAll()");
  }

  update(bookGroups: BookGroup[]): void {
    this.log.push("update(" + ids(bookGroups) + ")");
  }

  delete(bookGroups: BookGroup[]): void {
    this.log.push("delete(" + ids(bookGroups) + ")");
  }

  clearCover(groupId: number): void {
    this.log.push("clearCover(" + String(groupId) + ")");
  }

  /** 上游 DAO 默认方法：用 idsSum 找最小未占用位（Kotlin 的 shl(1) 在这里写成 *2，避免 32 位位运算截断） */
  getUnusedId(): number {
    let id: number = 1;
    const idsSum: number = this.idsSum;
    while ((id & idsSum) !== 0) {
      id = id * 2;
    }
    return id;
  }
}

function ids(bookGroups: BookGroup[]): string {
  const out: string[] = [];
  for (const item of bookGroups) out.push(String(item.groupId));
  return out.join(",");
}

function calls(dao: FakeDao): string {
  return dao.log.join("|");
}

// 01 flow 三入口
{
  const dao = new FakeDao(0, -1, true);
  const repo = new BookGroupRepository(dao);
  const all = repo.flowAll();
  const show = repo.flowShow();
  const select = repo.flowSelect();
  push("01 flow 三入口", ["calls=" + calls(dao), "sizes=" + String(all.size) + "/" + String(show.size) + "/" + String(select.size)]);
}
// 02 update 转发
{
  const dao = new FakeDao(0, -1, true);
  new BookGroupRepository(dao).update([group(1, "全部书籍", 0), group(2, "科幻", 1)]);
  push("02 update 转发", ["calls=" + calls(dao)]);
}
// 03 insert 转发
{
  const dao = new FakeDao(0, -1, true);
  new BookGroupRepository(dao).insert([group(9, "新分组", 7)]);
  push("03 insert 转发", ["calls=" + calls(dao)]);
}
// 04 delete 转发
{
  const dao = new FakeDao(0, -1, true);
  new BookGroupRepository(dao).delete([group(1, "全部书籍", 0), group(5, "本地", 2)]);
  push("04 delete 转发", ["calls=" + calls(dao)]);
}
// 05 getUnusedId（DAO 默认算法）
{
  const r1 = new BookGroupRepository(new FakeDao(0, -1, true)).getUnusedId();
  const r2 = new BookGroupRepository(new FakeDao(1, -1, true)).getUnusedId();
  const bits = new FakeDao(11, -1, true);
  const r3 = new BookGroupRepository(bits).getUnusedId();
  push("05 getUnusedId（DAO 默认算法）", [
    "idsSum=0 -> " + String(r1) + "; idsSum=1 -> " + String(r2) + "; idsSum=11 -> " + String(r3),
    "calls=" + calls(bits),
  ]);
}
// 06 getMaxOrder 转发
{
  const negative = new BookGroupRepository(new FakeDao(0, -1, true)).getMaxOrder();
  const positive = new BookGroupRepository(new FakeDao(0, 7, true)).getMaxOrder();
  push("06 getMaxOrder 转发", ["maxOrder=-1 -> " + String(negative) + "; maxOrder=7 -> " + String(positive)]);
}
// 07 getByID 转发
{
  const dao = new FakeDao(0, -1, true);
  const repo = new BookGroupRepository(dao);
  const hit = repo.getByID(1);
  const miss = repo.getByID(99);
  push("07 getByID 转发", [
    "hit=" + (hit === null ? "null" : hit.groupName) + "; miss=" + (miss === null ? "null" : miss.groupName),
    "calls=" + calls(dao),
  ]);
}
// 08 getIdsSum 转发
{
  const dao = new FakeDao(11, -1, true);
  push("08 getIdsSum 转发", ["idsSum=11 -> " + String(new BookGroupRepository(dao).getIdsSum()) + "; calls=" + calls(dao)]);
}
// 09 getGroupNames 转发
{
  const dao = new FakeDao(0, -1, true);
  const repo = new BookGroupRepository(dao);
  const some = repo.getGroupNames(3);
  const none = repo.getGroupNames(0);
  push("09 getGroupNames 转发", [
    "id=3 -> " + some.join("/") + "; id=0 -> [" + none.join("/") + "]",
    "calls=" + calls(dao),
  ]);
}
// 10 clearCover 转发
{
  const dao = new FakeDao(0, -1, true);
  new BookGroupRepository(dao).clearCover(5);
  push("10 clearCover 转发", ["calls=" + calls(dao)]);
}

process.stdout.write(JSON.stringify(scenarios));
