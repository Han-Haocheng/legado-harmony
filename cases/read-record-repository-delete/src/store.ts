// read-record-repository-delete 的 TS 转写：上游 ReadRecordRepository.kt 的 delete 方法族
// （deleteDetail / deleteSession / rebuildDetailsAfterSessionMutation / updateReadRecordTotal + 日期工具）
// 与 save 切片同属一份 990 行真文件的方法族子集；共享块（toDateString / durationByDate / wordsByStartDate /
// boundsOnDate / updateReadRecordTotal）在这里按删除路径重新转写，完成度按本条 README 的驱动面计。
//
// 语义边界（与 README「证据边界」一致）：
//  - 时区：Kotlin 侧 harness 把默认时区钉成 UTC，TS 侧用「epoch 毫秒 -> UTC 日期」的纯算术（civil_from_days），
//    不依赖 Date/locale；上游 deleteSessionsByBookAndDate 的 STRFTIME('localtime') 在 UTC 下与 toDateString 等价。
//  - 事务：上游 suspend withTransaction -> TS 同步 withTransaction（快照/回滚语义逐行对应）。

const DAY_MS = 86400000;
/** 上游 ReadRecordSession.kt：CONTINUOUS_READ_SESSION_GAP_MILLIS = 20 * 60 * 1000 */
export const CONTINUOUS_READ_SESSION_GAP_MILLIS = 1200000;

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

function dayStartMillis(epochMillis: number): number {
  return Math.floor(epochMillis / DAY_MS) * DAY_MS;
}

/** "2026-11-27" -> 当天 00:00 UTC 的毫秒值（上游 LocalDate.parse(date).atStartOfDay(zone)）。 */
export function parseDateMillis(date: string): number {
  const year: number = Number(date.substring(0, 4));
  const month: number = Number(date.substring(5, 7));
  const day: number = Number(date.substring(8, 10));
  const y: number = month <= 2 ? year - 1 : year;
  const era: number = Math.floor(y / 400);
  const yoe: number = y - era * 400;
  const mp: number = month + (month > 2 ? -3 : 9);
  const doy: number = Math.floor((153 * mp + 2) / 5) + day - 1;
  const doe: number = yoe * 365 + Math.floor(yoe / 4) - Math.floor(yoe / 100) + doy;
  const days: number = era * 146097 + doe - 719468;
  return days * DAY_MS;
}

// ---------------------------------------------------------------- 实体（上游 data/entities/readRecord 的镜像）

export interface ReadRecord {
  deviceId: string;
  bookName: string;
  bookAuthor: string;
  readTime: number;
  lastRead: number;
}

export function readRecord(deviceId: string, bookName: string, bookAuthor: string, readTime: number, lastRead: number): ReadRecord {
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
  deviceId: string, bookName: string, bookAuthor: string, date: string,
  readTime: number, readWords: number, firstReadTime: number, lastReadTime: number,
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
  id: number, deviceId: string, bookName: string, bookAuthor: string, bookUrl: string,
  startTime: number, endTime: number, words: number,
): ReadRecordSession {
  return {
    id: id, deviceId: deviceId, bookName: bookName, bookAuthor: bookAuthor, bookUrl: bookUrl,
    startTime: startTime, endTime: endTime, words: words,
  };
}

export class ReadRecordTimeTotals {
  static legacy(readTime: number, sessionTime: number): number {
    return Math.max(readTime - sessionTime, 0);
  }

  static total(sessionTime: number, legacyReadTime: number): number {
    return sessionTime + Math.max(legacyReadTime, 0);
  }
}

// ---------------------------------------------------------------- 边界替身：内存表 / AppDatabase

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

/** AppDatabase 替身：withTransaction = 进入时全表快照、抛异常逐表恢复（对应 Room runInTransaction）。 */
export class AppDatabase {
  private readonly tables: TransactionalTable[] = [];
  private transactionCount: number = 0;
  private rollbackCount: number = 0;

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

  withTransaction<T>(block: () => T): T {
    this.transactionCount = this.transactionCount + 1;
    const snapshots: Map<TransactionalTable, Map<string, object>> = new Map<TransactionalTable, Map<string, object>>();
    this.tables.forEach((table: TransactionalTable) => {
      snapshots.set(table, table.snapshotRows());
    });
    try {
      return block();
    } catch (error) {
      this.rollbackCount = this.rollbackCount + 1;
      snapshots.forEach((rows: Map<string, object>, table: TransactionalTable) => {
        table.restoreRows(rows);
      });
      throw error;
    }
  }
}

// ---------------------------------------------------------------- readRecord DAO 替身（14 个点名成员）

function joinKey(parts: string[]): string {
  return parts.join("|");
}

export class ReadRecordDaoStub {
  private readonly recordTable: MemoryTable<ReadRecord>;
  private readonly detailTable: MemoryTable<ReadRecordDetail>;
  private readonly sessionTable: MemoryTable<ReadRecordSession>;
  failOnInsertDetail: boolean = false;
  private lastSessionId: number = 0;

  constructor(database: AppDatabase) {
    this.recordTable = database.table<ReadRecord>((row: ReadRecord) => joinKey([row.deviceId, row.bookName, row.bookAuthor]));
    this.detailTable = database.table<ReadRecordDetail>((row: ReadRecordDetail) => joinKey([row.deviceId, row.bookName, row.bookAuthor, row.date]));
    this.sessionTable = database.table<ReadRecordSession>((row: ReadRecordSession) => String(row.id));
  }

  get allDetail(): ReadRecordDetail[] {
    return this.detailTable.all();
  }

  get allSession(): ReadRecordSession[] {
    return this.sessionTable.all();
  }

  getReadRecord(deviceId: string, bookName: string, bookAuthor: string): ReadRecord | null {
    return this.recordTable.findOne((row: ReadRecord) => row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor);
  }

  getReadRecordsByName(bookName: string, bookAuthor: string): ReadRecord[] {
    return this.recordTable.find((row: ReadRecord) => row.bookName === bookName && row.bookAuthor === bookAuthor);
  }

  getSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): ReadRecordSession[] {
    return this.sessionTable.find((row: ReadRecordSession) =>
      row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor);
  }

  getDetailsByBook(deviceId: string, bookName: string, bookAuthor: string): ReadRecordDetail[] {
    return this.detailTable.find((row: ReadRecordDetail) =>
      row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor);
  }

  deleteDetailByNameAndDate(bookName: string, bookAuthor: string, date: string): void {
    this.detailTable.deleteWhere((row: ReadRecordDetail) =>
      row.bookName === bookName && row.bookAuthor === bookAuthor && row.date === date);
  }

  deleteSessionsByBookAndDate(deviceId: string, bookName: string, bookAuthor: string, date: string): void {
    this.sessionTable.deleteWhere((row: ReadRecordSession) =>
      row.deviceId === deviceId && row.bookName === bookName && row.bookAuthor === bookAuthor &&
        toDateString(row.startTime) === date);
  }

  insertDetail(detail: ReadRecordDetail): void {
    if (this.failOnInsertDetail) throw new Error("stub: insertDetail failed");
    this.detailTable.upsert(detail);
  }

  insert(record: ReadRecord): void {
    this.recordTable.upsert(record);
  }

  update(record: ReadRecord): void {
    this.recordTable.upsert(record);
  }

  deleteReadRecord(record: ReadRecord): void {
    this.recordTable.deleteWhere((row: ReadRecord) =>
      row.deviceId === record.deviceId && row.bookName === record.bookName && row.bookAuthor === record.bookAuthor);
  }

  deleteDetail(detail: ReadRecordDetail): void {
    this.detailTable.deleteWhere((row: ReadRecordDetail) =>
      row.deviceId === detail.deviceId && row.bookName === detail.bookName &&
        row.bookAuthor === detail.bookAuthor && row.date === detail.date);
  }

  deleteSession(session: ReadRecordSession): void {
    this.sessionTable.deleteWhere((row: ReadRecordSession) => row.id === session.id);
  }

  /** 只给 replay 造种子用：按插入序分配自增 id（模拟 Room autoGenerate）。 */
  seedSession(session: ReadRecordSession): ReadRecordSession {
    let id: number = session.id;
    if (session.id > 0) {
      if (session.id > this.lastSessionId) this.lastSessionId = session.id;
    } else {
      this.lastSessionId = this.lastSessionId + 1;
      id = this.lastSessionId;
    }
    const stored: ReadRecordSession = readRecordSession(id, session.deviceId, session.bookName, session.bookAuthor,
      session.bookUrl, session.startTime, session.endTime, session.words);
    this.sessionTable.upsert(stored);
    return stored;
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

// ---------------------------------------------------------------- ReadRecordRepository.delete 方法族

/**
 * 上游 ReadRecordRepository 的 delete 方法族镜像。方法名、调用顺序、分支与上游一一对应；
 * 差异只有「suspend -> 同步」与「Map/List 的构造方式」。
 */
export class ReadRecordRepository {
  private readonly dao: ReadRecordDaoStub;
  private readonly database: AppDatabase;

  constructor(dao: ReadRecordDaoStub, database: AppDatabase) {
    this.dao = dao;
    this.database = database;
  }

  deleteDetail(detail: ReadRecordDetail): boolean {
    return this.database.withTransaction((): boolean => {
      const existed: boolean = this.dao.allDetail.some((row: ReadRecordDetail) =>
        row.bookName === detail.bookName && row.bookAuthor === detail.bookAuthor && row.date === detail.date);
      const affectedDevices: string[] = [];
      this.dao.allSession.forEach((session: ReadRecordSession) => {
        if (session.bookName === detail.bookName && session.bookAuthor === detail.bookAuthor &&
          toDateString(session.startTime) === detail.date && affectedDevices.indexOf(session.deviceId) < 0) {
          affectedDevices.push(session.deviceId);
        }
      });
      this.dao.getReadRecordsByName(detail.bookName, detail.bookAuthor).forEach((record: ReadRecord) => {
        if (affectedDevices.indexOf(record.deviceId) < 0) affectedDevices.push(record.deviceId);
      });
      const legacyReadTimes: Map<string, number> = new Map<string, number>();
      affectedDevices.forEach((deviceId: string) => {
        const record: ReadRecord | null = this.dao.getReadRecord(deviceId, detail.bookName, detail.bookAuthor);
        const sessionTime: number = this.sumSessionTime(this.dao.getSessionsByBook(deviceId, detail.bookName, detail.bookAuthor));
        legacyReadTimes.set(deviceId, Math.max((record === null ? 0 : record.readTime) - sessionTime, 0));
      });
      this.dao.deleteDetailByNameAndDate(detail.bookName, detail.bookAuthor, detail.date);
      affectedDevices.forEach((deviceId: string) => {
        this.dao.deleteSessionsByBookAndDate(deviceId, detail.bookName, detail.bookAuthor, detail.date);
        this.updateReadRecordTotal(deviceId, detail.bookName, detail.bookAuthor, legacyReadTimes.get(deviceId) ?? 0);
      });
      return existed;
    });
  }

  deleteSession(requestedSession: ReadRecordSession): boolean {
    return this.database.withTransaction((): boolean => {
      let session: ReadRecordSession | null = null;
      if (requestedSession.id > 0) {
        const all: ReadRecordSession[] = this.dao.allSession;
        for (let i = 0; i < all.length; i++) {
          if (all[i].id === requestedSession.id) {
            session = all[i];
            break;
          }
        }
      } else {
        session = this.dao.allSession.find((row: ReadRecordSession) =>
          row.bookName === requestedSession.bookName && row.bookAuthor === requestedSession.bookAuthor &&
            row.startTime === requestedSession.startTime && row.endTime === requestedSession.endTime &&
            row.words === requestedSession.words) ?? null;
      }
      if (session === null) return false;
      const found: ReadRecordSession = session;
      const scoped: ReadRecordSession[] = this.dao.allSession.filter((row: ReadRecordSession) =>
        row.bookName === found.bookName && row.bookAuthor === found.bookAuthor &&
          toDateString(row.startTime) === toDateString(found.startTime)).sort((left: ReadRecordSession, right: ReadRecordSession) => left.startTime - right.startTime);
      const groups: ReadRecordSession[][] = [];
      scoped.forEach((row: ReadRecordSession) => {
        const lastGroup: ReadRecordSession[] | null = groups.length === 0 ? null : groups[groups.length - 1];
        const previous: ReadRecordSession | null = lastGroup === null ? null : lastGroup[lastGroup.length - 1];
        if (previous !== null && row.startTime - previous.endTime <= CONTINUOUS_READ_SESSION_GAP_MILLIS) {
          lastGroup?.push(row);
        } else {
          groups.push([row]);
        }
      });
      let sessionGroup: ReadRecordSession[] = [];
      for (let i = 0; i < groups.length; i++) {
        if (groups[i].some((row: ReadRecordSession) => row.id === found.id)) {
          sessionGroup = groups[i];
          break;
        }
      }
      if (sessionGroup.length === 0) {
        for (let i = 0; i < groups.length; i++) {
          if (groups[i].some((row: ReadRecordSession) =>
            row.startTime === found.startTime && row.endTime === found.endTime && row.words === found.words)) {
            sessionGroup = groups[i];
            break;
          }
        }
      }
      const affectedDevices: string[] = [];
      sessionGroup.forEach((row: ReadRecordSession) => {
        if (affectedDevices.indexOf(row.deviceId) < 0) affectedDevices.push(row.deviceId);
      });
      const legacyReadTimes: Map<string, number> = new Map<string, number>();
      affectedDevices.forEach((deviceId: string) => {
        const record: ReadRecord | null = this.dao.getReadRecord(deviceId, found.bookName, found.bookAuthor);
        const sessionTime: number = this.sumSessionTime(this.dao.getSessionsByBook(deviceId, found.bookName, found.bookAuthor));
        legacyReadTimes.set(deviceId, Math.max((record === null ? 0 : record.readTime) - sessionTime, 0));
      });
      const detailsBeforeDelete: Map<string, ReadRecordDetail[]> = new Map<string, ReadRecordDetail[]>();
      const sessionsBeforeDelete: Map<string, ReadRecordSession[]> = new Map<string, ReadRecordSession[]>();
      affectedDevices.forEach((deviceId: string) => {
        detailsBeforeDelete.set(deviceId, this.dao.getDetailsByBook(deviceId, found.bookName, found.bookAuthor));
        sessionsBeforeDelete.set(deviceId, this.dao.getSessionsByBook(deviceId, found.bookName, found.bookAuthor));
      });
      sessionGroup.forEach((row: ReadRecordSession) => {
        this.dao.deleteSession(row);
      });
      affectedDevices.forEach((deviceId: string) => {
        this.rebuildDetailsAfterSessionMutation(
          deviceId, found.bookName, found.bookAuthor,
          sessionsBeforeDelete.get(deviceId) ?? [], detailsBeforeDelete.get(deviceId) ?? [],
        );
        this.updateReadRecordTotal(deviceId, found.bookName, found.bookAuthor, legacyReadTimes.get(deviceId) ?? 0);
      });
      return sessionGroup.length > 0;
    });
  }

  private rebuildDetailsAfterSessionMutation(
    deviceId: string, bookName: string, bookAuthor: string,
    oldSessions: ReadRecordSession[], oldDetails: ReadRecordDetail[],
  ): void {
    const newSessions: ReadRecordSession[] = this.dao.getSessionsByBook(deviceId, bookName, bookAuthor);
    const oldDurations: Map<string, number> = this.durationByDateOfSessions(oldSessions);
    const newDurations: Map<string, number> = this.durationByDateOfSessions(newSessions);
    const oldWords: Map<string, number> = this.wordsByStartDate(oldSessions);
    const newWords: Map<string, number> = this.wordsByStartDate(newSessions);
    const detailsByDate: Map<string, ReadRecordDetail> = new Map<string, ReadRecordDetail>();
    oldDetails.forEach((detail: ReadRecordDetail) => {
      detailsByDate.set(detail.date, detail);
    });
    const dates: string[] = [];
    oldDurations.forEach((value: number, date: string) => {
      if (dates.indexOf(date) < 0) dates.push(date);
    });
    newDurations.forEach((value: number, date: string) => {
      if (dates.indexOf(date) < 0) dates.push(date);
    });
    oldDetails.forEach((detail: ReadRecordDetail) => {
      if (dates.indexOf(detail.date) < 0) dates.push(detail.date);
    });
    dates.forEach((date: string) => {
      const oldDetail: ReadRecordDetail | null = detailsByDate.get(date) ?? null;
      const legacyTime: number = Math.max((oldDetail === null ? 0 : oldDetail.readTime) - (oldDurations.get(date) ?? 0), 0);
      const legacyWords: number = Math.max((oldDetail === null ? 0 : oldDetail.readWords) - (oldWords.get(date) ?? 0), 0);
      const readTime: number = legacyTime + (newDurations.get(date) ?? 0);
      const readWords: number = legacyWords + (newWords.get(date) ?? 0);
      if (readTime <= 0 && readWords <= 0) {
        if (oldDetail !== null) this.dao.deleteDetail(oldDetail);
        return;
      }
      let firstReadTime: number | null = null;
      let lastReadTime: number | null = null;
      newSessions.forEach((session: ReadRecordSession) => {
        const bounds: number[] | null = this.boundsOnDate(session, date);
        if (bounds === null) return;
        if (firstReadTime === null || bounds[0] < firstReadTime) firstReadTime = bounds[0];
        if (lastReadTime === null || bounds[1] > lastReadTime) lastReadTime = bounds[1];
      });
      const resolvedFirst: number = firstReadTime === null ? (oldDetail === null ? 0 : oldDetail.firstReadTime) : firstReadTime;
      const resolvedLast: number = lastReadTime === null ? (oldDetail === null ? 0 : oldDetail.lastReadTime) : lastReadTime;
      this.dao.insertDetail(readRecordDetail(deviceId, bookName, bookAuthor, date, readTime, readWords, resolvedFirst, resolvedLast));
    });
  }

  private updateReadRecordTotal(deviceId: string, bookName: string, bookAuthor: string, legacyReadTime: number): void {
    const allRemainingSessions: ReadRecordSession[] = this.dao.getSessionsByBook(deviceId, bookName, bookAuthor);
    const existingRecord: ReadRecord | null = this.dao.getReadRecord(deviceId, bookName, bookAuthor);
    const sessionTime: number = this.sumSessionTime(allRemainingSessions);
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

  private sumSessionTime(sessions: ReadRecordSession[]): number {
    let total: number = 0;
    sessions.forEach((session: ReadRecordSession) => {
      total = total + (session.endTime - session.startTime);
    });
    return total;
  }
}
