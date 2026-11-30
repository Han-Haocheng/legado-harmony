/**
 * BookCacheCleanupGateway —— 上游 domain/gateway/BookCacheCleanupGateway.kt（6 行，2 个方法）逐项复刻。
 *
 * 形态差异：clear 是 suspend（-> async）；clearAll 上游是同步 fun，本端统一成 Promise。
 */
export interface BookCacheCleanupGateway {
  /** 上游 fun clearAll()（同步；本端 Promise） */
  clearAll(): Promise<void>;

  /** 上游 suspend fun clear(bookUrl: String): Boolean */
  clear(bookUrl: string): Promise<boolean>;
}
