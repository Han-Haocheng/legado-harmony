// readRecord DAO 替身的 TS 镜像（defaults 口径：语义由上游 SQL 定义，见 README 三列表）。
// 边界：MemoryTable / StubRoomDatabase 与 cases/_shared-stubs/room/Runtime.kt 同构（保序 Map + 快照回滚）。

export interface StubTable {
  snapshotRows(): Map<string, string>;
  restoreRows(rows: Map<string, string>): void;
}

export class MemoryTable<T extends object> implements StubTable {
  private rows: Map<string, T> = new Map<string, T>();
  private idOf: (row: T) => string;

  constructor(idOf: (row: T) => string) {
    this.idOf = idOf;
  }

  insert(row: T): void {
    this.rows.set(this.idOf(row), row);
  }

  upsert(row: T): void {
    this.rows.set(this.idOf(row), row);
  }

  insertAll(values: T[]): void {
    for (const value of values) {
      this.rows.set(this.idOf(value), value);
    }
  }

  deleteById(id: string): void {
    this.rows.delete(id);
  }

  deleteWhere(predicate: (row: T) => boolean): void {
    const keep: Map<string, T> = new Map<string, T>();
    this.rows.forEach((row: T, key: string) => {
      if (!predicate(row)) {
        keep.set(key, row);
      }
    });
    this.rows = keep;
  }

  all(): T[] {
    const out: T[] = [];
    this.rows.forEach((row: T) => {
      out.push(row);
    });
    return out;
  }

  size(): number {
    return this.rows.size;
  }

  find(predicate: (row: T) => boolean): T[] {
    const out: T[] = [];
    this.rows.forEach((row: T) => {
      if (predicate(row)) {
        out.push(row);
      }
    });
    return out;
  }

  /** 快照用「序列化行」表示，避免 ArkTS 侧 any/unknown；回滚时按行重建 */
  snapshotRows(): Map<string, string> {
    const out: Map<string, string> = new Map<string, string>();
    this.rows.forEach((row: T, key: string) => {
      out.set(key, JSON.stringify(row));
    });
    return out;
  }

  restoreRows(rows: Map<string, string>): void {
    this.rows = new Map<string, T>();
    rows.forEach((text: string, key: string) => {
      this.rows.set(key, JSON.parse(text) as T);
    });
  }
}

export class StubRoomDatabase {
  transactions: number = 0;
  rollbacks: number = 0;
  private tables: StubTable[] = [];

  table<T extends object>(idOf: (row: T) => string): MemoryTable<T> {
    const created: MemoryTable<T> = new MemoryTable<T>(idOf);
    this.tables.push(created);
    return created;
  }

  runInTransaction<R>(block: () => R): R {
    this.transactions = this.transactions + 1;
    const snapshots: Map<StubTable, Map<string, string>> = new Map<StubTable, Map<string, string>>();
    for (const table of this.tables) {
      snapshots.set(table, table.snapshotRows());
    }
    try {
      return block();
    } catch (error) {
      this.rollbacks = this.rollbacks + 1;
      snapshots.forEach((rows: Map<string, string>, table: StubTable) => {
        table.restoreRows(rows);
      });
      throw error;
    }
  }
}

export class ReadRecordSession {
  id: number = 0;
  deviceId: string = "";
  bookName: string = "";
  bookAuthor: string = "";
  bookUrl: string = "";
  startTime: number = 0;
  endTime: number = 0;
  words: number = 0;

  constructor(id: number, deviceId: string, bookName: string, bookAuthor: string, bookUrl: string,
    startTime: number, endTime: number, words: number) {
    this.id = id;
    this.deviceId = deviceId;
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.bookUrl = bookUrl;
    this.startTime = startTime;
    this.endTime = endTime;
    this.words = words;
  }
}

export class ReadRecordDetail {
  deviceId: string = "";
  bookName: string = "";
  bookAuthor: string = "";
  date: string = "";
  readTime: number = 0;
  readWords: number = 0;
  firstReadTime: number = 0;
  lastReadTime: number = 0;

  constructor(deviceId: string, bookName: string, bookAuthor: string, date: string, readTime: number, readWords: number) {
    this.deviceId = deviceId;
    this.bookName = bookName;
    this.bookAuthor = bookAuthor;
    this.date = date;
    this.readTime = readTime;
    this.readWords = readWords;
  }
}

const SEP: string = String.fromCharCode(1);

export class ReadRecordDaoStub {
  private db: StubRoomDatabase;
  readonly sessionTable: MemoryTable<ReadRecordSession>;
  readonly detailTable: MemoryTable<ReadRecordDetail>;

  constructor(db: StubRoomDatabase) {
    this.db = db;
    this.sessionTable = db.table<ReadRecordSession>((row: ReadRecordSession) => String(row.id));
    this.detailTable = db.table<ReadRecordDetail>((row: ReadRecordDetail) => this.detailId(row));
  }

  getSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): ReadRecordSession[] {
    return this.sessionTable.find((session: ReadRecordSession) =>
      session.deviceId === deviceId && session.bookName === bookName && session.bookAuthor === bookAuthor);
  }

  insertDetail(detail: ReadRecordDetail): void {
    this.detailTable.upsert(detail);
  }

  deleteDuplicateSessionsByBook(deviceId: string, bookName: string, bookAuthor: string): void {
    const inScope: ReadRecordSession[] = this.getSessionsByBook(deviceId, bookName, bookAuthor);
    const minIdByGroup: Map<string, number> = new Map<string, number>();
    for (const session of inScope) {
      const groupKey: string = this.groupKeyOf(session);
      const current: number | undefined = minIdByGroup.get(groupKey);
      if (current === undefined || session.id < current) {
        minIdByGroup.set(groupKey, session.id);
      }
    }
    const keepIds: number[] = [];
    minIdByGroup.forEach((id: number) => {
      keepIds.push(id);
    });
    this.sessionTable.deleteWhere((session: ReadRecordSession) =>
      session.deviceId === deviceId && session.bookName === bookName && session.bookAuthor === bookAuthor &&
      keepIds.indexOf(session.id) < 0);
  }

  withTransaction<T>(block: () => T): T {
    return this.db.runInTransaction(block);
  }

  detailId(detail: ReadRecordDetail): string {
    return detail.deviceId + SEP + detail.bookName + SEP + detail.bookAuthor + SEP + detail.date;
  }

  groupKeyOf(session: ReadRecordSession): string {
    return [session.bookName, session.bookAuthor, session.bookUrl, String(session.startTime),
      String(session.endTime), String(session.words)].join(SEP);
  }

  sessionDump(): string {
    return this.sessionTable.all().map((session: ReadRecordSession) => [String(session.id), session.deviceId,
      session.bookName, session.bookAuthor, session.bookUrl, String(session.startTime), String(session.endTime),
      String(session.words)].join(",")).join(";");
  }

  detailDump(): string {
    return this.detailTable.all().map((detail: ReadRecordDetail) => [detail.deviceId, detail.bookName,
      detail.bookAuthor, detail.date, String(detail.readTime), String(detail.readWords),
      String(detail.firstReadTime), String(detail.lastReadTime)].join(",")).join(";");
  }
}
