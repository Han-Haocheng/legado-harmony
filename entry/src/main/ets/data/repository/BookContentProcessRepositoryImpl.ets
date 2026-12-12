import { BookContentProcessDao } from '../dao/BookContentProcessDao';
import { BookContentProcess } from '../entities/BookContentProcess';
import { BookContentProcessGateway } from '../../domain/gateway/BookContentProcessGateway';
import { BookContentProcessRepository } from './BookContentProcessRepository';

/**
 * BookContentProcessRepositoryImpl —— 上游 data/repository/BookContentProcessRepository.kt（50 行）的产品落地。
 * 契约：BookContentProcessRepository.ets；DAO 面：data/dao/BookContentProcessDao.ets。
 * 1:1 口径：7 个方法（getForChapter/flowForChapter/nextOrder/upsert/setEnabled/delete + gateway 同名面）
 * 逐条对齐。形态差异（唯一允许）：Flow → Promise 数组；withContext(IO) → async。
 * TODO(依赖缺口)：产品 BookContentProcessDao 的 chapterIndex 是非空 number（上游 Int?），null 暂映射 -1。
 * TODO(依赖缺口)：缺 `help/book/ContentProcessor.invalidateSemanticContent(bookUrl, chapterIndex)`，
 *   upsert/setEnabled/delete 里对语义内容缓存的三处失效调用先留 TODO（缓存不失效只影响性能，不影响数据）。
 */
export class BookContentProcessRepositoryImpl implements BookContentProcessRepository, BookContentProcessGateway {
  private readonly dao: BookContentProcessDao;

  constructor(dao: BookContentProcessDao) {
    this.dao = dao;
  }

  /** 上游 override suspend fun getForChapter(bookUrl, chapterIndex: Int?) */
  async getForChapter(bookUrl: string, chapterIndex: number | null): Promise<BookContentProcess[]> {
    return await this.dao.getForChapter(bookUrl, chapterIndex === null ? -1 : chapterIndex);
  }

  /** 上游 override fun flowForChapter(bookUrl, chapterIndex: Int?) */
  async flowForChapter(bookUrl: string, chapterIndex: number | null): Promise<BookContentProcess[]> {
    return await this.dao.flowForChapter(bookUrl, chapterIndex === null ? -1 : chapterIndex);
  }

  /** 上游 override suspend fun nextOrder(bookUrl): Int */
  async nextOrder(bookUrl: string): Promise<number> {
    return (await this.dao.maxOrder(bookUrl)) + 1;
  }

  /** 上游 override suspend fun upsert(process) */
  async upsert(process: BookContentProcess): Promise<void> {
    await this.dao.upsert(process);
    // TODO(依赖缺口)：ContentProcessor.invalidateSemanticContent(process.bookUrl, process.chapterIndex)
  }

  /** 上游 override suspend fun setEnabled(id, enabled) */
  async setEnabled(id: string, enabled: boolean): Promise<void> {
    const process: BookContentProcess | null = await this.dao.getById(id);
    await this.dao.setEnabled(id, enabled, Date.now());
    if (process !== null) {
      // TODO(依赖缺口)：ContentProcessor.invalidateSemanticContent(process.bookUrl, process.chapterIndex)
    }
  }

  /** 上游 override suspend fun delete(id) */
  async delete(id: string): Promise<void> {
    const process: BookContentProcess | null = await this.dao.getById(id);
    await this.dao.markDeleted(id, Date.now());
    if (process !== null) {
      // TODO(依赖缺口)：ContentProcessor.invalidateSemanticContent(process.bookUrl, process.chapterIndex)
    }
  }
}
