import { WebDavBackup } from '../../domain/model/WebDavBackup';
import { BackupSettingsGateway } from '../../domain/gateway/BackupSettingsGateway';
import { WebDavBackupGateway } from '../../domain/usecase/WebDavBackupUseCase';
import { AppWebDav } from '../../help/AppWebDav';
import { WebDavFile } from '../../help/webdav/WebDavFile';

/**
 * 上游 data/repository/WebDavBackupRepository.kt（56 行）—— WebDAV 备份仓储。
 *
 * 7 个成员与上游逐项对齐，全部委托 help/AppWebDav（与上游同层、同调用形态）：
 *   isJianGuoYun      = AppWebDav.isJianGuoYun                     已接
 *   syncConfig()      = AppWebDav.upConfig()                       已接
 *   test()            = AppWebDav.testWebDav()                     已接
 *   getBackupNames()  = AppWebDav.getBackupNames()                 已接（本批）
 *   getLatestBackup() = AppWebDav.lastBackUp().getOrThrow()        已接（本批；Result 语义见 AppWebDav 注释）
 *   restore(name)     = AppWebDav.restoreWebDav(name)              已接（AppWebDav 侧对残缺环 fail-closed）
 *   backup()          = Backup.backupLocked(appCtx, null, "webdav") **仍缺执行面**（见方法注释）
 *
 * backup() 缺的是 help/storage/Backup.ets 的执行面，不是 AppWebDav 的方法：
 *   - 上游 backupLocked 依赖 Backup.backupPath（context.filesDir/backup）与 Backup.zipFilePath
 *     （context.cacheDir/tmp_backup.zip）两个**跨层可见的固定路径**；本端 help/storage/Backup.ets:174-177
 *     只有模块私有的 STAGE_DIR_NAME / TEMP_ZIP_NAME，zip 产物在 exportZip 的 finally 内被删除；
 *   - 另缺 BackupRestoreLock 与 LocalConfig.lastBackup；
 *   - 缺 mode == "webdav" 分支（写完 zip 不弹系统保存框、直接交给 AppWebDav.backUpWebDav 上传）。
 *   用 exportZip 冒充 webdav 备份会弹保存框、且 ZIP 随即被删，属于行为替身，不做。
 *   缺环登记见 docs/known-deviations.md。
 *
 * 形态差异：上游靠 Koin 注入 BackupSettingsGateway、AppWebDav 是 object 单例；本端构造函数注入
 * gateway，AppWebDav.of() 保证进程内单例（与 WebDavReadingProgressRepository 同一口径）。
 *
 * TODO(1:1)：上游 domain/gateway/WebDavBackupGateway.kt 未单独落文件，端口声明在
 *   domain/usecase/WebDavBackupUseCase.ets，本类 implements 它（与 ExploreRepository 引入
 *   ExploreBooksGateway 的既有先例一致）；补 domain/gateway 文件时把 import 换过去即可。
 */
export class WebDavBackupRepository implements WebDavBackupGateway {
  private readonly appWebDav: AppWebDav;

  constructor(backupSettingsGateway: BackupSettingsGateway) {
    this.appWebDav = AppWebDav.of(backupSettingsGateway);
  }

  /** 上游 override val isJianGuoYun: Boolean get() = AppWebDav.isJianGuoYun */
  get isJianGuoYun(): boolean {
    return this.appWebDav.isJianGuoYun;
  }

  /** 上游 override suspend fun syncConfig() = withContext(IO) { AppWebDav.upConfig() } */
  async syncConfig(): Promise<void> {
    await this.appWebDav.upConfig();
  }

  /** 上游 override suspend fun test(): Boolean = AppWebDav.testWebDav() */
  async test(): Promise<boolean> {
    return this.appWebDav.testWebDav();
  }

  /**
   * 上游 override suspend fun backup() = Backup.backupLocked(appCtx, path = null, mode = "webdav")。
   * 缺环与不做的理由见类注释；这里保持 fail-closed（抛错先于任何本地写），不回落到 exportZip。
   */
  async backup(): Promise<void> {
    throw new Error('WebDavBackupRepository.backup: 缺 Backup.backupLocked(mode="webdav") 执行面 —— '
      + 'help/storage/Backup.ets 只有 buildBackupPlan 与 BackupExporter.exportZip（走系统保存框、'
      + 'ZIP 在 finally 内删除），且缺 Backup.backupPath/zipFilePath 的可见入口、'
      + 'BackupRestoreLock、LocalConfig.lastBackup；不用 exportZip 冒充 webdav 备份');
  }

  /** 上游 override suspend fun getBackupNames(): List<String> = AppWebDav.getBackupNames() */
  async getBackupNames(): Promise<string[]> {
    return this.appWebDav.getBackupNames();
  }

  /**
   * 上游 override suspend fun getLatestBackup(): WebDavBackup?
   *   = AppWebDav.lastBackUp().getOrThrow()?.let { WebDavBackup(it.displayName, it.lastModify) }。
   * getOrThrow 语义由 AppWebDav.lastBackUp 直接抛出异常承担（本端无 Result）；这里是派生动作本身。
   */
  async getLatestBackup(): Promise<WebDavBackup | null> {
    const file: WebDavFile | null = await this.appWebDav.lastBackUp();
    if (file === null) {
      return null;
    }
    return new WebDavBackup(file.displayName, file.lastModify);
  }

  /**
   * 上游 override suspend fun restore(name: String) = AppWebDav.restoreWebDav(name)。
   *
   * 破坏性操作的确认语义照上游：仓储层**没有**二次确认（上游 AppWebDav.restoreWebDav 内部
   * 直接下载→删本地 backup 目录→解压→Restore.restoreUnzipped），确认对话框在 UI 层
   * （HomeScreen.kt:1350 的 R.string.restore_confirmation「确认恢复吗？」；BackupConfigViewModel.kt:347
   * 在页面确认后直接调 usecase.restore）。所以本方法签名就是上游的 (name: String)，不加
   * force/skipConfirm 之类放行参数，也不在仓储里弹确认。
   *
   * 恢复链缺环清单与 fail-closed 位置见 help/AppWebDav.ets#restoreWebDav 注释：
   * AppWebDav 在任何本地写之前抛错，仓储只做转发，因此「删了本地备份目录却没恢复成功」不会发生。
   */
  async restore(name: string): Promise<void> {
    await this.appWebDav.restoreWebDav(name);
  }
}
