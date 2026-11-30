import { WebDavBackup } from '../../domain/model/WebDavBackup';

/**
 * 上游 data/repository/WebDavBackupRepository.kt（56 行）—— WebDAV 备份仓储。
 *
 * 8 个成员全部委托 help/AppWebDav 与 help/storage/Backup（本端 help/storage/Backup.ets 已有，AppWebDav 没有）：
 *   isJianGuoYun            = AppWebDav.isJianGuoYun
 *   syncConfig()            = AppWebDav.upConfig()
 *   test(): Boolean         = AppWebDav.testWebDav()
 *   backup()                = Backup.backupLocked(appCtx, path = null, mode = "webdav")
 *   getBackupNames()        = AppWebDav.getBackupNames()
 *   getLatestBackup()       = AppWebDav.lastBackUp().getOrThrow()?.let { WebDavBackup(it.displayName, it.lastModify) }
 *   restore(name)           = AppWebDav.restoreWebDav(name)
 *
 * TODO(缺 help/AppWebDav)：本端 help/ 下没有 AppWebDav（WebDAV 客户端：配置同步、连通性测试、备份列举/上传/恢复），
 *   也没有 splitties 的 appCtx（鸿蒙侧由 UIAbilityContext 提供）。
 * 因此成员位保留上游签名，方法体显式抛「未移植」；不让返回空列表/空值冒充「没有备份」。
 * TODO(缺 domain/gateway/WebDavBackupGateway)：本端 gateway 层只有 BookKnowledgeGateway.ets，故不写 implements。
 */
export class WebDavBackupRepository {
  /** 上游 override val isJianGuoYun: Boolean（AppWebDav.isJianGuoYun） */
  get isJianGuoYun(): boolean {
    throw new Error('WebDavBackupRepository.isJianGuoYun: help/AppWebDav 尚未移植');
  }

  /** 上游 override suspend fun syncConfig() */
  async syncConfig(): Promise<void> {
    throw new Error('WebDavBackupRepository.syncConfig: help/AppWebDav.upConfig 尚未移植');
  }

  /** 上游 override suspend fun test(): Boolean */
  async test(): Promise<boolean> {
    throw new Error('WebDavBackupRepository.test: help/AppWebDav.testWebDav 尚未移植');
  }

  /** 上游 override suspend fun backup()（Backup.backupLocked(appCtx, path = null, mode = "webdav")） */
  async backup(): Promise<void> {
    throw new Error('WebDavBackupRepository.backup: help/AppWebDav 与 appCtx 尚未移植（help/storage/Backup 已存在）');
  }

  /** 上游 override suspend fun getBackupNames(): List<String> */
  async getBackupNames(): Promise<string[]> {
    throw new Error('WebDavBackupRepository.getBackupNames: help/AppWebDav.getBackupNames 尚未移植');
  }

  /** 上游 override suspend fun getLatestBackup(): WebDavBackup? */
  async getLatestBackup(): Promise<WebDavBackup | null> {
    throw new Error('WebDavBackupRepository.getLatestBackup: help/AppWebDav.lastBackUp 尚未移植');
  }

  /** 上游 override suspend fun restore(name: String) */
  async restore(_name: string): Promise<void> {
    throw new Error('WebDavBackupRepository.restore: help/AppWebDav.restoreWebDav 尚未移植');
  }
}
