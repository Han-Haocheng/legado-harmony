import { relationalStore } from '@kit.ArkData';
import { BookCastMemory } from './entities/BookCastMemory';
import { BookCastMemoryDao } from './dao/BookCastMemoryDao';

/**
 * BookCastMemoryDao 的 RDB 实现 —— 上游 data/dao/BookCastMemoryDao.kt 的 2 个方法逐个对应。
 * 查询 SQL 由上游 @Query 逐字转换（:param → ? 占位符，字符串字面量不参与替换）。
 * 上游 Room 的同步 / Flow 形态在本端统一成 Promise。
 */
export class BookCastMemoryDaoImpl implements BookCastMemoryDao {
  private store: relationalStore.RdbStore;

  constructor(store: relationalStore.RdbStore) {
    this.store = store;
  }

  async get(bookUrl: string): Promise<BookCastMemory | null> {
    const rs: relationalStore.ResultSet = await this.store.querySql("SELECT * FROM book_cast_memory WHERE bookUrl = ?", [bookUrl]);
    try {
      if (!rs.goToNextRow()) {
        return null;
      }
      return BookCastMemoryDaoImpl.read("BookCastMemory", rs) as BookCastMemory;
    } finally {
      rs.close();
    }
  }

  async upsert(memory: BookCastMemory): Promise<void> {
    await this.store.executeSql("INSERT OR REPLACE INTO book_cast_memory(bookUrl, memory, updatedAt) VALUES(?,?,?)", [memory.bookUrl, memory.memory, memory.updatedAt]);
  }

  async delete(bookUrl: string): Promise<void> {
    await this.store.executeSql("DELETE FROM book_cast_memory WHERE bookUrl = ?", [bookUrl]);
  }

  /** 行 → 实体：只读结果集里真实存在的列（显式列表查询也可能缺列，缺列保留实体默认值） */
  private static read(entity: string, rs: relationalStore.ResultSet): BookCastMemory {
  const m: BookCastMemory = new BookCastMemory();
  const i0: number = BookCastMemoryDaoImpl.idx(rs, "bookUrl");
  if (i0 >= 0 && !rs.isColumnNull(i0)) {
    m.bookUrl = rs.getString(i0);
  }
  const i1: number = BookCastMemoryDaoImpl.idx(rs, "memory");
  if (i1 >= 0 && !rs.isColumnNull(i1)) {
    m.memory = rs.getString(i1);
  }
  const i2: number = BookCastMemoryDaoImpl.idx(rs, "updatedAt");
  if (i2 >= 0 && !rs.isColumnNull(i2)) {
    m.updatedAt = rs.getLong(i2);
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
}
