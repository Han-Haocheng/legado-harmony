import { BookContentProcessDao } from '../dao/BookContentProcessDao';
import { BookContentProcess } from '../entities/BookContentProcess';
import { BookContentProcessGateway } from '../../domain/gateway/BookContentProcessGateway';
import { BookContentProcessRepository } from './BookContentProcessRepository';
import { ContentProcessor } from '../../help/book/ContentProcessor';

/**
 * BookContentProcessRepositoryImpl —— 上游 data/repository/BookContentProcessRepository.kt（50 行）的产品落地。
 * 契约：BookContentProcessRepository.ets；DAO 面：data/dao/BookContentProcessDao.ets。
 * 1:1 口径：7 个方法（getForChapter/flowForChapter/nextOrder/upsert/setEnabled/delete + gateway 同名面）
 * 逐条对齐。形态差异（唯一允许）：Flow → Promise 数组；withContext(IO) → async。
 * TODO(依赖缺口)：产品 BookContentProcessDao 的 chapterIndex 是非空 number（上游 Int?），null 暂映射 -1。
 * 语义缓存失效：upsert/setEnabled/delete 三处调用 `ContentProcessor.invalidateSemanticContent(bookUrl, chapterIndex)`
 *   （上游 :37/:44/:50；与 BookHelp.saveText 走同一修订号表，见 help/book/ContentProcessor.ets）。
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
    ContentProcessor.invalidateSemanticContent(process.bookUrl, process.chapterIndex);
  }

  /** 上游 override suspend fun setEnabled(id, enabled) */
  async setEnabled(id: string, enabled: boolean): Promise<void> {
    const process: BookContentProcess | null = await this.dao.getById(id);
    await this.dao.setEnabled(id, enabled, Date.now());
    if (process !== null) {
      ContentProcessor.invalidateSemanticContent(process.bookUrl, process.chapterIndex);
    }
  }

  /** 上游 override suspend fun delete(id) */
  async delete(id: string): Promise<void> {
    const process: BookContentProcess | null = await this.dao.getById(id);
    await this.dao.markDeleted(id, Date.now());
    if (process !== null) {
      ContentProcessor.invalidateSemanticContent(process.bookUrl, process.chapterIndex);
    }
  }
}
