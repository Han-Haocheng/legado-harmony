/**
 * 上游 domain/usecase/ClearBookCacheUseCase.kt（21 行）的 1:1 落地。
 *
 * 端口来自 domain/gateway/BookCacheCleanupGateway.ets（上游 domain/gateway/BookCacheCleanupGateway.kt），
 * 实现见 data/repository/BookCacheCleanupRepository.ets —— 本文件不再内联一份同名接口
 * （两份同名端口会让「哪份在跑」歧义，且 clearAll 的同步/Promise 形态会各说各话）。
 */
import { BookCacheCleanupGateway } from '../gateway/BookCacheCleanupGateway';

export class ClearBookCacheUseCase {
  private readonly bookCacheCleanupGateway: BookCacheCleanupGateway;

  constructor(bookCacheCleanupGateway: BookCacheCleanupGateway) {
    this.bookCacheCleanupGateway = bookCacheCleanupGateway;
  }

  /**
   * 上游 `fun executeAll()`（同步）。本端网关的 clearAll 统一成 Promise（见
   * domain/gateway/BookCacheCleanupGateway.ets 文件头），故这里 await 一次；
   * 调用方（暂无）按 Promise 处理即可。
   */
  async executeAll(): Promise<void> {
    await this.bookCacheCleanupGateway.clearAll();
  }

  /** 清理单本；返回 bookUrl 表示清成功，null 表示没缓存可清。 */
  async execute(bookUrl: string): Promise<string | null> {
    return (await this.bookCacheCleanupGateway.clear(bookUrl)) ? bookUrl : null;
  }

  /**
   * 上游 `suspend fun execute(bookUrls: Set<String>): List<String>`（mapNotNull { execute(it) }）：
   * ArkTS 没有重载，改名为 executeMany，语义不变。
   */
  async executeMany(bookUrls: Set<string>): Promise<string[]> {
    if (bookUrls.size === 0) {
      return [];
    }
    const cleared: string[] = [];
    for (const bookUrl of bookUrls) {
      const result: string | null = await this.execute(bookUrl);
      if (result !== null) {
        cleared.push(result);
      }
    }
    return cleared;
  }
}
