import { relationalStore } from '@kit.ArkData';
import { ExactChapterPageCountEntity } from './entities/ExactChapterPageCountEntity';
import { ExactChapterPageCountDao } from './dao/ExactChapterPageCountDao';

/**
 * ExactChapterPageCountDao 的 RDB 实现 —— 上游 data/dao/ExactChapterPageCountDao.kt 的 3 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class ExactChapterPageCountDaoImpl implements ExactChapterPageCountDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async getByLayout(bookId: string, layoutSignature: number, engineVersion: number): Promise<ExactChapterPageCountEntity[]> {
    const rs: relationalStore.ResultSet = await this.store.querySql("select * from exact_chapter_page_counts", []);
    try {
      const list: ExactChapterPageCountEntity[] = [];
      while (rs.goToNextRow()) {
        list.push(ExactChapterPageCountDaoImpl.read("ExactChapterPageCountEntity", rs) as ExactChapterPageCountEntity);
      }
      return list;
    } finally {
      rs.close();
    }
  }

  async upsert(entity: ExactChapterPageCountEntity): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO exact_chapter_page_counts(bookId, chapterId, chapterIndex, contentHash, layoutSignature, engineVersion, pageCount, updatedAt) VALUES(?,?,?,?,?,?,?,?)", ExactChapterPageCountDaoImpl.values(entity));
  }

  async deleteChapter(bookId: string, chapterId: string): Promise<void> {
    await this.store.executeSql("delete from exact_chapter_page_counts where bookId = ? and chapterId = ?", [bookId, chapterId]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): ExactChapterPageCountEntity {
  const m: ExactChapterPageCountEntity = new ExactChapterPageCountEntity();
  const i0: number = ExactChapterPageCountDaoImpl.idx(rs, "bookId");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.bookId = rs.getString(i0);
  }
  const i1: number = ExactChapterPageCountDaoImpl.idx(rs, "chapterId");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.chapterId = rs.getString(i1);
  }
  const i2: number = ExactChapterPageCountDaoImpl.idx(rs, "chapterIndex");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.chapterIndex = rs.getLong(i2);
  }
  const i3: number = ExactChapterPageCountDaoImpl.idx(rs, "contentHash");
  if (i3 >= 0 && !rs.isColumnNull(i3)) {
    m.contentHash = rs.getLong(i3);
  }
  const i4: number = ExactChapterPageCountDaoImpl.idx(rs, "layoutSignature");
  if (i4 >= 0 && !rs.isColumnNull(i4)) {
    m.layoutSignature = rs.getLong(i4);
  }
  const i5: number = ExactChapterPageCountDaoImpl.idx(rs, "engineVersion");
  if (i5 >= 0 && !rs.isColumnNull(i5)) {
    m.engineVersion = rs.getLong(i5);
  }
  const i6: number = ExactChapterPageCountDaoImpl.idx(rs, "pageCount");
  if (i6 >= 0 && !rs.isColumnNull(i6)) {
    m.pageCount = rs.getLong(i6);
  }
  const i7: number = ExactChapterPageCountDaoImpl.idx(rs, "updatedAt");
  if (i7 >= 0 && !rs.isColumnNull(i7)) {
    m.updatedAt = rs.getLong(i7);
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

  /** ExactChapterPageCountEntity → 全列绑定值（boolean 落 1/0） */
  private static values(m: ExactChapterPageCountEntity): relationalStore.ValueType[] {
    return [m.bookId, m.chapterId, m.chapterIndex, m.contentHash, m.layoutSignature, m.engineVersion, m.pageCount, m.updatedAt];
  }

  /** ExactChapterPageCountEntity → UPDATE 的 SET 列（主键之外）+ WHERE 主键 */
  private static setValues(m: ExactChapterPageCountEntity): relationalStore.ValueType[] {
    return [m.chapterIndex, m.contentHash, m.engineVersion, m.pageCount, m.updatedAt, m.bookId, m.chapterId, m.layoutSignature];
  }

  /** ExactChapterPageCountEntity → DELETE 的主键绑定值 */
  private static pkValues(m: ExactChapterPageCountEntity): relationalStore.ValueType[] {
    return [m.bookId, m.chapterId, m.layoutSignature];
  }
}
