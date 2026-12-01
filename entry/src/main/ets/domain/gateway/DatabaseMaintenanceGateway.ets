/**
 * DatabaseMaintenanceGateway —— 上游 domain/gateway/DatabaseMaintenanceGateway.kt（5 行，1 个方法）逐项复刻。
 *
 * 形态差异：上游是同步 fun，本端统一成 Promise（数据层全是 async，接口不混同步/异步两套形状）。
 */
export interface DatabaseMaintenanceGateway {
  /** 上游 fun shrink()（同步；本端 Promise 以便实现类走 RDB 的异步接口） */
  shrink(): Promise<void>;
}
