/**
 * 数据库维护契约 —— 上游 app/src/main/java/io/legado/app/data/repository/DatabaseMaintenanceRepository.kt（12 行，
 * 实现 domain/gateway/DatabaseMaintenanceGateway）。
 * 唯一实现：DatabaseMaintenanceRepositoryImpl.ets（docs/facts/reuse-index.json 族 repositoryImplSplit）。
 * 1:1：只有一个 shrink() → 执行 VACUUM（上游 Room openHelper.execSQL，本端 AppDatabase.getStore()
 * 的 relationalStore 句柄执行同一条 SQL，同一 SQLite 原语，结果等价）。
 */
export interface DatabaseMaintenanceRepository {
  /** 上游 override fun shrink()（本端 async：RDB executeSql 异步） */
  shrink(): Promise<void>;
}
