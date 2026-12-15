import { BackupRestoreGateway } from '../../domain/gateway/BackupRestoreGateway';
import { Backup } from '../../help/storage/Backup';
import { Restore } from '../../help/storage/Restore';
import { AppModule } from '../../di/AppModule';

/**
 * 备份/恢复入口。上游：`app/src/main/java/io/legado/app/data/repository/BackupRestoreRepository.kt`（24 行）。
 *
 * 两个方法都只做转发，落库/写包一律委托 canonical 执行面（AGENTS §5.1：仓储里禁第二份写包/解压/落库）：
 *
 * | 本端方法 | 委托目标 | 上游依据 |
 * |---|---|---|
 * | backup(path, mode) | Backup.backupLocked(AppModule.context, path, mode) | Backup.kt:144-150（withLock { withContext(IO) { backup(...) } }） |
 * | restoreLocal(uri) | Restore.restore(AppModule.context, uri) | Restore.kt:94-119（withLock { 删 backupPath → 解压 uri → restoreUnzipped → lastBackup }） |
 *
 * 形态差异（登记 docs/known-deviations.md）：
 *  1. context 由 AppModule.context 取（上游从全局 appCtx 取）——与 WebDavBackupRepository /
 *     Backup.backupLocked 同一平台边界惯例；
 *  2. 上游的 uri.toUri() 解析留在调用方，本端签名就是 uri: string（与 domain/gateway 端口声明逐字一致）；
 *  3. 破坏性链的锁与失败语义都在执行面里（BackupRestoreLock；任一步抛错直接透出，仓储不 catch）——
 *     仓储层没有二次确认，确认在 UI 层（同 WebDavBackupRepository.restore）。
 *
 * 装配：上游 di/appModule.kt:535 是 single<BackupRestoreGateway> { BackupRestoreRepository() }；
 * 本端零参构造，注册在 di/AppModule.ets（AppModule.backupRestoreRepository），不另建用例层。
 */
export class BackupRestoreRepository implements BackupRestoreGateway {

  /** 上游 override suspend fun backup(path: String?, mode: String) = withContext(IO) { Backup.backupLocked(appCtx, path, mode) } */
  async backup(path: string | null, mode: string): Promise<void> {
    await Backup.backupLocked(AppModule.context, path, mode);
  }

  /** 上游 override suspend fun restoreLocal(uri: String) = withContext(IO) { Restore.restore(appCtx, uri.toUri()) } */
  async restoreLocal(uri: string): Promise<void> {
    await Restore.restore(AppModule.context, uri);
  }
}
