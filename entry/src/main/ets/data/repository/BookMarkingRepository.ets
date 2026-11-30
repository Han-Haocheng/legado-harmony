import { BookMarkingDao } from '../dao/BookMarkingDao';
import { BookMarking } from '../entities/BookMarking';
import { BookMarkingGateway } from '../../domain/gateway/BookMarkingGateway';

/**
 * 划线/笔记仓储。上游：`app/src/main/java/io/legado/app/data/repository/BookMarkingRepository.kt`（45 行）。
 * 产品 BookMarkingDao 有同形方法（含 updatedAt 参数），差异仅 Flow→Promise 与 setEnabled 需带 updatedAt 戳。
 */
export class BookMarkingRepository implements BookMarkingGateway {
  private readonly dao: BookMarkingDao;

  constructor(dao: BookMarkingDao) {
    this.dao = dao;
  }

  /** 上游 override fun flowAll(): Flow<List<BookMarking>> */
  async flowAll(): Promise<BookMarking[]> {
    return await this.dao.flowAll();
  }

  /** 上游 override suspend fun getByBook(bookName, bookAuthor, chapterIndex: Int?) */
  async getByBook(bookName: string, bookAuthor: string, chapterIndex: number | null): Promise<BookMarking[]> {
    return await this.dao.getByBook(bookName, bookAuthor, chapterIndex);
  }

  /** 上游 override fun flowByBook(bookName, bookAuthor): Flow<List<BookMarking>> */
  async flowByBook(bookName: string, bookAuthor: string): Promise<BookMarking[]> {
    return await this.dao.flowByBook(bookName, bookAuthor);
  }

  /** 上游 override suspend fun getById(id): BookMarking? */
  async getById(id: string): Promise<BookMarking | null> {
    return await this.dao.getById(id);
  }

  /** 上游 override suspend fun upsert(bookMarking) */
  async upsert(bookMarking: BookMarking): Promise<void> {
    await this.dao.upsert(bookMarking);
  }

  /** 上游 override suspend fun setEnabled(id, enabled) */
  async setEnabled(id: string, enabled: boolean): Promise<void> {
    await this.dao.setEnabled(id, enabled, Date.now());
  }

  /** 上游 override suspend fun delete(id) */
  async delete(id: string): Promise<void> {
    await this.dao.delete(id);
  }
}
