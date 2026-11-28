import {
  ReadRecordDaoStub,
  ReadRecordDetail,
  ReadRecordSession,
  StubRoomDatabase,
} from "./store.ts";

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function row(name: string, line: string): void {
  const existing: Scenario | undefined = scenarios.find((item: Scenario) => item.scenario === name);
  if (existing !== undefined) {
    existing.pages.push({ text: line });
    return;
  }
  scenarios.push({ scenario: name, pages: [{ text: line }] });
}

function vis(value: string): string {
  let out = "";
  for (let i = 0; i < value.length; i++) {
    const code = value.charCodeAt(i);
    if (code < 0x20) {
      out += "\\u" + code.toString(16).padStart(4, "0");
    } else {
      out += value.charAt(i);
    }
  }
  return out;
}

function session(id: number, device: string, book: string, author: string, url: string,
  start: number, end: number, words: number): ReadRecordSession {
  return new ReadRecordSession(id, device, book, author, url, start, end, words);
}

function detail(device: string, book: string, author: string, date: string,
  readTime: number, readWords: number): ReadRecordDetail {
  return new ReadRecordDetail(device, book, author, date, readTime, readWords);
}

// 01 三元组过滤 + 插入序（手算：dev1+书1+a1 → id1,id2；id3 属 dev2；id4 属书2）
{
  const db = new StubRoomDatabase();
  const dao = new ReadRecordDaoStub(db);
  dao.sessionTable.insertAll([
    session(1, "dev1", "书1", "a1", "url1", 100, 200, 10),
    session(2, "dev1", "书1", "a1", "url1", 300, 400, 20),
    session(3, "dev2", "书1", "a1", "url1", 500, 600, 30),
    session(4, "dev1", "书2", "a1", "url1", 700, 800, 40),
  ]);
  const scope = dao.getSessionsByBook("dev1", "书1", "a1");
  const ids = scope.map((item: ReadRecordSession) => String(item.id)).join(",");
  if (scope.length !== 2) throw new Error("01 count 期望 2，实际 " + scope.length);
  if (ids !== "1,2") throw new Error("01 ids 期望 1,2，实际 " + ids);
  const S = "01 getSessionsByBook 三元组过滤";
  row(S, "count=2");
  row(S, "ids=" + ids);
  row(S, "otherDeviceCount=" + String(dao.getSessionsByBook("dev2", "书1", "a1").length));
  row(S, "otherBookCount=" + String(dao.getSessionsByBook("dev1", "书2", "a1").length));
}

// 02 insertDetail REPLACE 主键 upsert
{
  const db = new StubRoomDatabase();
  const dao = new ReadRecordDaoStub(db);
  dao.insertDetail(detail("dev1", "书1", "a1", "2026-11-28", 10, 100));
  dao.insertDetail(detail("dev1", "书1", "a1", "2026-11-28", 25, 250));
  if (dao.detailTable.size() !== 1) throw new Error("02 期望 1 行");
  const first = dao.detailTable.all()[0];
  if (first.readTime !== 25) throw new Error("02 readTime 期望 25");
  if (first.readWords !== 250) throw new Error("02 readWords 期望 250");
  dao.insertDetail(detail("dev1", "书1", "a1", "2026-11-29", 5, 50));
  if (dao.detailTable.size() !== 2) throw new Error("02 期望 2 行");
  const S = "02 insertDetail REPLACE upsert";
  row(S, "sameKeyRows=1");
  row(S, "readTime=25");
  row(S, "readWords=250");
  row(S, "differentDateRows=2");
}

// 03 deleteDuplicateSessionsByBook：六元组保留 MIN(id)
{
  const db = new StubRoomDatabase();
  const dao = new ReadRecordDaoStub(db);
  dao.sessionTable.insertAll([
    session(1, "dev1", "书1", "a1", "url1", 100, 200, 10),
    session(2, "dev1", "书1", "a1", "url1", 100, 200, 10),
    session(3, "dev1", "书1", "a1", "url1", 300, 400, 20),
    session(4, "dev2", "书1", "a1", "url1", 100, 200, 10),
  ]);
  dao.deleteDuplicateSessionsByBook("dev1", "书1", "a1");
  const remaining = dao.sessionTable.all().map((item: ReadRecordSession) => String(item.id)).join(",");
  if (remaining !== "1,3,4") throw new Error("03 剩余期望 1,3,4，实际 " + remaining);
  const S = "03 deleteDuplicateSessionsByBook";
  row(S, "remaining=" + remaining);
  row(S, "scopedRows=" + String(dao.getSessionsByBook("dev1", "书1", "a1").length));
  row(S, "dev2Rows=" + String(dao.getSessionsByBook("dev2", "书1", "a1").length));
}

// 04 withTransaction 异常回滚：逐表逐行回到快照
{
  const db = new StubRoomDatabase();
  const dao = new ReadRecordDaoStub(db);
  dao.sessionTable.insertAll([
    session(1, "dev1", "书1", "a1", "url1", 100, 200, 10),
    session(2, "dev1", "书1", "a1", "url1", 300, 400, 20),
  ]);
  dao.insertDetail(detail("dev1", "书1", "a1", "2026-11-28", 30, 300));
  const beforeSessions = dao.sessionDump();
  const beforeDetails = dao.detailDump();
  let thrown = false;
  try {
    dao.withTransaction(() => {
      dao.sessionTable.insert(session(99, "dev1", "书1", "a1", "url1", 900, 1000, 90));
      dao.insertDetail(detail("dev1", "书1", "a1", "2026-11-30", 99, 990));
      dao.sessionTable.deleteById("1");
      throw new Error("boom");
    });
  } catch (error) {
    thrown = true;
  }
  if (!thrown) throw new Error("04 期望抛出异常");
  if (db.transactions !== 1) throw new Error("04 transactions 期望 1");
  if (db.rollbacks !== 1) throw new Error("04 rollbacks 期望 1");
  if (dao.sessionDump() !== beforeSessions) throw new Error("04 session 表未回到快照");
  if (dao.detailDump() !== beforeDetails) throw new Error("04 detail 表未回到快照");
  const S = "04 withTransaction 异常回滚";
  row(S, "beforeSessions=" + vis(beforeSessions));
  row(S, "afterSessions=" + vis(dao.sessionDump()));
  row(S, "beforeDetails=" + vis(beforeDetails));
  row(S, "afterDetails=" + vis(dao.detailDump()));
  row(S, "transactions=1");
  row(S, "rollbacks=1");
}

process.stdout.write(JSON.stringify(scenarios));
