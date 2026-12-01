import { BookDao } from '../dao/BookDao';
import { PrivateBookFacts } from '../entities/PrivateBookFacts';

/**
 * 上游 data/repository/PrivateContentRepository.kt（41 行）—— 私密书籍标记的数据实现。
 *
 * 只负责「单本标记」这一半；「所属分组私密」那一半由书架按 group 掩码在内存侧求并集（上游注释原话）。
 *
 * 形状映射（平台差异，逐条）：
 *   - Flow<Set<String>> → Promise<Set<string>>：本端无 Flow，去重由 Set 承担；上层拿到后自行决定何时重查
 *     （上游 distinctUntilChanged + flowOn(Default) 属于订阅侧语义，本端由调用方负责）。
 *   - withContext(Dispatchers.IO) → 直接 await（DAO 已是异步 RDB 调用）。
 *
 * TODO(缺 domain/gateway/PrivateContentGateway)：本端 gateway 层目前只有 BookKnowledgeGateway.ets，
 *   所以这里不写 implements；接入时补上 implements PrivateContentGateway 即可，方法名已对齐上游。
 */
export class PrivateContentRepository {
  private readonly bookDao: BookDao;

  constructor(bookDao: BookDao) {
    this.bookDao = bookDao;
  }

  /** 上游 override fun flowPrivateBookUrls(): Flow<Set<String>>（map { it.toSet() } + distinctUntilChanged） */
  async flowPrivateBookUrls(): Promise<Set<string>> {
    const urls: string[] = await this.bookDao.flowPrivateBookUrls();
    return new Set<string>(urls);
  }

  /** 上游 override suspend fun factsOf(bookUrl): PrivateBookFacts */
  async factsOf(bookUrl: string): Promise<PrivateBookFacts | null> {
    return this.bookDao.privateFacts(bookUrl);
  }

  /** 上游 override suspend fun factsOfByName(name, author): PrivateBookFacts?（先按书名+作者取书，再取事实） */
  async factsOfByName(name: string, author: string): Promise<PrivateBookFacts | null> {
    const book = await this.bookDao.getBookByName(name, author);
    if (book === null) {
      return null;
    }
    return this.bookDao.privateFacts(book.bookUrl);
  }

  /** 上游 override suspend fun setBooksPrivate(bookUrls: Set<String>, isPrivate: Boolean)：空集合提前返回 */
  async setBooksPrivate(bookUrls: string[], isPrivate: boolean): Promise<void> {
    if (bookUrls.length === 0) {
      return;
    }
    await this.bookDao.setBooksPrivate(bookUrls, isPrivate);
  }
}
