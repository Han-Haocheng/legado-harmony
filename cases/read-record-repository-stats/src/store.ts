// 转写面：ReadRecordRepository 统计方法族（上游 L41-42、L99-253、L329-337）。
// 与 progress-save、record-repository-delete 同属一份 990 行真文件的方法族子集。
//
// 转写约定（与 harness/Main.kt 一一对应）：
// - Flow<T> → 同步集合：上游每个 Flow 只被 first() 取一次快照，这里直接返回集合。
// - groupBy → Map + 首次出现顺序键表（Kotlin groupBy 保留插入序）。
// - combine/flowOn → 直取两个上游快照；flowOn 是调度语义，单线程转写里不存在。
// - withContext(Dispatchers.IO) → 恒等：上游块内无挂起点。
// - suspend → 同步方法：转写面无真实挂起。

export interface ReadRecord {
  id: number;
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  readTime: number;
  lastRead: number;
}

export interface ReadRecordDetail {
  id: number;
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  date: string;
  readTime: number;
  readWords: number;
  firstReadTime: number;
  lastReadTime: number;
}

export interface ReadRecordSession {
  id: number;
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  bookUrl: string;
  startTime: number;
  endTime: number;
  words: number;
}

export interface ReadRecordTimelineDay {
  date: string;
  sessions: ReadRecordSession[];
}

export interface ShelfBookSummary {
  bookUrl: string;
  name: string;
  author: string;
}

/** 上游 ReadRecordIdentity 的逐字对应（NFKC 在 BookMatchKey 里做）。 */
export class ReadRecordIdentity {
  static bookName(value: string): string {
    return normalize(value);
  }

  static author(value: string): string {
    return normalize(value);
  }
}

function normalize(value: string): string {
  return value.replace(/[\p{Z}\s]+/gu, " ").trim();
}

/** 上游 domain/model/BookMatchKey.kt 的逐字对应。 */
export class BookMatchKey {
  static of(value: string): string {
    return ReadRecordIdentity.bookName(value.normalize("NFKC"));
  }

  static authorCompatible(left: string, right: string): boolean {
    return left === "" || right === "" || left === right;
  }
}

/** Kotlin String.isBlank()：只有空白字符即视为空。 */
function isBlank(value: string): boolean {
  return value === "" || !/\S/u.test(value);
}

export class AppDatabase {
  bookDao: BookDaoStub = new BookDaoStub();
}

/** ReadRecordDao 的内存实现：按上游 @Query 的 SQL 语义复现读路径。 */
export class ReadRecordDaoStub {
  private recordRows: ReadRecord[] = [];
  private detailRows: ReadRecordDetail[] = [];
  private sessionRows: ReadRecordSession[] = [];
  private nextSessionId: number = 0;

  insert(record: ReadRecord): void {
    this.recordRows.push(record);
  }

  insertDetail(detail: ReadRecordDetail): void {
    this.detailRows.push(detail);
  }

  seedSession(session: ReadRecordSession): ReadRecordSession {
    let row: ReadRecordSession = session;
    if (session.id <= 0) {
      this.nextSessionId = this.nextSessionId + 1;
      row = copySession(session, this.nextSessionId);
    }
    if (row.id > this.nextSessionId) this.nextSessionId = row.id;
    this.sessionRows.push(row);
    return row;
  }

  /** 上游 L156-158：ORDER BY lastRead DESC。 */
  getAllReadRecordsSortedByLastRead(): ReadRecord[] {
    return this.recordRows.slice().sort((a: ReadRecord, b: ReadRecord) => b.lastRead - a.lastRead);
  }

  /** 上游 L160-162：书名或作者 LIKE '%query%'，ORDER BY lastRead DESC。 */
  searchReadRecordsByLastRead(query: string): ReadRecord[] {
    return this.recordRows
      .filter((it: ReadRecord) => it.bookName.includes(query) || it.bookAuthor.includes(query))
      .sort((a: ReadRecord, b: ReadRecord) => b.lastRead - a.lastRead);
  }

  /** 上游 L254-255：ORDER BY date DESC, lastReadTime DESC。 */
  getAllDetails(): ReadRecordDetail[] {
    return this.sortedDetails(this.detailRows);
  }

  /** 上游 L257-258。 */
  searchDetails(query: string): ReadRecordDetail[] {
    return this.sortedDetails(
      this.detailRows.filter((it: ReadRecordDetail) => it.bookName.includes(query) || it.bookAuthor.includes(query)),
    );
  }

  /** 上游 L263-265：ORDER BY startTime ASC。 */
  getAllSessions(): ReadRecordSession[] {
    return this.sessionRows.slice().sort((a: ReadRecordSession, b: ReadRecordSession) => a.startTime - b.startTime);
  }

  /** 上游 L346-347：SELECT SUM(readTime)；无行时 SQL 返回 NULL。 */
  getReadTimeFlow(bookName: string, bookAuthor: string): number | null {
    const hits: ReadRecord[] = this.recordRows.filter(
      (it: ReadRecord) => it.bookName === bookName && it.bookAuthor === bookAuthor,
    );
    if (hits.length === 0) return null;
    let total = 0;
    for (const row of hits) total = total + row.readTime;
    return total;
  }

  private sortedDetails(rows: ReadRecordDetail[]): ReadRecordDetail[] {
    return rows.slice().sort((a: ReadRecordDetail, b: ReadRecordDetail) => {
      if (a.date !== b.date) return a.date < b.date ? 1 : -1;
      return b.lastReadTime - a.lastReadTime;
    });
  }
}

/** BookDao 的内存实现：书架投影与存量 Flow。 */
export class BookDaoStub {
  private shelfRows: ShelfBookSummary[] = [];
  shelfCount: number = 0;

  seedShelf(name: string, author: string): void {
    this.shelfRows.push({
      bookUrl: "shelf:" + name + "|" + author + "#" + this.shelfRows.length,
      name: name,
      author: author,
    });
  }

  /** 上游 L787。 */
  getShelfBookSummaries(): ShelfBookSummary[] {
    return this.shelfRows.slice();
  }

  /** 上游 L796。 */
  flowBookCount(): number {
    return this.shelfCount;
  }
}

export class ReadRecordRepository {
  private readonly dao: ReadRecordDaoStub;
  private readonly database: AppDatabase;

  constructor(dao: ReadRecordDaoStub, database: AppDatabase) {
    this.dao = dao;
    this.database = database;
  }

  /** 上游 L41-42。 */
  private toDateString(epochMilliseconds: number): string {
    return civilDate(epochMilliseconds);
  }

  /** 上游 L99-121。 */
  getLatestReadRecords(query: string): ReadRecord[] {
    const source: ReadRecord[] = isBlank(query)
      ? this.dao.getAllReadRecordsSortedByLastRead()
      : this.dao.searchReadRecordsByLastRead(query);
    const keyOf = (it: ReadRecord): string => it.bookName + "\u0000" + it.bookAuthor;
    const out: ReadRecord[] = [];
    for (const sameBook of groupBy(source, keyOf).values()) {
      const head: ReadRecord = sameBook[0];
      let readTime = 0;
      let lastRead = sameBook[0].lastRead;
      for (const row of sameBook) {
        readTime = readTime + row.readTime;
        if (row.lastRead > lastRead) lastRead = row.lastRead;
      }
      out.push(copyRecord(head, "", readTime, lastRead));
    }
    out.sort((a: ReadRecord, b: ReadRecord) => b.lastRead - a.lastRead);
    return out;
  }

  /** 上游 L123-149。 */
  getAllRecordDetails(query: string): ReadRecordDetail[] {
    const source: ReadRecordDetail[] = isBlank(query) ? this.dao.getAllDetails() : this.dao.searchDetails(query);
    const keyOf = (it: ReadRecordDetail): string => it.bookName + "\u0000" + it.bookAuthor + "\u0000" + it.date;
    const out: ReadRecordDetail[] = [];
    for (const sameDay of groupBy(source, keyOf).values()) {
      const head: ReadRecordDetail = sameDay[0];
      let readTime = 0;
      let readWords = 0;
      let firstReadTime = 0;
      let lastReadTime = sameDay[0].lastReadTime;
      for (const row of sameDay) {
        readTime = readTime + row.readTime;
        readWords = readWords + row.readWords;
        if (row.firstReadTime > 0 && (firstReadTime === 0 || row.firstReadTime < firstReadTime)) {
          firstReadTime = row.firstReadTime;
        }
        if (row.lastReadTime > lastReadTime) lastReadTime = row.lastReadTime;
      }
      out.push(copyDetail(head, "", readTime, readWords, firstReadTime, lastReadTime));
    }
    out.sort((a: ReadRecordDetail, b: ReadRecordDetail) => {
      if (a.date !== b.date) return a.date < b.date ? 1 : -1;
      return b.lastReadTime - a.lastReadTime;
    });
    return out;
  }

  /** 上游 L160-178。 */
  getBookSessions(bookName: string, bookAuthor: string): ReadRecordSession[] {
    const source: ReadRecordSession[] = this.dao.getAllSessions();
    const filtered: ReadRecordSession[] = source.filter(
      (it: ReadRecordSession) => it.bookName === bookName && it.bookAuthor === bookAuthor,
    );
    const out: ReadRecordSession[] = [];
    const seen: string[] = [];
    for (const row of filtered) {
      const key: string = sessionKey(row, true);
      if (seen.indexOf(key) >= 0) continue;
      seen.push(key);
      out.push(row);
    }
    return out;
  }

  /** 上游 L180-212。 */
  getBookCopySessions(bookUrl: string, bookName: string, bookAuthor: string): ReadRecordSession[] {
    if (isBlank(bookUrl)) return this.getBookSessions(bookName, bookAuthor);
    const sessions: ReadRecordSession[] = this.dao.getAllSessions();
    // combine(...) { sessions, _ -> ... }：第二个上游只是失效信号，不参与计算。
    const scoped: ReadRecordSession[] = sessions.filter(
      (it: ReadRecordSession) => it.bookName === bookName && it.bookAuthor === bookAuthor,
    );
    const owned: ReadRecordSession[] = scoped.filter((it: ReadRecordSession) => it.bookUrl === bookUrl);
    const unowned: ReadRecordSession[] = scoped.filter((it: ReadRecordSession) => isBlank(it.bookUrl));
    const includeUnowned: boolean = unowned.length > 0 && this.countShelfCopies(bookName, bookAuthor) <= 1;
    const merged: ReadRecordSession[] = includeUnowned ? owned.concat(unowned) : owned;
    const out: ReadRecordSession[] = [];
    const seen: string[] = [];
    for (const row of merged) {
      const key: string = sessionKey(row, false);
      if (seen.indexOf(key) >= 0) continue;
      seen.push(key);
      out.push(row);
    }
    return out;
  }

  /** 上游 L214-231。 */
  countShelfCopies(bookName: string, bookAuthor: string): number {
    const name: string = BookMatchKey.of(bookName);
    if (name === "") return 0;
    const author: string = BookMatchKey.of(bookAuthor);
    let count = 0;
    for (const candidate of this.database.bookDao.getShelfBookSummaries()) {
      if (BookMatchKey.of(candidate.name) === name && BookMatchKey.authorCompatible(author, BookMatchKey.of(candidate.author))) {
        count = count + 1;
      }
    }
    return count;
  }

  /** 上游 L241-247。 */
  getBookCopyTimelineDays(bookUrl: string, bookName: string, bookAuthor: string): ReadRecordTimelineDay[] {
    return toTimelineDays(this.getBookCopySessions(bookUrl, bookName, bookAuthor), (it: number) => this.toDateString(it));
  }

  /** 上游 L249-253。 */
  getBookReadTime(bookName: string, bookAuthor: string): number {
    const value = this.dao.getReadTimeFlow(bookName, bookAuthor);
    return value === null ? 0 : value;
  }
}

/** 上游 L329-337：按日期分组、日期倒序、日内按开始时间倒序。 */
function toTimelineDays(
  sessions: ReadRecordSession[],
  toDate: (epochMilliseconds: number) => string,
): ReadRecordTimelineDay[] {
  const keys: string[] = [];
  const buckets = new Map<string, ReadRecordSession[]>();
  for (const row of sessions) {
    const key: string = toDate(row.startTime);
    const bucket = buckets.get(key);
    if (bucket === undefined) {
      keys.push(key);
      buckets.set(key, [row]);
    } else {
      bucket.push(row);
    }
  }
  keys.sort((a: string, b: string) => (a === b ? 0 : a < b ? 1 : -1));
  const out: ReadRecordTimelineDay[] = [];
  for (const key of keys) {
    const daySessions: ReadRecordSession[] = buckets.get(key) as ReadRecordSession[];
    daySessions.sort((a: ReadRecordSession, b: ReadRecordSession) => b.startTime - a.startTime);
    out.push({ date: key, sessions: daySessions });
  }
  return out;
}

function groupBy<T>(rows: T[], keyOf: (row: T) => string): Map<string, T[]> {
  const out = new Map<string, T[]>();
  for (const row of rows) {
    const key: string = keyOf(row);
    const bucket = out.get(key);
    if (bucket === undefined) out.set(key, [row]);
    else bucket.push(row);
  }
  return out;
}

function sessionKey(row: ReadRecordSession, withUrl: boolean): string {
  const fields: string[] = withUrl
    ? [row.bookName, row.bookAuthor, row.bookUrl, String(row.startTime), String(row.endTime), String(row.words)]
    : [row.bookName, row.bookAuthor, String(row.startTime), String(row.endTime), String(row.words)];
  return fields.join("\u0000");
}

function copyRecord(base: ReadRecord, deviceId: string, readTime: number, lastRead: number): ReadRecord {
  return {
    id: base.id,
    deviceId: deviceId,
    bookName: base.bookName,
    bookAuthor: base.bookAuthor,
    readTime: readTime,
    lastRead: lastRead,
  };
}

function copyDetail(
  base: ReadRecordDetail,
  deviceId: string,
  readTime: number,
  readWords: number,
  firstReadTime: number,
  lastReadTime: number,
): ReadRecordDetail {
  return {
    id: base.id,
    deviceId: deviceId,
    bookName: base.bookName,
    bookAuthor: base.bookAuthor,
    date: base.date,
    readTime: readTime,
    readWords: readWords,
    firstReadTime: firstReadTime,
    lastReadTime: lastReadTime,
  };
}

function copySession(base: ReadRecordSession, id: number): ReadRecordSession {
  return {
    id: id,
    deviceId: base.deviceId,
    bookName: base.bookName,
    bookAuthor: base.bookAuthor,
    bookUrl: base.bookUrl,
    startTime: base.startTime,
    endTime: base.endTime,
    words: base.words,
  };
}

/** 纯算术历法：UTC 毫秒 → yyyy-MM-dd，不依赖 Date/TimeZone。 */
export function civilDate(epochMilliseconds: number): string {
  const days: number = Math.floor(epochMilliseconds / 86400000);
  const z: number = days + 719468;
  const era: number = Math.floor(z / 146097);
  const doe: number = z - era * 146097;
  const yoe: number = Math.floor((doe - Math.floor(doe / 1460) + Math.floor(doe / 36524) - Math.floor(doe / 146096)) / 365);
  const y: number = yoe + era * 400;
  const doy: number = doe - (365 * yoe + Math.floor(yoe / 4) - Math.floor(yoe / 100));
  const mp: number = Math.floor((5 * doy + 2) / 153);
  const d: number = doy - Math.floor((153 * mp + 2) / 5) + 1;
  const m: number = mp < 10 ? mp + 3 : mp - 9;
  const year: number = m <= 2 ? y + 1 : y;
  return String(year) + "-" + pad2(m) + "-" + pad2(d);
}

function pad2(value: number): string {
  return value < 10 ? "0" + String(value) : String(value);
}
