/**
 * LocalBookGateway —— 上游 domain/gateway/LocalBookGateway.kt（5 行，1 个方法）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）。
 */
export interface LocalBookGateway {
  /** 上游 suspend fun deleteBook(bookUrl: String, deleteOriginal: Boolean) */
  deleteBook(bookUrl: string, deleteOriginal: boolean): Promise<void>;
}
