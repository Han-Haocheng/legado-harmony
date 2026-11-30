import { BookChapterDao } from '../dao/BookChapterDao';
import { BookDao } from '../dao/BookDao';
import { Book } from '../entities/Book';
import { CacheableBook } from '../entities/CacheableBook';
import { BookGroupAssignment } from '../../domain/model/BookGroupAssignment';
import { DeletableBook } from '../../domain/model/DeletableBook';
import { BookDomainRepository } from '../../domain/repository/BookDomainRepository';

/**
 * 书籍域聚合（缓存/删除/分组装配）。上游：`app/src/main/java/io/legado/app/data/repository/BookDomainRepositoryImpl.kt`（73 行）。
 *
 * 1:1 口径：方法名/参数顺序一致；上游 vararg update/delete → 本端数组参数（产品 BookDao 即数组签名）。
 * TODO(依赖缺口)：缺 `domain/repository/BookDomainRepository.ets`（上游 domain/repository/BookDomainRepository.kt），
 *   本类暂以同名接口声明放在本文件下方并由本类实现，等公共接口文件落地后改为 import（类型签名一致）。
 * `Book.isLocal` 用产品实体已有方法（data/entities/Book.ets 的 isLocal()，对应上游 Book.isLocal）。
 */
export interface BookDomainRepository {
  getCacheableBooks(bookUrls: string[]): Promise<CacheableBook[]>;

  getDeletableBooks(bookUrls: string[]): Promise<DeletableBook[]>;

  getBookGroupAssignments(bookUrls: string[]): Promise<BookGroupAssignment[]>;

  updateBookGroups(assignments: BookGroupAssignment[]): Promise<void>;

  removeGroupFromBooks(groupId: number): Promise<void>;

  deleteBooks(bookUrls: string[]): Promise<void>;

  deleteChaptersByBook(bookUrl: string): Promise<void>;
}

export class BookDomainRepositoryImpl implements BookDomainRepository {
  private readonly bookDao: BookDao;
  private readonly bookChapterDao: BookChapterDao;

  constructor(bookDao: BookDao, bookChapterDao: BookChapterDao) {
    this.bookDao = bookDao;
    this.bookChapterDao = bookChapterDao;
  }

  /** 上游 private suspend fun getBooks(bookUrls: Set<String>) */
  private async getBooks(bookUrls: string[]): Promise<Book[]> {
    const books: Book[] = [];
    for (const bookUrl of bookUrls) {
      const book: Book | null = await this.bookDao.getBook(bookUrl);
      if (book !== null) books.push(book);
    }
    return books;
  }

  /** 上游 override suspend fun getCacheableBooks(bookUrls: Set<String>) */
  async getCacheableBooks(bookUrls: string[]): Promise<CacheableBook[]> {
    if (bookUrls.length === 0) return [];
    return await this.bookDao.getCacheableBooks(bookUrls);
  }

  /** 上游 override suspend fun getDeletableBooks(bookUrls: Set<String>) */
  async getDeletableBooks(bookUrls: string[]): Promise<DeletableBook[]> {
    const books: Book[] = await this.getBooks(bookUrls);
    const result: DeletableBook[] = [];
    for (const book of books) {
      const deletable = new DeletableBook();
      deletable.bookUrl = book.bookUrl;
      deletable.origin = book.origin;
      deletable.isLocal = book.isLocal();
      result.push(deletable);
    }
    return result;
  }

  /** 上游 override suspend fun getBookGroupAssignments(bookUrls: Set<String>) */
  async getBookGroupAssignments(bookUrls: string[]): Promise<BookGroupAssignment[]> {
    const books: Book[] = await this.getBooks(bookUrls);
    const result: BookGroupAssignment[] = [];
    for (const book of books) {
      const assignment = new BookGroupAssignment();
      assignment.bookUrl = book.bookUrl;
      assignment.group = book.group;
      result.push(assignment);
    }
    return result;
  }

  /** 上游 override suspend fun updateBookGroups(assignments: List<BookGroupAssignment>) */
  async updateBookGroups(assignments: BookGroupAssignment[]): Promise<void> {
    if (assignments.length === 0) return;
    const byUrl: Map<string, BookGroupAssignment> = new Map<string, BookGroupAssignment>();
    for (const assignment of assignments) byUrl.set(assignment.bookUrl, assignment);
    const books: Book[] = await this.getBooks(Array.from(byUrl.keys()));
    const changed: Book[] = [];
    for (const book of books) {
      const assignment: BookGroupAssignment | undefined = byUrl.get(book.bookUrl);
      if (assignment !== undefined && book.group !== assignment.group) {
        book.group = assignment.group;
        changed.push(book);
      }
    }
    if (changed.length > 0) await this.bookDao.update(changed);
  }

  /** 上游 override suspend fun removeGroupFromBooks(groupId: Long) */
  async removeGroupFromBooks(groupId: number): Promise<void> {
    await this.bookDao.removeGroup(groupId);
  }

  /** 上游 override suspend fun deleteBooks(bookUrls: Set<String>) */
  async deleteBooks(bookUrls: string[]): Promise<void> {
    const books: Book[] = await this.getBooks(bookUrls);
    if (books.length > 0) await this.bookDao.delete(books);
  }

  /** 上游 override suspend fun deleteChaptersByBook(bookUrl: String) */
  async deleteChaptersByBook(bookUrl: string): Promise<void> {
    await this.bookChapterDao.delByBook(bookUrl);
  }
}
