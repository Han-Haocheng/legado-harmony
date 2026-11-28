import {
  AppDatabase,
  ReadRecordDaoStub,
  ReadRecordRepository,
  readRecord,
  readRecordDetail,
  readRecordSession,
} from "./store.ts";
import type { ReadRecordDetail, ReadRecordSession } from "./store.ts";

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
const D2 = 1795910400000;

function session(id: number, device: string, book: string, author: string, url: string,
  start: number, end: number, words: number): ReadRecordSession {
  return readRecordSession(id, device, book, author, url, start, end, words);
}

function detail(device: string, book: string, author: string, date: string,
  readTime: number, readWords: number, first: number, last: number): ReadRecordDetail {
  return readRecordDetail(device, book, author, date, readTime, readWords, first, last);
}

class Fixture {
  dao: ReadRecordDaoStub;
  database: AppDatabase;
  repository: ReadRecordRepository;

  constructor() {
    this.database = new AppDatabase();
    this.dao = new ReadRecordDaoStub(this.database);
    this.repository = new ReadRecordRepository(this.dao, this.database);
  }
}

// ---------- 01 删单条明细 ----------
{
  const s = "01 删单条明细：保留历史时长/删空汇总";
  const f = new Fixture();
  f.dao.insert(readRecord("dev1", "书 甲", "作者 甲", 8400000, D0 + 14400000));
  f.dao.insert(readRecord("dev2", "书 甲", "作者 甲", 0, 0));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3600000, D0 + 7200000, 0));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 10800000, D0 + 14400000, 0));
  f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 8400000, 0, D0 + 3600000, D0 + 14400000));
  const deleted: boolean = f.repository.deleteDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 0, 0, 0, 0));
  row(s, "returned=" + String(deleted));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 02 明细不存在 ----------
{
  const s = "02 明细不存在：existed=false 仍删会话";
  const f = new Fixture();
  f.dao.insert(readRecord("dev1", "书 甲", "作者 甲", 3600000, D0 + 7200000));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3600000, D0 + 7200000, 0));
  const deleted: boolean = f.repository.deleteDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 0, 0, 0, 0));
  row(s, "returned=" + String(deleted));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 03 删跨天会话 ----------
{
  const s = "03 删跨天会话：明细重算+空日删除";
  const f = new Fixture();
  f.dao.insert(readRecord("dev1", "书 甲", "作者 甲", 10800000, 1795919400000));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", 1795906800000, 1795915800000, 55));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", 1795917600000, 1795919400000, 40));
  f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-28", 3600000, 55, 1795906800000, D2));
  f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-29", 7200000, 40, D2, 1795919400000));
  const deleted: boolean = f.repository.deleteSession(session(1, "dev1", "书 甲", "作者 甲", "url1", 1795906800000, 1795915800000, 55));
  row(s, "returned=" + String(deleted));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 04 只剩历史时长 ----------
{
  const s = "04 只剩历史时长：沿用旧首末时间";
  const f = new Fixture();
  f.dao.insert(readRecord("dev1", "书 甲", "作者 甲", 4600000, D0 + 7200000));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3600000, D0 + 7200000, 10));
  f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 4600000, 10, D0 + 3600000, D0 + 7200000));
  const deleted: boolean = f.repository.deleteSession(session(1, "dev1", "书 甲", "作者 甲", "url1", D0 + 3600000, D0 + 7200000, 10));
  row(s, "returned=" + String(deleted));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 05 连续会话组 ----------
{
  const s = "05 连续会话组：gap<=20min 整组删除";
  const f = new Fixture();
  f.dao.insert(readRecord("dev1", "书 甲", "作者 甲", 1800000, D0 + 7800000));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3600000, D0 + 4200000, 1));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 4800000, D0 + 5400000, 2));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 7200000, D0 + 7800000, 3));
  f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 1800000, 6, D0 + 3600000, D0 + 7800000));
  const deleted: boolean = f.repository.deleteSession(session(2, "dev1", "书 甲", "作者 甲", "url1", D0 + 4800000, D0 + 5400000, 2));
  row(s, "returned=" + String(deleted));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 06 会话不存在 ----------
{
  const s = "06 会话不存在：false 且不动表";
  const f = new Fixture();
  f.dao.insert(readRecord("dev1", "书 甲", "作者 甲", 3600000, D0 + 7200000));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", D0 + 3600000, D0 + 7200000, 10));
  f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 3600000, 10, D0 + 3600000, D0 + 7200000));
  const deleted: boolean = f.repository.deleteSession(session(99, "dev1", "书 甲", "作者 甲", "url1", D0, D0, 0));
  row(s, "returned=" + String(deleted));
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

// ---------- 07 事务内失败回滚 ----------
{
  const s = "07 事务内失败：删会话与明细重建回滚";
  const f = new Fixture();
  f.dao.insert(readRecord("dev1", "书 甲", "作者 甲", 10800000, 1795919400000));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", 1795906800000, 1795915800000, 55));
  f.dao.seedSession(session(0, "dev1", "书 甲", "作者 甲", "url1", 1795917600000, 1795919400000, 40));
  f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-28", 3600000, 55, 1795906800000, D2));
  f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-29", 7200000, 40, D2, 1795919400000));
  f.dao.failOnInsertDetail = true;
  let message = "";
  try {
    f.repository.deleteSession(session(1, "dev1", "书 甲", "作者 甲", "url1", 1795906800000, 1795915800000, 55));
  } catch (error) {
    if (error instanceof Error) message = error.message;
  }
  row(s, "threw=" + message);
  row(s, "sessions=" + f.dao.sessionDump());
  row(s, "details=" + f.dao.detailDump());
  row(s, "records=" + f.dao.recordDump());
  row(s, "transactions=" + String(f.database.transactions));
  row(s, "rollbacks=" + String(f.database.rollbacks));
}

process.stdout.write(JSON.stringify(scenarios));
