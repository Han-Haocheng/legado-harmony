import { WebDavBackup } from '../../domain/model/WebDavBackup';
import { BackupSettingsGateway } from '../../domain/gateway/BackupSettingsGateway';
import { WebDavBackupGateway } from '../../domain/usecase/WebDavBackupUseCase';
import { AppWebDav } from '../../help/AppWebDav';
import { WebDavFile } from '../../help/webdav/WebDavFile';
import { Backup } from '../../help/storage/Backup';
import { AppModule } from '../../di/AppModule';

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
 *   backup()          = Backup.backupLocked(appCtx, null, "webdav") 已接（2026-12-15）
 *
 * 本端形态差异（登记 docs/known-deviations.md）：上游从全局 appCtx 取上下文；ArkTS 没有全局
 * 上下文，故由 AppModule.context 取「进程内已初始化的 UIAbilityContext」再显式传参。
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
   * mode="webdav" 只产出 zip 并上传，不弹系统保存框；上传失败与上游同口径（Backup 内记日志、不抛出）。
   */
  async backup(): Promise<void> {
    await Backup.backupLocked(AppModule.context, null, 'webdav');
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
   * 全链在 help/AppWebDav.ets#restoreWebDav（downloadTo → 删 backupPath → 解压 → Restore.restoreUnzipped
   * → lastBackup，全程 BackupRestoreLock）；仓储只做转发，并补上游 appCtx 的替身（AppModule.context）。
   */
  async restore(name: string): Promise<void> {
    await this.appWebDav.restoreWebDav(name, AppModule.context);
  }
}
