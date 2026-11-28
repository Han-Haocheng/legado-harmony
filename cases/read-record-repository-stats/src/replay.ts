// 重放：与 harness/Main.kt 的 11 个场景一一对应，输入相同、行格式相同（28 项）。
// 本文件不含期望值：期望值冻结在 golden.json，由 verify-fidelity 比对。
import { AppDatabase, BookDaoStub, ReadRecordDaoStub, ReadRecordRepository } from "./store.ts";
import type {
  ReadRecord,
  ReadRecordDetail,
  ReadRecordSession,
  ReadRecordTimelineDay,
} from "./store.ts";

/** UTC 固定时刻：2026-11-27 / 2026-11-28 / 2026-11-29 的零点。 */
const D0 = 1795737600000;
const D1 = 1795824000000;
const D2 = 1795910400000;

interface Scenario {
  scenario: string;
  pages: { text: string }[];
}

const out: Scenario[] = [];

function scenario(name: string, lines: string[]): void {
  const pages: { text: string }[] = [];
  for (const line of lines) pages.push({ text: line });
  out.push({ scenario: name, pages: pages });
}

class Fixture {
  database: AppDatabase = new AppDatabase();
  dao: ReadRecordDaoStub = new ReadRecordDaoStub();
  bookDao: BookDaoStub = new BookDaoStub();
  repository: ReadRecordRepository;

  constructor() {
    this.database.bookDao = this.bookDao;
    this.repository = new ReadRecordRepository(this.dao, this.database);
  }
}

function fixture(): Fixture {
  return new Fixture();
}

function record(
  device: string,
  bookName: string,
  bookAuthor: string,
  readTime: number,
  lastRead: number,
): ReadRecord {
  return { id: 0, deviceId: device, bookName: bookName, bookAuthor: bookAuthor, readTime: readTime, lastRead: lastRead };
}

function detail(
  device: string,
  bookName: string,
  bookAuthor: string,
  date: string,
  readTime: number,
  readWords: number,
  firstReadTime: number,
  lastReadTime: number,
): ReadRecordDetail {
  return {
    id: 0,
    deviceId: device,
    bookName: bookName,
    bookAuthor: bookAuthor,
    date: date,
    readTime: readTime,
    readWords: readWords,
    firstReadTime: firstReadTime,
    lastReadTime: lastReadTime,
  };
}

function session(
  device: string,
  bookName: string,
  bookAuthor: string,
  bookUrl: string,
  startTime: number,
  endTime: number,
  words: number,
): ReadRecordSession {
  return {
    id: 0,
    deviceId: device,
    bookName: bookName,
    bookAuthor: bookAuthor,
    bookUrl: bookUrl,
    startTime: startTime,
    endTime: endTime,
    words: words,
  };
}

function fmtRecord(row: ReadRecord): string {
  return [row.deviceId, row.bookName, row.bookAuthor, String(row.readTime), String(row.lastRead)].join("|");
}

function fmtDetail(row: ReadRecordDetail): string {
  return [
    row.deviceId,
    row.bookName,
    row.bookAuthor,
    row.date,
    String(row.readTime),
    String(row.readWords),
    String(row.firstReadTime),
    String(row.lastReadTime),
  ].join("|");
}

function fmtSession(row: ReadRecordSession): string {
  return [
    row.bookName,
    row.bookAuthor,
    row.bookUrl,
    String(row.startTime),
    String(row.endTime),
    String(row.words),
  ].join("|");
}

function fmtDay(day: ReadRecordTimelineDay): string {
  return day.date + "|" + day.sessions.map(fmtSession).join(",");
}

function joinRows(rows: string[]): string {
  return rows.join(";");
}

function seedRecords(f: Fixture): void {
  f.dao.insert(record("dev1", "书 甲", "作者 甲", 8400000, D2));
  f.dao.insert(record("dev2", "书 甲", "作者 甲", 0, 0));
  f.dao.insert(record("dev1", "书 乙", "作者 乙", 3600000, D0 + 14400000));
  f.dao.insert(record("dev2", "书 乙", "作者 乙", 1800000, D1));
}

function seedDetails(f: Fixture): void {
  f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-27", 3600000, 1000, D0 + 3600000, D0 + 7200000));
  f.dao.insertDetail(detail("dev2", "书 甲", "作者 甲", "2026-11-27", 1800000, 500, 0, D0 + 9000000));
  f.dao.insertDetail(detail("dev1", "书 甲", "作者 甲", "2026-11-28", 7200000, 2000, D1, D2));
  f.dao.insertDetail(detail("dev1", "书 乙", "作者 乙", "2026-11-28", 600, 50, 0, 0));
}

/** 一份会话表：s1 与 s2 只差设备与 id（去重键相同），s3 是同书副本、s4 是别的书。 */
function seedSessions(f: Fixture): void {
  f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlA", D0 + 3600000, D0 + 7200000, 0));
  f.dao.seedSession(session("dev2", "书 甲", "作者 甲", "urlA", D0 + 3600000, D0 + 7200000, 0));
  f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlB", D0 + 10800000, D0 + 14400000, 5));
  f.dao.seedSession(session("dev1", "书 乙", "作者 乙", "urlC", D0 + 18000000, D0 + 21600000, 0));
}

function scenario01(): void {
  const s = "01 最新阅读聚合：同书跨设备合并时长、清空 deviceId、按 lastRead 倒序";
  const f = fixture();
  seedRecords(f);
  const rows = f.repository.getLatestReadRecords("");
  scenario(s, ["latest.count=" + rows.length, "latest.rows=" + joinRows(rows.map(fmtRecord))]);
}

function scenario02(): void {
  const s = "02 最新阅读检索：query 非空走 search 分支";
  const f = fixture();
  seedRecords(f);
  const byName = f.repository.getLatestReadRecords("乙");
  const byAuthor = f.repository.getLatestReadRecords("作者 甲");
  scenario(s, [
    "q1.count=" + byName.length,
    "q1.rows=" + joinRows(byName.map(fmtRecord)),
    "q2.count=" + byAuthor.length,
    "q2.rows=" + joinRows(byAuthor.map(fmtRecord)),
  ]);
}

function scenario03(): void {
  const s = "03 每日详情聚合：时长字数求和、firstReadTime 跳过 0 取正最小、日期倒序";
  const f = fixture();
  seedDetails(f);
  const rows = f.repository.getAllRecordDetails("");
  scenario(s, ["details.count=" + rows.length, "details.rows=" + joinRows(rows.map(fmtDetail))]);
}

function scenario04(): void {
  const s = "04 每日详情检索：query 非空走 searchDetails";
  const f = fixture();
  seedDetails(f);
  const rows = f.repository.getAllRecordDetails("乙");
  scenario(s, ["detailsQ.count=" + rows.length, "detailsQ.rows=" + joinRows(rows.map(fmtDetail))]);
}

function scenario05(): void {
  const s = "05 作品维度会话：按书名作者过滤、按内容键去重（deviceId/id 不进键）";
  const f = fixture();
  seedSessions(f);
  const rows = f.repository.getBookSessions("书 甲", "作者 甲");
  scenario(s, ["bookSessions.count=" + rows.length, "bookSessions.rows=" + joinRows(rows.map(fmtSession))]);
}

function scenario06(): void {
  const s = "06 副本会话 bookUrl 为空：直接退回作品维度";
  const f = fixture();
  seedSessions(f);
  const copy = f.repository.getBookCopySessions("", "书 甲", "作者 甲");
  const book = f.repository.getBookSessions("书 甲", "作者 甲");
  const same = joinRows(copy.map(fmtSession)) === joinRows(book.map(fmtSession));
  scenario(s, [
    "blankCopy.count=" + copy.length,
    "blankCopy.rows=" + joinRows(copy.map(fmtSession)),
    "blankCopy.same=" + String(same),
  ]);
}

function scenario07(): void {
  const s = "07 副本会话：书架只有 1 个副本时把未归属历史计入";
  const f = fixture();
  f.bookDao.seedShelf("书 甲", "作者 甲");
  f.bookDao.shelfCount = 1;
  f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlA", D0 + 3600000, D0 + 7200000, 0));
  f.dao.seedSession(session("dev2", "书 甲", "作者 甲", "", D0 + 3900000, D0 + 7500000, 0));
  f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlB", D0 + 10800000, D0 + 14400000, 0));
  const rows = f.repository.getBookCopySessions("urlA", "书 甲", "作者 甲");
  scenario(s, [
    "shelf.copies=" + String(f.repository.countShelfCopies("书 甲", "作者 甲")),
    "copySessions.count=" + rows.length,
    "copySessions.rows=" + joinRows(rows.map(fmtSession)),
  ]);
}

function scenario08(): void {
  const s = "08 副本会话：书架有 2 个副本时未归属历史不计入任何副本";
  const f = fixture();
  f.bookDao.seedShelf("书 甲", "作者 甲");
  f.bookDao.seedShelf("书 甲", "作者 甲");
  f.bookDao.shelfCount = 2;
  f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlA", D0 + 3600000, D0 + 7200000, 0));
  f.dao.seedSession(session("dev2", "书 甲", "作者 甲", "", D0 + 3900000, D0 + 7500000, 0));
  const rows = f.repository.getBookCopySessions("urlA", "书 甲", "作者 甲");
  scenario(s, [
    "shelf.copies2=" + String(f.repository.countShelfCopies("书 甲", "作者 甲")),
    "ownedOnly.count=" + rows.length,
    "ownedOnly.rows=" + joinRows(rows.map(fmtSession)),
  ]);
}

function scenario09(): void {
  const s = "09 书架副本计数：走 BookMatchKey 口径（书名空为 0、作者空视为兼容）";
  const f = fixture();
  f.bookDao.seedShelf("书 甲", "作者 甲");
  f.bookDao.seedShelf("书 乙", "作者 乙");
  scenario(s, [
    "copies.hit=" + String(f.repository.countShelfCopies("书 甲", "作者 甲")),
    "copies.blankName=" + String(f.repository.countShelfCopies("", "作者 甲")),
    "copies.blankAuthor=" + String(f.repository.countShelfCopies("书 乙", "")),
  ]);
}

function scenario10(): void {
  const s = "10 副本时间线：按本地日期分组、日期倒序、日内按开始时间倒序";
  const f = fixture();
  f.bookDao.seedShelf("书 甲", "作者 甲");
  f.bookDao.shelfCount = 1;
  f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlA", D0 + 3600000, D0 + 7200000, 0));
  f.dao.seedSession(session("dev2", "书 甲", "作者 甲", "", D0 + 3900000, D0 + 7500000, 0));
  f.dao.seedSession(session("dev1", "书 甲", "作者 甲", "urlA", D1 + 3600000, D1 + 7200000, 0));
  const days = f.repository.getBookCopyTimelineDays("urlA", "书 甲", "作者 甲");
  scenario(s, ["timeline.count=" + days.length, "timeline.rows=" + joinRows(days.map(fmtDay))]);
}

function scenario11(): void {
  const s = "11 作品累计时长：SUM 全设备、无行返回 null 时折成 0";
  const f = fixture();
  seedRecords(f);
  scenario(s, [
    "readTime.hit=" + String(f.repository.getBookReadTime("书 甲", "作者 甲")),
    "readTime.missing=" + String(f.repository.getBookReadTime("书 丙", "作者 丙")),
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

process.stdout.write(JSON.stringify(out) + "\n");
