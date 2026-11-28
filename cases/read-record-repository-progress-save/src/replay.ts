import {
  AppDatabase,
  EmptyBookDao,
  ReadRecordAliasAction,
  ReadRecordAliasDecision,
  ReadRecordIdentity,
  ReadRecordRepository,
  ReadRecordDaoStub,
  SettingsRepository,
  readRecord,
  readRecordDetail,
  readRecordSession,
} from "./store.ts";
import type { Book, ReadRecord, ReadRecordDetail, ReadRecordSession } from "./store.ts";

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

const D0 = 1795737600000;
const D1 = 1795824000000;

class Fixture {
  dao: ReadRecordDaoStub;
  database: AppDatabase;
  repository: ReadRecordRepository;

  constructor(enabled: boolean, books: Book[], aliasDecisions: string) {
    const prefs = new SettingsRepository();
    prefs.put("enableReadRecord", enabled);
    if (aliasDecisions !== "") prefs.put("readRecordAliasDecisions", aliasDecisions);
    this.database = new AppDatabase(new EmptyBookDao(books));
    this.dao = new ReadRecordDaoStub(this.database);
    this.repository = new ReadRecordRepository(this.dao, this.database, prefs);
  }
}

function fixture(enabled: boolean, books: Book[], aliasDecisions: string): Fixture {
  return new Fixture(enabled, books, aliasDecisions);
}

function session(id: number, device: string, book: string, author: string, url: string,
  start: number, end: number, words: number): ReadRecordSession {
  return readRecordSession(id, device, book, author, url, start, end, words);
}

// ---------- 01 单日会话 ----------
{
  const s = "01 单日会话：会话/明细/汇总三表";
  const f = fixture(true, [], "");
  f.repository.saveReadSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3600000, D0 + 10800000, 120));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 02 跨午夜拆分 ----------
{
  const s = "02 跨午夜拆分：字数只记开始日";
  const f = fixture(true, [], "");
  f.repository.saveReadSession(session(0, "dev1", "书 乙", "作者 乙", "url2", D1 + 82800000, D1 + 91800000, 55));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 03 总开关关闭 ----------
{
  const s = "03 总开关关闭：不写库、不开事务";
  const f = fixture(false, [], "");
  f.dao.insert(readRecord("dev1", "书 甲", "作者 甲", 111, D0 + 5000));
  f.repository.saveReadSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3600000, D0 + 10800000, 120));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 04 非法时段 ----------
{
  const s = "04 非法时段：end<=start 丢弃";
  const f = fixture(true, [], "");
  f.repository.saveReadSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 7200000, D0 + 7200000, 9));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 05 单本书禁用 ----------
{
  const s = "05 单本书禁用：按 bookUrl 跳过";
  const disabled: Book = { bookUrl: "url1", name: "书 丙", author: "作者 丙", disableReadRecord: true };
  const f = fixture(true, [disabled], "");
  f.repository.saveReadSession(session(0, "dev1", "书 丙", "作者 丙", "url1", D0, D0 + 3600000, 7));
  row(s, "disabledSessions=" + f.dao.sessionDump());
  f.repository.saveReadSession(session(0, "dev1", "书 丙", "作者 丙", "", D0 + 3600000, D0 + 7200000, 7));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 06 重复会话幂等 ----------
{
  const s = "06 重复会话幂等：第二次命中即返回";
  const f = fixture(true, [], "");
  const again: ReadRecordSession = session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3600000, D0 + 10800000, 120);
  f.repository.saveReadSession(again);
  f.repository.saveReadSession(again);
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 07 未知作者合并 ----------
{
  const s = "07 未知作者合并：归一化后并入当前作者";
  const f = fixture(true, [], "");
  f.dao.insert(readRecord("dev1", "书 甲", "", 2100000, D0 + 2400000));
  f.dao.insertSession(session(1, "dev1", "书 甲", "", "url1", D0 + 7200000, D0 + 9000000, 40));
  f.dao.insertDetail(readRecordDetail("dev1", "书 甲", "", "2026-11-27", 2100000, 40, D0 + 7200000, D0 + 9000000));
  f.repository.saveReadSession(session(0, "dev1", " 书 甲 ", " 作者 甲 ", "url1", D0 + 36000000, D0 + 43200000, 200));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 08 KEEP 决定 ----------
{
  const s = "08 KEEP 决定：跳过自动合并";
  const keepKey: string = ReadRecordIdentity.key("书 甲", "作者 甲");
  const keepLine: string = ReadRecordAliasDecision.encode(keepKey, ReadRecordAliasAction.KEEP);
  const f = fixture(true, [], keepLine);
  f.dao.insert(readRecord("dev1", "书 甲", "", 500000, D0));
  f.repository.saveReadSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 7200000, D0 + 10800000, 10));
  row(s, "records=" + f.dao.recordDump());
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 09 事务内失败回滚 ----------
{
  const s = "09 事务内失败：三表回滚";
  const f = fixture(true, [], "");
  f.dao.failOnDetailInsert = true;
  let message = "";
  try {
    f.repository.saveReadSession(session(0, "dev1", "书 乙", "作者 乙", "url2", D0, D0 + 3600000, 7));
  } catch (error) {
    if (error instanceof Error) message = error.message;
  }
  row(s, "threw=" + message);
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

process.stdout.write(JSON.stringify(scenarios));
