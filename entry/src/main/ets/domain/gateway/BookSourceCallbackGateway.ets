/**
 * BookSourceCallbackGateway —— 上游 domain/gateway/BookSourceCallbackGateway.kt（5 行，1 个方法）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）。
 */
export interface BookSourceCallbackGateway {
  /** 上游 suspend fun onDeleteFromShelf(bookUrl: String) */
  onDeleteFromShelf(bookUrl: string): Promise<void>;
}
