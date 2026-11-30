/**
 * 上游 domain/usecase/ClearBookCacheUseCase.kt（21 行）的 1:1 落地。
 *
 * TODO(接入): 上游 domain/gateway/BookCacheCleanupGateway.kt 未移植。产品侧唯一提到它的地方是
 * ui/config/downloadCacheConfig/DownloadCacheConfigScreen.ets 的 `TODO(BookCacheCleanupGateway)`。
 */
export interface BookCacheCleanupGateway {
  clearAll(): void;

  clear(bookUrl: string): Promise<boolean>;
}

export class ClearBookCacheUseCase {
  private readonly bookCacheCleanupGateway: BookCacheCleanupGateway;

  constructor(bookCacheCleanupGateway: BookCacheCleanupGateway) {
    this.bookCacheCleanupGateway = bookCacheCleanupGateway;
  }

  executeAll(): void {
    this.bookCacheCleanupGateway.clearAll();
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
