import { BookGroupAssignment } from '../model/BookGroupAssignment';
import { CacheableBook } from '../../data/entities/CacheableBook';
import { DeletableBook } from '../model/DeletableBook';

/**
 * BookDomainRepository —— 上游 domain/repository/BookDomainRepository.kt（15 行，7 个方法）逐项复刻。
 * 书籍域聚合端口（缓存/删除/分组装配）。
 *
 * 形态差异：suspend -> Promise；Set<String> -> string[]（产品 DAO 即数组签名）；
 * List<T> -> T[]。
 *
 * 一处归属偏差（已知，非本文件引入）：上游 CacheableBook 在 domain/model/CacheableBook.kt，
 * 本仓该类落在 data/entities/CacheableBook.ets（BookDao.getCacheableBooks 一条 SQL 直接产出，
 * 且没有第二份拷贝）。因此这里从 data/entities 导入——**归位该实体后只需改这一行 import**，
 * 方法签名不变。DeletableBook / BookGroupAssignment 已在上游同名位置（domain/model）。
 */
export interface BookDomainRepository {
  /** 上游 suspend fun getCacheableBooks(bookUrls: Set<String>): List<CacheableBook> */
  getCacheableBooks(bookUrls: string[]): Promise<CacheableBook[]>;

  /** 上游 suspend fun getDeletableBooks(bookUrls: Set<String>): List<DeletableBook> */
  getDeletableBooks(bookUrls: string[]): Promise<DeletableBook[]>;

  /** 上游 suspend fun getBookGroupAssignments(bookUrls: Set<String>): List<BookGroupAssignment> */
  getBookGroupAssignments(bookUrls: string[]): Promise<BookGroupAssignment[]>;

  /** 上游 suspend fun updateBookGroups(assignments: List<BookGroupAssignment>) */
  updateBookGroups(assignments: BookGroupAssignment[]): Promise<void>;

  /** 上游 suspend fun removeGroupFromBooks(groupId: Long) */
  removeGroupFromBooks(groupId: number): Promise<void>;

  /** 上游 suspend fun deleteBooks(bookUrls: Set<String>) */
  deleteBooks(bookUrls: string[]): Promise<void>;

  /** 上游 suspend fun deleteChaptersByBook(bookUrl: String) */
  deleteChaptersByBook(bookUrl: string): Promise<void>;
}
