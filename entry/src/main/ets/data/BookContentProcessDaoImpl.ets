import { relationalStore } from '@kit.ArkData';
import { BookContentProcess } from './entities/BookContentProcess';
import { BookContentProcessDao } from './dao/BookContentProcessDao';

/**
 * BookContentProcessDao 的 RDB 实现 —— 上游 data/dao/BookContentProcessDao.kt 的 8 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class BookContentProcessDaoImpl implements BookContentProcessDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getById(id: string): Promise<BookContentProcess | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_content_processes where id = ?", [id]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookContentProcessDaoImpl.read("BookContentProcess", rs) as BookContentProcess;
    } finally {
      rs.close();
    }
  }

  async getForChapter(bookUrl: string, chapterIndex: number): Promise<BookContentProcess[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_content_processes where bookUrl = ? and (? is null or chapterIndex is null or chapterIndex = ?) and status != ${BookContentProcess.STATUS_DELETED} order by sortOrder, createdAt", [bookUrl, chapterIndex]);
    try {
      const list: BookContentProcess[] = [];
      while (rs.goToNextRow()) {
        list.push(BookContentProcessDaoImpl.read("BookContentProcess", rs) as BookContentProcess);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async getForChapterSync(bookUrl: string, chapterIndex: number): Promise<BookContentProcess[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_content_processes where bookUrl = ? and (? is null or chapterIndex is null or chapterIndex = ?) and status != ${BookContentProcess.STATUS_DELETED} order by sortOrder, createdAt", [bookUrl, chapterIndex]);
    try {
      const list: BookContentProcess[] = [];
      while (rs.goToNextRow()) {
        list.push(BookContentProcessDaoImpl.read("BookContentProcess", rs) as BookContentProcess);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async flowForChapter(bookUrl: string, chapterIndex: number): Promise<BookContentProcess[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from book_content_processes where bookUrl = ? and (? is null or chapterIndex is null or chapterIndex = ?) and status != ${BookContentProcess.STATUS_DELETED} order by sortOrder, createdAt", [bookUrl, chapterIndex]);
    try {
      const list: BookContentProcess[] = [];
      while (rs.goToNextRow()) {
        list.push(BookContentProcessDaoImpl.read("BookContentProcess", rs) as BookContentProcess);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async maxOrder(bookUrl: string): Promise<number> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select coalesce(max(sortOrder), 0) from book_content_processes where bookUrl = ?", [bookUrl]);
    try {
      if (!rs.goToNextRow()) {
        return 0;
      }
      return rs.getLong(0);
    } finally {
      rs.close();
    }
  }

  async upsert(process: BookContentProcess): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO book_content_processes(id, bookUrl, chapterIndex, kind, stage, target, anchorJson, actionJson, styleJson, source, aiArtifactId, sourceContentHash, enabled, sortOrder, status, schemaVersion, createdAt, updatedAt) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)", BookContentProcessDaoImpl.values(process));
  }

  async setEnabled(id: string, enabled: boolean, updatedAt: number): Promise<void> {
    await this.store.executeSql("update book_content_processes set enabled = ?, updatedAt = ? where id = ?", [enabled, updatedAt, id]);
  }

  async markDeleted(id: string, updatedAt: number): Promise<void> {
    await this.store.executeSql("update book_content_processes set status = ${BookContentProcess.STATUS_DELETED}, updatedAt = ? where id = ?", [updatedAt, id]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): BookContentProcess {
  const m: BookContentProcess = new BookContentProcess();
  const i0: number = BookContentProcessDaoImpl.idx(rs, "id");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.id = rs.getString(i0);
  }
  const i1: number = BookContentProcessDaoImpl.idx(rs, "bookUrl");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.bookUrl = rs.getString(i1);
  }
  const i2: number = BookContentProcessDaoImpl.idx(rs, "chapterIndex");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.chapterIndex = rs.getLong(i2);
  }
  const i3: number = BookContentProcessDaoImpl.idx(rs, "kind");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.kind = rs.getString(i3);
  }
  const i4: number = BookContentProcessDaoImpl.idx(rs, "stage");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.stage = rs.getString(i4);
  }
  const i5: number = BookContentProcessDaoImpl.idx(rs, "target");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.target = rs.getString(i5);
  }
  const i6: number = BookContentProcessDaoImpl.idx(rs, "anchorJson");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.anchorJson = rs.getString(i6);
  }
  const i7: number = BookContentProcessDaoImpl.idx(rs, "actionJson");
  if (i7 >= 0 && !rs.isColumnNull(i7)) {
    m.actionJson = rs.getString(i7);
  }
  const i8: number = BookContentProcessDaoImpl.idx(rs, "styleJson");
  if (i8 >= 0 && !rs.isColumnNull(i8)) {
    m.styleJson = rs.getString(i8);
  }
  const i9: number = BookContentProcessDaoImpl.idx(rs, "source");
  if (i9 >= 0 && !rs.isColumnNull(i9)) {
    m.source = rs.getString(i9);
  }
  const i10: number = BookContentProcessDaoImpl.idx(rs, "aiArtifactId");
  if (i10 >= 0 && !rs.isColumnNull(i10)) {
    m.aiArtifactId = rs.getString(i10);
  }
  const i11: number = BookContentProcessDaoImpl.idx(rs, "sourceContentHash");
  if (i11 >= 0 && !rs.isColumnNull(i11)) {
    m.sourceContentHash = rs.getString(i11);
  }
  const i12: number = BookContentProcessDaoImpl.idx(rs, "enabled");
  if (i12 >= 0 && !rs.isColumnNull(i12)) {
    m.enabled = rs.getLong(i12) !== 0;
  }
  const i13: number = BookContentProcessDaoImpl.idx(rs, "sortOrder");
  if (i13 >= 0 && !rs.isColumnNull(i13)) {
    m.sortOrder = rs.getLong(i13);
  }
  const i14: number = BookContentProcessDaoImpl.idx(rs, "status");
  if (i14 >= 0 && !rs.isColumnNull(i14)) {
    m.status = rs.getLong(i14);
  }
  const i15: number = BookContentProcessDaoImpl.idx(rs, "schemaVersion");
  if (i15 >= 0 && !rs.isColumnNull(i15)) {
    m.schemaVersion = rs.getLong(i15);
  }
  const i16: number = BookContentProcessDaoImpl.idx(rs, "createdAt");
  if (i16 >= 0 && !rs.isColumnNull(i16)) {
    m.createdAt = rs.getLong(i16);
  }
  const i17: number = BookContentProcessDaoImpl.idx(rs, "updatedAt");
  if (i17 >= 0 && !rs.isColumnNull(i17)) {
    m.updatedAt = rs.getLong(i17);
  }
  return m;
  }

  private static idx(rs: relationalStore.ResultSet, column: string): number {
    try {
      return rs.getColumnIndex(column);
    } catch (err) {
      return -1;
    }
  }

  /** BookContentProcess → 全列绑定值（boolean 落 1/0） */
  private static values(m: BookContentProcess): relationalStore.ValueType[] {
    return [m.id, m.bookUrl, m.chapterIndex, m.kind, m.stage, m.target, m.anchorJson, m.actionJson, m.styleJson, m.source, m.aiArtifactId, m.sourceContentHash, m.enabled ? 1 : 0, m.sortOrder, m.status, m.schemaVersion, m.createdAt, m.updatedAt];
  }

  /** BookContentProcess → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: BookContentProcess): relationalStore.ValueType[] {
    return [m.bookUrl, m.chapterIndex, m.kind, m.stage, m.target, m.anchorJson, m.actionJson, m.styleJson, m.source, m.aiArtifactId, m.sourceContentHash, m.enabled ? 1 : 0, m.sortOrder, m.status, m.schemaVersion, m.createdAt, m.updatedAt, m.id];
  }

  /** BookContentProcess → DELETE 的主键绑定值 */
  private static pkValues(m: BookContentProcess): relationalStore.ValueType[] {
    return [m.id];
  }
}
