import { BookmarkDao } from '../dao/BookmarkDao';
import { Bookmark } from '../entities/Bookmark';
import { BookmarkRepository } from './BookmarkRepository';

/**
 * BookmarkRepositoryImpl —— 上游 data/repository/BookmarkRepository.kt（53 行）的产品落地。
 * 契约：BookmarkRepository.ets；DAO 面：data/dao/BookmarkDao.ets（2026-12-12 按上游方法面补齐）。
 *
 * 1:1 口径：方法名/参数顺序与上游逐条对齐；DAO 缺失的「按书名+作者」读面已由
 * BookmarkDao.getByBook(bookName, bookAuthor) / getByChapterRange 补上（此前三处 TODO 收口）。
 * 形态差异（唯一允许）：Flow → Promise；vararg → 单条/数组。
 */
export class BookmarkRepositoryImpl implements BookmarkRepository {
  private readonly dao: BookmarkDao;

  constructor(dao: BookmarkDao) {
    this.dao = dao;
  }

  /** 上游 fun flowAll(): Flow<List<Bookmark>> */
  async flowAll(): Promise<Bookmark[]> {
    return await this.dao.flowAll();
  }

  /** 上游 fun flowByBook(bookName, bookAuthor): Flow<List<Bookmark>> */
  async flowByBook(bookName: string, bookAuthor: string): Promise<Bookmark[]> {
    return await this.dao.getByBook(bookName, bookAuthor);
  }

  /** 上游 suspend fun getAll(): List<Bookmark> */
  async getAll(): Promise<Bookmark[]> {
    return await this.dao.flowAll();
  }

  /** 上游 suspend fun getByBook(bookName, bookAuthor): List<Bookmark> */
  async getByBook(bookName: string, bookAuthor: string): Promise<Bookmark[]> {
    return await this.dao.getByBook(bookName, bookAuthor);
  }

  /** 上游 suspend fun getByChapterRange(bookName, bookAuthor, chapterIndex, startPos, endPos) */
  async getByChapterRange(bookName: string, bookAuthor: string, chapterIndex: number,
    startPos: number, endPos: number): Promise<Bookmark[]> {
    return await this.dao.getByChapterRange(bookName, bookAuthor, chapterIndex, startPos, endPos);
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
