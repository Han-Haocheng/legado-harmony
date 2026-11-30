/**
 * AppStartupGateway —— 上游 domain/gateway/AppStartupGateway.kt（5 行，1 个方法）逐项复刻。
 *
 * 形态差异：suspend -> async（Promise）。没有 Flow、没有参数默认值。
 */
export interface AppStartupGateway {
  /** 上游 suspend fun deleteNotShelfBooks() */
  deleteNotShelfBooks(): Promise<void>;
}
