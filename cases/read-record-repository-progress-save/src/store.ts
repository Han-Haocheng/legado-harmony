// read-record-repository-progress-save 的 TS 转写：
//   1) 上游 ReadRecordRepository.kt 的 save 方法族（saveReadSession + 归一化 / 跨日拆分 / 未知作者合并 / 汇总重算）；
//   2) save 路径的 readRecord DAO 替身（内存表 + REPLACE 主键 + 事务快照回滚）；
//   3) 边界替身：AppDatabase / SettingsRepository / Book（只读 disableReadRecord）。
//
// 语义边界（与 README「证据边界」一致，不是等价声明）：
//  - 时区：Kotlin 侧 harness 把默认时区钉成 UTC，TS 侧用「epoch 毫秒 -> UTC 日期」的纯算术（civil_from_days），
//    不依赖 Date/locale；非 UTC 时区的本地日切分不在 golden 覆盖面内。
//  - Flow / 协程：Kotlin 的 Flow.first() / withContext(Dispatchers.IO) 在 TS 里退化为直接调用（单线程模型下不可观测）。
//  - 上游 ReadRecord.lastRead 默认是 System.currentTimeMillis()：golden 里可观测的行都带显式 lastRead，
//    因此 TS 侧构造时统一给 0；这条差异在 README「未覆盖」里点名。

const NUL = String.fromCharCode(0);
const SOH = String.fromCharCode(1);
const WHITESPACE = /[\p{Z}\s]+/gu;
const DAY_MS = 86400000;

function pad(value: number, width: number): string {
  let text = String(value);
  while (text.length < width) text = "0" + text;
  return text;
}

/** epoch 毫秒 -> UTC 日期（Howard Hinnant civil_from_days），与 Kotlin 侧 java.time 的 UTC 结果一致。 */
export function toDateString(epochMillis: number): string {
  const shifted = Math.floor(epochMillis / DAY_MS) + 719468;
  const era = Math.floor(shifted / 146097);
  const doe = shifted - era * 146097;
  const yoe = Math.floor((doe - Math.floor(doe / 1460) + Math.floor(doe / 36524) - Math.floor(doe / 146096)) / 365);
  const yearOfEra = yoe + era * 400;
  const doy = doe - (365 * yoe + Math.floor(yoe / 4) - Math.floor(yoe / 100));
  const mp = Math.floor((5 * doy + 2) / 153);
  const day = doy - Math.floor((153 * mp + 2) / 5) + 1;
  const month = mp + (mp < 10 ? 3 : -9);
  const year = yearOfEra + (month <= 2 ? 1 : 0);
  return pad(year, 4) + "-" + pad(month, 2) + "-" + pad(day, 2);
}

/** 当天 00:00 UTC 的毫秒值（上游 LocalDate.atStartOfDay(zone) 在 UTC 下的等价物）。 */
function dayStartMillis(epochMillis: number): number {
  return Math.floor(epochMillis / DAY_MS) * DAY_MS;
}

// ---------------------------------------------------------------- 实体（上游 data/entities/readRecord 的镜像）

export interface ReadRecord {
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  readTime: number;
  lastRead: number;
}

export function readRecord(
  deviceId: string,
  bookName: string,
  bookAuthor: string,
  readTime: number,
  lastRead: number,
): ReadRecord {
  return { deviceId: deviceId, bookName: bookName, bookAuthor: bookAuthor, readTime: readTime, lastRead: lastRead };
}

export interface ReadRecordDetail {
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  date: string;
  readTime: number;
  readWords: number;
  firstReadTime: number;
  lastReadTime: number;
}

export function readRecordDetail(
  deviceId: string,
  bookName: string,
  bookAuthor: string,
  date: string,
  readTime: number,
  readWords: number,
  firstReadTime: number,
  lastReadTime: number,
): ReadRecordDetail {
  return {
    deviceId: deviceId, bookName: bookName, bookAuthor: bookAuthor, date: date,
    readTime: readTime, readWords: readWords, firstReadTime: firstReadTime, lastReadTime: lastReadTime,
  };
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

export function readRecordSession(
  id: number,
  deviceId: string,
  bookName: string,
  bookAuthor: string,
  bookUrl: string,
  startTime: number,
  endTime: number,
  words: number,
): ReadRecordSession {
  return {
    id: id, deviceId: deviceId, bookName: bookName, bookAuthor: bookAuthor, bookUrl: bookUrl,
    startTime: startTime, endTime: endTime, words: words,
  };
}

export class ReadRecordIdentity {
  static bookName(value: string): string {
    return ReadRecordIdentity.normalize(value);
  }

  static author(value: string): string {
    return ReadRecordIdentity.normalize(value);
  }

  static key(bookName: string, author: string): string {
    return ReadRecordIdentity.bookName(bookName) + NUL + ReadRecordIdentity.author(author);
  }

  private static normalize(value: string): string {
    return value.replace(WHITESPACE, " ").trim();
  }
}

export type ReadRecordAliasAction = "MERGE" | "KEEP";

// Node 的 --experimental-strip-types 不支持 enum（不可擦除语法），用字面量联合 + const 对象代替
export const ReadRecordAliasAction = {
  MERGE: "MERGE" as ReadRecordAliasAction,
  KEEP: "KEEP" as ReadRecordAliasAction,
};

export class ReadRecordAliasDecision {
  static key(bookName: string, author: string): string {
    return ReadRecordIdentity.key(bookName, author);
  }

  static encode(key: string, action: ReadRecordAliasAction): string {
    return key + SOH + String(action).toLowerCase();
  }

  static decode(line: string, key: string): ReadRecordAliasAction | null {
    const prefix = key + SOH;
    if (!line.startsWith(prefix)) return null;
    const rest = line.substring(prefix.length);
    if (rest === "merge") return ReadRecordAliasAction.MERGE;
    if (rest === "keep") return ReadRecordAliasAction.KEEP;
    return null;
  }
}

export class ReadRecordTimeTotals {
  static legacy(readTime: number, sessionTime: number): number {
    return Math.max(readTime - sessionTime, 0);
  }

  static total(sessionTime: number, legacyReadTime: number): number {
    return sessionTime + Math.max(legacyReadTime, 0);
  }
}

// ---------------------------------------------------------------- 边界替身：内存表 / AppDatabase / 偏好 / Book

export interface TransactionalTable {
  snapshotRows(): Map<string, object>;
  restoreRows(rows: Map<string, object>): void;
}

export class MemoryTable<T extends object> implements TransactionalTable {
  private readonly rows: Map<string, T> = new Map<string, T>();
  private readonly idOf: (row: T) => string;

  constructor(idOf: (row: T) => string) {
    this.idOf = idOf;
  }

  upsert(row: T): void {
    this.rows.set(this.idOf(row), row);
  }

  deleteWhere(predicate: (row: T) => boolean): void {
    const doomed: string[] = [];
    this.rows.forEach((row: T, key: string) => {
      if (predicate(row)) doomed.push(key);
    });
    doomed.forEach((key: string) => {
      this.rows.delete(key);
    });
  }

  all(): T[] {
    return Array.from(this.rows.values());
  }

  find(predicate: (row: T) => boolean): T[] {
    return this.all().filter(predicate);
  }

  findOne(predicate: (row: T) => boolean): T | null {
    const all: T[] = this.all();
    for (let i = 0; i < all.length; i++) {
      if (predicate(all[i])) return all[i];
    }
    return null;
  }

  size(): number {
    return this.rows.size;
  }

  snapshotRows(): Map<string, object> {
    const copy: Map<string, object> = new Map<string, object>();
    this.rows.forEach((row: T, key: string) => {
      copy.set(key, row);
    });
    return copy;
  }

  restoreRows(rows: Map<string, object>): void {
    this.rows.clear();
    rows.forEach((row: object, key: string) => {
      this.rows.set(key, row as T);
    });
  }
}

export interface Book {
  bookUrl: string;
  name: string;
  author: string;
  disableReadRecord: boolean;
}

export interface BookDao {
  getBook(bookUrl: string): Book | null;
}

export class EmptyBookDao implements BookDao {
  private readonly books: Map<string, Book> = new Map<string, Book>();

  constructor(books: Book[]) {
    books.forEach((book: Book) => {
      this.books.set(book.bookUrl, book);
    });
  }

  getBook(bookUrl: string): Book | null {
    const found: Book | undefined = this.books.get(bookUrl);
    return found === undefined ? null : found;
  }
}

/** AppDatabase 替身：withTransaction = 进入时全表快照、抛异常逐表恢复（对应 Room runInTransaction）。 */
export class AppDatabase {
  readonly bookDao: BookDao;
  private readonly tables: TransactionalTable[] = [];
  private transactionCount: number = 0;
  private rollbackCount: number = 0;

  constructor(bookDao: BookDao) {
    this.bookDao = bookDao;
  }

  get transactions(): number {
    return this.transactionCount;
  }

  get rollbacks(): number {
    return this.rollbackCount;
  }

  table<T extends object>(idOf: (row: T) => string): MemoryTable<T> {
    const created: MemoryTable<T> = new MemoryTable<T>(idOf);
    this.tables.push(created);
    return created;
  }

  withTransaction(block: () => void): void {
    this.transactionCount = this.transactionCount + 1;
    const snapshots: Map<TransactionalTable, Map<string, object>> = new Map<TransactionalTable, Map<string, object>>();
    this.tables.forEach((table: TransactionalTable) => {
      snapshots.set(table, table.snapshotRows());
    });
    try {
      block();
    } catch (error) {
      this.rollbackCount = this.rollbackCount + 1;
      snapshots.forEach((rows: Map<string, object>, table: TransactionalTable) => {
        table.restoreRows(rows);
      });
      throw error;
    }
  }
}

/** SettingsRepository 替身：save 路径只读 Boolean（总开关）与 String（作者归属决定）。 */
export class SettingsRepository {
  private readonly values: Map<string, string | boolean> = new Map<string, string | boolean>();

  put(key: string, value: string | boolean): void {
    this.values.set(key, value);
  }

  getBoolean(name: string, defaultValue: boolean): boolean {
    const value: string | boolean | undefined = this.values.get(name);
    return typeof value === "boolean" ? value : defaultValue;
  }

  getString(name: string, defaultValue: string): string {
    const value: string | boolean | undefined = this.values.get(name);
    return typeof value === "string" ? value : defaultValue;
  }
}

// ---------------------------------------------------------------- readRecord DAO 替身（14 个点名方法）

function joinKey(parts: string[]): string {
  return parts.join("|");
}

export class ReadRecordDaoStub {
  readonly recordTable: MemoryTable<ReadRecord>;
  readonly detailTable: MemoryTable<ReadRecordDetail>;
  readonly sessionTable: MemoryTable<ReadRecordSession>;
  failOnDetailInsert: boolean = false;
  private lastSessionId: number = 0;

  constructor(database: AppDatabase) {
    this.recordTable = database.table<ReadRecord>((row: ReadRecord) => joinKey([row.deviceId, row.bookName, row.bookAuthor]));
    this.detailTable = database.table<ReadRecordDetail>((row: ReadRecordDetail) => joinKey([row.deviceId, row.bookName, row.bookAuthor, row.date]));
    this.sessionTable = database.table<ReadRecordSession>((row: ReadRecordSession) => String(row.id));
  }

  getReadRecord(deviceId: string, bookName: string, bookAuthor: string): ReadRecord | null {
    return this.recordTable.findOne((row: ReadRecord) => row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor);
  }

  insert(record: ReadRecord): void {
    this.recordTable.upsert(record);
  }

  update(record: ReadRecord): void {
    this.recordTable.upsert(record);
  }

  insertDetail(detail: ReadRecordDetail): void {
    if (this.failOnDetailInsert) throw new Error("stub: insertDetail failed");
    this.detailTable.upsert(detail);
  }

  getDetail(deviceId: string, bookName: string, bookAuthor: string, date: string): ReadRecordDetail | null {
    return this.detailTable.findOne((row: ReadRecordDetail) =>
      row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor && row.date === date);
  }

  insertSession(session: ReadRecordSession): void {
    let id: number = session.id;
    if (session.id > 0) {
      if (session.id > this.lastSessionId) this.lastSessionId = session.id;
    } else {
      this.lastSessionId = this.lastSessionId + 1;
      id = this.lastSessionId;
    }
    this.sessionTable.upsert(readRecordSession(id, session.deviceId, session.bookName, session.bookAuthor,
      session.bookUrl, session.startTime, session.endTime, session.words));
  }

  getSession(
    deviceId: string, bookName: string, bookAuthor: string, bookUrl: string,
    startTime: number, endTime: number, words: number,
  ): ReadRecordSession | null {
    return this.sessionTable.findOne((row: ReadRecordSession) =>
      row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor &&
        row.bookUrl === bookUrl && row.startTime === startTime && row.endTime === endTime && row.words === words);
  }

  getSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): ReadRecordSession[] {
    return this.sessionTable.find((row: ReadRecordSession) =>
      row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor);
  }

  getDetailsByBook(deviceId: string, bookName: string, bookAuthor: string): ReadRecordDetail[] {
    return this.detailTable.find((row: ReadRecordDetail) =>
      row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor);
  }

  getReadRecordsByName(bookName: string, bookAuthor: string): ReadRecord[] {
    return this.recordTable.find((row: ReadRecord) => row.bookName === bookName && row.bookAuthor === bookAuthor);
  }

  updateSession(session: ReadRecordSession): void {
    this.sessionTable.upsert(session);
  }

  deleteReadRecord(record: ReadRecord): void {
    this.recordTable.deleteWhere((row: ReadRecord) =>
      row.deviceId === record.deviceId && row.bookName === record.bookName && row.bookAuthor === record.bookAuthor);
  }

  deleteDuplicateSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): void {
    const scoped: ReadRecordSession[] = this.getSessionsByBook(deviceId, bookName, bookAuthor);
    const minIdByGroup: Map<string, number> = new Map<string, number>();
    scoped.forEach((session: ReadRecordSession) => {
      const groupKey: string = [
        session.bookName, session.bookAuthor, session.bookUrl,
        String(session.startTime), String(session.endTime), String(session.words),
      ].join(SOH);
      const current: number | undefined = minIdByGroup.get(groupKey);
      if (current === undefined || session.id < current) minIdByGroup.set(groupKey, session.id);
    });
    const keepIds: number[] = Array.from(minIdByGroup.values());
    this.sessionTable.deleteWhere((row: ReadRecordSession) =>
      row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor &&
        keepIds.indexOf(row.id) < 0);
  }

  deleteDetailsByBook(deviceId: string, bookName: string, bookAuthor: string): void {
    this.detailTable.deleteWhere((row: ReadRecordDetail) =>
      row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor);
  }

  sessionDump(): string {
    return this.sessionTable.all().map((session: ReadRecordSession): string =>
      String(session.id) + "|" + session.deviceId + "|" + session.bookName + "|" + session.bookAuthor +
        "|" + session.bookUrl + "|" + String(session.startTime) + "|" + String(session.endTime) + "|" + String(session.words)).join(";");
  }

  recordDump(): string {
    return this.recordTable.all().map((record: ReadRecord): string =>
      record.deviceId + "|" + record.bookName + "|" + record.bookAuthor + "|" + String(record.readTime) +
        "|" + String(record.lastRead)).join(";");
  }

  detailDump(): string {
    return this.detailTable.all().map((detail: ReadRecordDetail): string =>
      detail.deviceId + "|" + detail.bookName + "|" + detail.bookAuthor + "|" + detail.date + "|" +
        String(detail.readTime) + "|" + String(detail.readWords) + "|" +
        String(detail.firstReadTime) + "|" + String(detail.lastReadTime)).join(";");
  }
}

// ---------------------------------------------------------------- ReadRecordRepository.save 方法族

function copySession(
  id: number, deviceId: string, bookName: string, bookAuthor: string, bookUrl: string,
  startTime: number, endTime: number, words: number,
): ReadRecordSession {
  return readRecordSession(id, deviceId, bookName, bookAuthor, bookUrl, startTime, endTime, words);
}

function tripleKey(deviceId: string, bookName: string, bookAuthor: string): string {
  return deviceId + "|" + bookName + "|" + bookAuthor;
}

/**
 * 上游 ReadRecordRepository 的 save 方法族镜像。方法名、调用顺序、分支与上游一一对应；
 * 差异只有「suspend/Flow -> 同步」与「Map/List 的构造方式」。
 */
export class ReadRecordRepository {
  private readonly dao: ReadRecordDaoStub;
  private readonly database: AppDatabase;
  private readonly preferences: SettingsRepository;

  constructor(dao: ReadRecordDaoStub, database: AppDatabase, preferences: SettingsRepository) {
    this.dao = dao;
    this.database = database;
    this.preferences = preferences;
  }

  saveReadSession(newSession: ReadRecordSession): void {
    if (!this.preferences.getBoolean("enableReadRecord", true)) return;
    if (newSession.endTime <= newSession.startTime) return;
    if (newSession.bookUrl !== "") {
      const book: Book | null = this.database.bookDao.getBook(newSession.bookUrl);
      if (book !== null && book.disableReadRecord) return;
    }
    const normalizedSession: ReadRecordSession = copySession(
      newSession.id, newSession.deviceId,
      ReadRecordIdentity.bookName(newSession.bookName), ReadRecordIdentity.author(newSession.bookAuthor),
      newSession.bookUrl, newSession.startTime, newSession.endTime, newSession.words,
    );
    this.database.withTransaction(() => {
      if (normalizedSession.bookAuthor !== "" && !this.hasKeepAliasDecision(normalizedSession.bookName, normalizedSession.bookAuthor)) {
        const unknownAuthorRecord: ReadRecord | null = this.dao.getReadRecord(
          normalizedSession.deviceId, normalizedSession.bookName, "");
        if (unknownAuthorRecord !== null) {
          this.mergeSingleReadRecordInto(
            readRecord(normalizedSession.deviceId, normalizedSession.bookName, normalizedSession.bookAuthor, 0, 0),
            unknownAuthorRecord,
          );
        }
      }
      const existingSession: ReadRecordSession | null = this.dao.getSession(
        normalizedSession.deviceId, normalizedSession.bookName, normalizedSession.bookAuthor,
        normalizedSession.bookUrl, normalizedSession.startTime, normalizedSession.endTime, normalizedSession.words,
      );
      if (existingSession !== null) return;
      const segmentDuration: number = normalizedSession.endTime - normalizedSession.startTime;
      this.dao.insertSession(normalizedSession);
      this.durationByDateOfSession(normalizedSession).forEach((duration: number, date: string) => {
        this.updateReadRecordDetail(
          normalizedSession, duration,
          date === toDateString(normalizedSession.startTime) ? normalizedSession.words : 0, date,
        );
      });
      this.updateReadRecord(normalizedSession, segmentDuration);
    });
  }

  private hasKeepAliasDecision(bookName: string, bookAuthor: string): boolean {
    const key: string = ReadRecordIdentity.key(bookName, bookAuthor);
    const lines: string[] = this.preferences.getString("readRecordAliasDecisions", "").split("\n");
    for (let i = 0; i < lines.length; i++) {
      const action: ReadRecordAliasAction | null = ReadRecordAliasDecision.decode(lines[i], key);
      if (action !== null) return action === ReadRecordAliasAction.KEEP;
    }
    return false;
  }

  private updateReadRecord(session: ReadRecordSession, durationDelta: number): void {
    if (durationDelta <= 0) return;
    const existingRecord: ReadRecord | null = this.dao.getReadRecord(session.deviceId, session.bookName, session.bookAuthor);
    if (existingRecord !== null) {
      this.dao.update(readRecord(existingRecord.deviceId, existingRecord.bookName, existingRecord.bookAuthor,
        existingRecord.readTime + durationDelta, session.endTime));
    } else {
      this.dao.insert(readRecord(session.deviceId, session.bookName, session.bookAuthor, durationDelta, session.endTime));
    }
  }

  private updateReadRecordDetail(session: ReadRecordSession, durationDelta: number, wordsDelta: number, dateString: string): void {
    if (durationDelta <= 0 && wordsDelta <= 0) return;
    const bounds: number[] | null = this.boundsOnDate(session, dateString);
    if (bounds === null) return;
    const segmentStart: number = bounds[0];
    const segmentEnd: number = bounds[1];
    const existingDetail: ReadRecordDetail | null = this.dao.getDetail(
      session.deviceId, session.bookName, session.bookAuthor, dateString);
    if (existingDetail !== null) {
      existingDetail.readTime = existingDetail.readTime + durationDelta;
      existingDetail.readWords = existingDetail.readWords + wordsDelta;
      existingDetail.firstReadTime = ReadRecordRepository.minPositive(existingDetail.firstReadTime, segmentStart);
      existingDetail.lastReadTime = Math.max(existingDetail.lastReadTime, segmentEnd);
      this.dao.insertDetail(existingDetail);
    } else {
      this.dao.insertDetail(readRecordDetail(
        session.deviceId, session.bookName, session.bookAuthor, dateString,
        durationDelta, wordsDelta, segmentStart, segmentEnd,
      ));
    }
  }

  private mergeSingleReadRecordInto(targetRecord: ReadRecord, sourceRecord: ReadRecord): void {
    this.mergeIndependentReadRecords(targetRecord, [sourceRecord]);
  }

  private mergeIndependentReadRecords(targetRecord: ReadRecord, sourceRecords: ReadRecord[]): boolean {
    const resolvedTarget: ReadRecord | null = targetRecord.deviceId === ""
      ? ReadRecordRepository.maxByLastRead(this.dao.getReadRecordsByName(targetRecord.bookName, targetRecord.bookAuthor))
      : this.dao.getReadRecord(targetRecord.deviceId, targetRecord.bookName, targetRecord.bookAuthor);
    let targetDeviceId: string = "";
    if (resolvedTarget !== null) {
      targetDeviceId = resolvedTarget.deviceId;
    } else if (targetRecord.deviceId !== "") {
      targetDeviceId = targetRecord.deviceId;
    } else if (sourceRecords.length > 0) {
      targetDeviceId = sourceRecords[0].deviceId;
    } else {
      return false;
    }
    const target: ReadRecord = resolvedTarget !== null
      ? resolvedTarget
      : readRecord(targetDeviceId, targetRecord.bookName, targetRecord.bookAuthor, 0, targetRecord.lastRead);
    const resolvedSources: ReadRecord[] = [];
    sourceRecords.forEach((source: ReadRecord) => {
      const found: ReadRecord | null = this.dao.getReadRecord(source.deviceId, source.bookName, source.bookAuthor);
      if (found === null) return;
      const duplicate: boolean = resolvedSources.some((item: ReadRecord) =>
        item.deviceId === found.deviceId && item.bookName === found.bookName && item.bookAuthor === found.bookAuthor);
      if (!duplicate) resolvedSources.push(found);
    });
    const sources: ReadRecord[] = resolvedSources.filter((item: ReadRecord) =>
      !(item.deviceId === targetDeviceId && item.bookName === target.bookName && item.bookAuthor === target.bookAuthor));
    if (sources.length === 0) return false;

    const targetSessions: ReadRecordSession[] = this.dao.getSessionsByBook(targetDeviceId, target.bookName, target.bookAuthor);
    const targetDetails: ReadRecordDetail[] = this.dao.getDetailsByBook(targetDeviceId, target.bookName, target.bookAuthor);
    const sourceSessions: ReadRecordSession[][] = sources.map((source: ReadRecord) =>
      this.dao.getSessionsByBook(source.deviceId, source.bookName, source.bookAuthor));
    const sourceDetails: ReadRecordDetail[][] = sources.map((source: ReadRecord) =>
      this.dao.getDetailsByBook(source.deviceId, source.bookName, source.bookAuthor));
    const targetLegacy: number = ReadRecordTimeTotals.legacy(target.readTime, ReadRecordRepository.sumSessionTime(targetSessions));
    let sourceLegacy: number = 0;
    sources.forEach((source: ReadRecord, index: number) => {
      sourceLegacy = sourceLegacy + ReadRecordTimeTotals.legacy(source.readTime, ReadRecordRepository.sumSessionTime(sourceSessions[index]));
    });

    this.rebuildMergedDetails(target, targetDetails, targetSessions, sources, sourceDetails, sourceSessions);
    sources.forEach((source: ReadRecord, index: number) => {
      sourceSessions[index].forEach((session: ReadRecordSession) => {
        this.dao.updateSession(copySession(session.id, targetDeviceId, target.bookName, target.bookAuthor,
          session.bookUrl, session.startTime, session.endTime, session.words));
      });
      this.dao.deleteReadRecord(source);
    });
    this.dao.deleteDuplicateSessionsByBook(targetDeviceId, target.bookName, target.bookAuthor);
    let maxSourceLastRead: number = 0;
    sources.forEach((source: ReadRecord) => {
      if (source.lastRead > maxSourceLastRead) maxSourceLastRead = source.lastRead;
    });
    this.dao.insert(readRecord(target.deviceId, target.bookName, target.bookAuthor, target.readTime,
      Math.max(target.lastRead, maxSourceLastRead)));
    this.updateReadRecordTotal(targetDeviceId, target.bookName, target.bookAuthor, targetLegacy + sourceLegacy);
    return true;
  }

  private rebuildMergedDetails(
    target: ReadRecord,
    targetDetails: ReadRecordDetail[],
    targetSessions: ReadRecordSession[],
    sources: ReadRecord[],
    sourceDetails: ReadRecordDetail[][],
    sourceSessions: ReadRecordSession[][],
  ): void {
    const allDetails: ReadRecordDetail[] = [];
    targetDetails.forEach((detail: ReadRecordDetail) => allDetails.push(detail));
    sourceDetails.forEach((list: ReadRecordDetail[]) => list.forEach((detail: ReadRecordDetail) => allDetails.push(detail)));
    const originalSessions: ReadRecordSession[] = [];
    targetSessions.forEach((session: ReadRecordSession) => originalSessions.push(session));
    sourceSessions.forEach((list: ReadRecordSession[]) => list.forEach((session: ReadRecordSession) => originalSessions.push(session)));

    const sessionsByRecord: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    originalSessions.forEach((session: ReadRecordSession) => {
      const key: string = tripleKey(session.deviceId, session.bookName, session.bookAuthor);
      const list: ReadRecordSession[] | undefined = sessionsByRecord.get(key);
      if (list === undefined) sessionsByRecord.set(key, [session]);
      else list.push(session);
    });
    const durationsByRecord: Map<string, Map<string, number>> = new Map<string, Map<string, number>>();
    const wordsByRecord: Map<string, Map<string, number>> = new Map<string, Map<string, number>>();
    sessionsByRecord.forEach((list: ReadRecordSession[], key: string) => {
      durationsByRecord.set(key, this.durationByDateOfSessions(list));
      wordsByRecord.set(key, this.wordsByStartDate(list));
    });
    const normalizedSessions: ReadRecordSession[] = [];
    const fingerprints: string[] = [];
    originalSessions.forEach((session: ReadRecordSession) => {
      const normalized: ReadRecordSession = copySession(session.id, target.deviceId, target.bookName, target.bookAuthor,
        session.bookUrl, session.startTime, session.endTime, session.words);
      const fingerprint: string = target.bookName + "|" + target.bookAuthor + "|" +
        String(session.startTime) + "|" + String(session.endTime) + "|" + String(session.words);
      if (fingerprints.indexOf(fingerprint) < 0) {
        fingerprints.push(fingerprint);
        normalizedSessions.push(normalized);
      }
    });
    const sessionsByDate: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
    normalizedSessions.forEach((session: ReadRecordSession) => {
      this.durationByDateOfSession(session).forEach((duration: number, date: string) => {
        const list: ReadRecordSession[] | undefined = sessionsByDate.get(date);
        if (list === undefined) sessionsByDate.set(date, [session]);
        else list.push(session);
      });
    });
    const detailsByDate: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
    allDetails.forEach((detail: ReadRecordDetail) => {
      const list: ReadRecordDetail[] | undefined = detailsByDate.get(detail.date);
      if (list === undefined) detailsByDate.set(detail.date, [detail]);
      else list.push(detail);
    });

    this.dao.deleteDetailsByBook(target.deviceId, target.bookName, target.bookAuthor);
    sources.forEach((source: ReadRecord) => {
      this.dao.deleteDetailsByBook(source.deviceId, source.bookName, source.bookAuthor);
    });

    const dates: string[] = [];
    sessionsByDate.forEach((list: ReadRecordSession[], date: string) => {
      if (dates.indexOf(date) < 0) dates.push(date);
    });
    detailsByDate.forEach((list: ReadRecordDetail[], date: string) => {
      if (dates.indexOf(date) < 0) dates.push(date);
    });
    dates.forEach((date: string) => {
      const sessions: ReadRecordSession[] = sessionsByDate.get(date) ?? [];
      const details: ReadRecordDetail[] = detailsByDate.get(date) ?? [];
      let legacyTime: number = 0;
      details.forEach((detail: ReadRecordDetail) => {
        const durations: Map<string, number> | undefined = durationsByRecord.get(
          tripleKey(detail.deviceId, detail.bookName, detail.bookAuthor));
        const value: number = durations === undefined ? 0 : (durations.get(date) ?? 0);
        legacyTime = legacyTime + ReadRecordTimeTotals.legacy(detail.readTime, value);
      });
      let legacyWords: number = 0;
      details.forEach((detail: ReadRecordDetail) => {
        const words: Map<string, number> | undefined = wordsByRecord.get(
          tripleKey(detail.deviceId, detail.bookName, detail.bookAuthor));
        const value: number = words === undefined ? 0 : (words.get(date) ?? 0);
        legacyWords = legacyWords + Math.max(detail.readWords - value, 0);
      });
      let sessionTime: number = 0;
      sessions.forEach((session: ReadRecordSession) => {
        sessionTime = sessionTime + (this.durationByDateOfSession(session).get(date) ?? 0);
      });
      let sessionWords: number = 0;
      sessions.forEach((session: ReadRecordSession) => {
        if (toDateString(session.startTime) === date) sessionWords = sessionWords + session.words;
      });
      if (sessionTime + legacyTime > 0 || sessionWords + legacyWords > 0) {
        let firstReadTime: number = 0;
        let firstFound: boolean = false;
        details.forEach((detail: ReadRecordDetail) => {
          if (detail.firstReadTime > 0 && (!firstFound || detail.firstReadTime < firstReadTime)) {
            firstReadTime = detail.firstReadTime;
            firstFound = true;
          }
        });
        sessions.forEach((session: ReadRecordSession) => {
          if (session.startTime > 0 && (!firstFound || session.startTime < firstReadTime)) {
            firstReadTime = session.startTime;
            firstFound = true;
          }
        });
        let lastReadTime: number = 0;
        details.forEach((detail: ReadRecordDetail) => {
          if (detail.lastReadTime > lastReadTime) lastReadTime = detail.lastReadTime;
        });
        sessions.forEach((session: ReadRecordSession) => {
          if (session.endTime > lastReadTime) lastReadTime = session.endTime;
        });
        this.dao.insertDetail(readRecordDetail(
          target.deviceId, target.bookName, target.bookAuthor, date,
          sessionTime + legacyTime, sessionWords + legacyWords, firstFound ? firstReadTime : 0, lastReadTime,
        ));
      }
    });
  }

  private updateReadRecordTotal(deviceId: string, bookName: string, bookAuthor: string, legacyReadTime: number): void {
    const allRemainingSessions: ReadRecordSession[] = this.dao.getSessionsByBook(deviceId, bookName, bookAuthor);
    const existingRecord: ReadRecord | null = this.dao.getReadRecord(deviceId, bookName, bookAuthor);
    const sessionTime: number = ReadRecordRepository.sumSessionTime(allRemainingSessions);
    if (allRemainingSessions.length === 0 && legacyReadTime <= 0) {
      if (existingRecord !== null) this.dao.deleteReadRecord(existingRecord);
      return;
    }
    const totalTime: number = ReadRecordTimeTotals.total(sessionTime, legacyReadTime);
    let lastRead: number = 0;
    if (allRemainingSessions.length > 0) {
      lastRead = allRemainingSessions[0].endTime;
      allRemainingSessions.forEach((session: ReadRecordSession) => {
        if (session.endTime > lastRead) lastRead = session.endTime;
      });
    } else {
      lastRead = existingRecord === null ? 0 : existingRecord.lastRead;
    }
    if (existingRecord === null) {
      this.dao.insert(readRecord(deviceId, bookName, bookAuthor, totalTime, lastRead));
    } else {
      this.dao.update(readRecord(existingRecord.deviceId, existingRecord.bookName, existingRecord.bookAuthor, totalTime, lastRead));
    }
  }

  private durationByDateOfSession(session: ReadRecordSession): Map<string, number> {
    const result: Map<string, number> = new Map<string, number>();
    if (session.endTime <= session.startTime) return result;
    let cursor: number = session.startTime;
    while (cursor < session.endTime) {
      const date: string = toDateString(cursor);
      const nextMidnight: number = dayStartMillis(cursor) + DAY_MS;
      const segmentEnd: number = Math.min(session.endTime, nextMidnight);
      result.set(date, (result.get(date) ?? 0) + (segmentEnd - cursor));
      cursor = segmentEnd;
    }
    return result;
  }

  private durationByDateOfSessions(sessions: ReadRecordSession[]): Map<string, number> {
    const result: Map<string, number> = new Map<string, number>();
    sessions.forEach((session: ReadRecordSession) => {
      this.durationByDateOfSession(session).forEach((duration: number, date: string) => {
        result.set(date, (result.get(date) ?? 0) + duration);
      });
    });
    return result;
  }

  private wordsByStartDate(sessions: ReadRecordSession[]): Map<string, number> {
    const result: Map<string, number> = new Map<string, number>();
    sessions.forEach((session: ReadRecordSession) => {
      const date: string = toDateString(session.startTime);
      result.set(date, (result.get(date) ?? 0) + session.words);
    });
    return result;
  }

  private boundsOnDate(session: ReadRecordSession, date: string): number[] | null {
    const dayStart: number = dayStartMillis(parseDateMillis(date));
    const dayEnd: number = dayStart + DAY_MS;
    const segmentStart: number = Math.max(session.startTime, dayStart);
    const segmentEnd: number = Math.min(session.endTime, dayEnd);
    return segmentStart < segmentEnd ? [segmentStart, segmentEnd] : null;
  }

  private static minPositive(left: number, right: number): number {
    if (left <= 0) return right;
    if (right <= 0) return left;
    return Math.min(left, right);
  }

  private static sumSessionTime(sessions: ReadRecordSession[]): number {
    let total: number = 0;
    sessions.forEach((session: ReadRecordSession) => {
      total = total + (session.endTime - session.startTime);
    });
    return total;
  }

  private static maxByLastRead(records: ReadRecord[]): ReadRecord | null {
    let best: ReadRecord | null = null;
    records.forEach((record: ReadRecord) => {
      if (best === null || record.lastRead > best.lastRead) best = record;
    });
    return best;
  }
}

/** "2026-11-27" -> 当天 00:00 UTC 的毫秒值（上游 LocalDate.parse(date).atStartOfDay(zone)）。 */
export function parseDateMillis(date: string): number {
  const year: number = Number(date.substring(0, 4));
  const month: number = Number(date.substring(5, 7));
  const day: number = Number(date.substring(8, 10));
  // days_from_civil
  const y: number = month <= 2 ? year - 1 : year;
  const era: number = Math.floor(y / 400);
  const yoe: number = y - era * 400;
  const mp: number = month + (month > 2 ? -3 : 9);
  const doy: number = Math.floor((153 * mp + 2) / 5) + day - 1;
  const doe: number = yoe * 365 + Math.floor(yoe / 4) - Math.floor(yoe / 100) + doy;
  const days: number = era * 146097 + doe - 719468;
  return days * DAY_MS;
}
