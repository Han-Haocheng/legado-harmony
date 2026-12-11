import { DatabaseMaintenanceGateway } from '../../domain/gateway/DatabaseMaintenanceGateway';
import { AppDatabase } from '../AppDatabase';
import { DatabaseMaintenanceRepository } from './DatabaseMaintenanceRepository';

/**
 * DatabaseMaintenanceRepositoryImpl —— 上游 data/repository/DatabaseMaintenanceRepository.kt（12 行）的产品落地。
 * 契约：DatabaseMaintenanceRepository.ets。
 * 1:1：只有一个 shrink() → 执行 VACUUM。差异：上游通过 Room `openHelper.writableDatabase.execSQL("VACUUM")`；
 * 本端走产品 `AppDatabase.getStore()` 的 relationalStore 句柄执行同一条 SQL（同一 SQLite 原语，结果等价）。
 * TODO(依赖缺口)：产品 AppDatabase.getStore() 在未 init 时抛错；本类未做「数据库未初始化」的降级，
 *   调用方需保证 AppModule.init 已跑过（与上游 appDatabase 由 DI 提供同前提）。
 */
export class DatabaseMaintenanceRepositoryImpl implements DatabaseMaintenanceRepository, DatabaseMaintenanceGateway {
  /** 上游 override fun shrink() */
  async shrink(): Promise<void> {
    const store = AppDatabase.getStore();
    await store.executeSql('VACUUM');
  }
}
