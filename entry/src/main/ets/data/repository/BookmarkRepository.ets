import { BookmarkDao } from '../dao/BookmarkDao';
import { Bookmark } from '../entities/Bookmark';

/**
 * 书签仓储。上游：`app/src/main/java/io/legado/app/data/repository/BookmarkRepository.kt`（53 行）。
 *
 * TODO(依赖缺口)：产品 BookmarkDao 的读接口按 `bookUrl`（queryAll/getByBook(bookUrl)），
 *   上游按「书名+作者」定位（bookName, bookAuthor）且没有 queryAll 之外的按名接口；
 *   flowByBook/getByBook/getByChapterRange 三个方法先留 TODO（等 DAO 补 name/author 面），
 *   其余方法按产品 DAO 落到 bookUrl/time 主键上，签名保持上游不变。
 * TODO(实现差异)：上游 `Flow` → 本端一次性 Promise；上游 vararg insert/delete → 本端逐条循环。
 */
export class BookmarkRepository {
  private readonly dao: BookmarkDao;

  constructor(dao: BookmarkDao) {
    this.dao = dao;
  }

  /** 上游 fun flowAll(): Flow<List<Bookmark>> */
  async flowAll(): Promise<Bookmark[]> {
    return await this.dao.queryAll();
  }

  /** 上游 fun flowByBook(bookName, bookAuthor): Flow<List<Bookmark>> */
  async flowByBook(bookName: string, bookAuthor: string): Promise<Bookmark[]> {
    // TODO(依赖缺口)：BookmarkDao 没有按「书名+作者」的查询
    return [];
  }

  /** 上游 suspend fun getAll(): List<Bookmark> */
  async getAll(): Promise<Bookmark[]> {
    return await this.dao.queryAll();
  }

  /** 上游 suspend fun getByBook(bookName, bookAuthor): List<Bookmark> */
  async getByBook(bookName: string, bookAuthor: string): Promise<Bookmark[]> {
    // TODO(依赖缺口)：BookmarkDao.getByBook 现在收 bookUrl
    return [];
  }

  /** 上游 suspend fun getByChapterRange(bookName, bookAuthor, chapterIndex, startPos, endPos) */
  async getByChapterRange(bookName: string, bookAuthor: string, chapterIndex: number,
                          startPos: number, endPos: number): Promise<Bookmark[]> {
    // TODO(依赖缺口)：BookmarkDao 无章节区间查询
    return [];
  }

  /** 上游 suspend fun save(bookmark) */
  async save(bookmark: Bookmark): Promise<void> {
    await this.dao.insert(bookmark);
  }

  /** 上游 suspend fun deleteAll(bookmarks: List<Bookmark>)（上游 vararg → 逐条） */
  async deleteAll(bookmarks: Bookmark[]): Promise<void> {
    for (const bookmark of bookmarks) await this.dao.delete(bookmark.time);
  }

  /** 上游 suspend fun saveAll(bookmarks: List<Bookmark>)（上游 vararg → 逐条） */
  async saveAll(bookmarks: Bookmark[]): Promise<void> {
    for (const bookmark of bookmarks) await this.dao.insert(bookmark);
  }

  /** 上游 suspend fun delete(bookmark) */
  async delete(bookmark: Bookmark): Promise<void> {
    await this.dao.delete(bookmark.time);
  }
}
