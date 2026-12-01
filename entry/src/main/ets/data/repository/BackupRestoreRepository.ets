import { BackupRestoreGateway } from '../../domain/gateway/BackupRestoreGateway';
/**
 * 备份/恢复入口。上游：`app/src/main/java/io/legado/app/data/repository/BackupRestoreRepository.kt`（24 行）。
 *
 * 上游实现直接调 `help/storage/Backup.backupLocked(appCtx, path, mode)` 与
 * `help/storage/Restore.restore(appCtx, uri.toUri())`。
 *
 * TODO(依赖缺口)：产品 help/storage/Backup.ets 目前只暴露 `buildBackupPlan(plan 输入)`，没有
 *   `backupLocked` 执行入口；Restore.ets 也没有 `restore(appCtx, uri)` 的等价入口（只有恢复计划/规范化）。
 *   两个方法先保留签名与调用顺序，体内留 TODO，等 Backup/Restore 执行面转写后接上。
 */
export class BackupRestoreRepository implements BackupRestoreGateway {

  /** 上游 override suspend fun backup(path: String?, mode: String) */
  async backup(path: string | null, mode: string): Promise<void> {
    // TODO(依赖缺口)：Backup.backupLocked(context, path, mode) 尚未转写
  }

  /** 上游 override suspend fun restoreLocal(uri: String) */
  async restoreLocal(uri: string): Promise<void> {
    // TODO(依赖缺口)：Restore.restore(context, uri) 尚未转写
  }
}
