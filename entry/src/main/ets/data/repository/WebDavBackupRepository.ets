import { WebDavBackup } from '../../domain/model/WebDavBackup';
import { BackupSettingsGateway } from '../../domain/gateway/BackupSettingsGateway';
import { WebDavBackupGateway } from '../../domain/usecase/WebDavBackupUseCase';
import { AppWebDav } from '../../help/AppWebDav';

/**
 * 上游 data/repository/WebDavBackupRepository.kt（56 行）—— WebDAV 备份仓储。
 *
 * 7 个成员与上游逐项对齐，全部委托 help/AppWebDav（本端 help/AppWebDav.ets 已存在）与
 * help/storage/Backup（本端只有计划与导出器，没有 backupLocked 执行面）：
 *   isJianGuoYun      = AppWebDav.isJianGuoYun                        已接
 *   syncConfig()      = AppWebDav.upConfig()                          已接
 *   test()            = AppWebDav.testWebDav()                        已接（本批新增到 AppWebDav）
 *   backup()          = Backup.backupLocked(appCtx, null, "webdav")   缺执行面，抛错（见方法注释）
 *   getBackupNames()  = AppWebDav.getBackupNames()                    缺 WebDav.listFiles()（PROPFIND），抛错
 *   getLatestBackup() = AppWebDav.lastBackUp()                        同上，抛错
 *   restore(name)     = AppWebDav.restoreWebDav(name)                 缺恢复执行面，抛错
 *
 * 抛错的三项**不是"AppWebDav 没移植"**：AppWebDav 已在，缺的是它下面那层平台/执行能力，
 * 每条错误消息都点名缺什么、为什么不能用空值顶替。恢复是破坏性操作，未实现前一律先抛错，
 * 不静默跳过、不返回"没有备份"。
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
   *
   * 缺的是 backupLocked 的执行面，不是方法名：
   *   - 本端 help/storage/Backup.ets 只有 buildBackupPlan + BackupExporter.exportZip(context, snapshot)，
   *     exportZip 必须拿 UIAbilityContext、把 ZIP 交给系统保存框（SAF picker），并在 finally 里删掉
   *     cacheDir/tmp_backup.zip —— 没有「先写到固定路径、再用 mode=webdav 上传」的入口；
   *   - 上游 backupLocked 依赖的 BackupRestoreLock、LocalConfig.lastBackup 本端也没有；
   *   - 上传那一半（AppWebDav.backUpWebDav(zipFileName)）本端同样未移植。
   * 用 exportZip 冒充 webdav 备份会弹保存框、且 ZIP 随即被删，属于行为替身，不做。
   */
  async backup(): Promise<void> {
    throw new Error('WebDavBackupRepository.backup: 缺 Backup.backupLocked 执行面 —— 本端 '
      + 'help/storage/Backup.ets 只有 buildBackupPlan/BackupExporter.exportZip（走系统保存框且 ZIP 在 '
      + 'finally 内删除），没有「写固定路径 + mode=webdav 上传」的入口；同时缺 AppWebDav.backUpWebDav、'
      + 'BackupRestoreLock、LocalConfig.lastBackup');
  }

  /**
   * 上游 override suspend fun getBackupNames(): List<String>
   *   = AppWebDav.getBackupNames()：WebDav(rootWebDavUrl).listFiles() → AlphanumComparator 排序取反 →
   *     只留 displayName 以 "backup" 开头的。
   *
   * 缺 WebDav.listFiles()：它要 PROPFIND Depth:1 + 解析 multistatus XML；@ohos.net.http 的
   * RequestMethod 枚举没有 PROPFIND（SDK 26.0.0 @ohos.net.http.d.ts RequestMethod 只有
   * OPTIONS/GET/HEAD/POST/PUT/DELETE/TRACE/CONNECT/PATCH），本端 help/http/OhosHttpEngine 的
   * toOhosMethod 对未知方法回落到 GET，发出去会被服务端当成 GET，拿不到目录清单。
   * 不按日期猜文件名、不返回空列表冒充「云端没有备份」。
   */
  async getBackupNames(): Promise<string[]> {
    throw new Error('WebDavBackupRepository.getBackupNames: 缺 WebDav.listFiles()（PROPFIND Depth:1）—— '
      + '@ohos.net.http 无 PROPFIND 方法，无法列出云端备份；不用猜测文件名或空列表冒充');
  }

  /**
   * 上游 override suspend fun getLatestBackup(): WebDavBackup?
   *   = AppWebDav.lastBackUp().getOrThrow()?.let { WebDavBackup(it.displayName, it.lastModify) }。
   *
   * getOrThrow 语义：lastBackUp 内部 runCatching 的异常在这里重新抛出（本端同样抛出，不吞）。
   * 卡点与 getBackupNames 相同（listFiles），接线时只需补这两行映射：
   *   new WebDavBackup(file.displayName, file.lastModify)
   */
  async getLatestBackup(): Promise<WebDavBackup | null> {
    throw new Error('WebDavBackupRepository.getLatestBackup: 缺 AppWebDav.lastBackUp 与 '
      + 'WebDav.listFiles()（PROPFIND Depth:1）—— 无法枚举云端备份，也就无从取 lastModify 最大者');
  }

  /**
   * 上游 override suspend fun restore(name: String) = AppWebDav.restoreWebDav(name)。
   *
   * 破坏性操作的确认语义照上游，不放宽也不加码：仓储层**没有**二次确认（上游
   * AppWebDav.restoreWebDav 内部直接下载→删本地 backup 目录→解压→Restore.restoreUnzipped），
   * 确认对话框在 UI 层（HomeScreen.kt:1350 用 R.string.restore_confirmation「确认恢复吗？」；
   * BackupConfigViewModel.kt:347 在页面确认后直接调 usecase.restore）。所以本方法签名就是上游的 (name: String)，
   * 不增加 force/skipConfirm 之类放行参数，也不在仓储里弹确认。
   *
   * 缺的是一条完整的恢复执行链，缺任一环都不能"做一半"：
   *   - WebDav.downloadTo(target)：本端 WebDav 只有 download() 返回字节，没有落盘入口；
   *   - Restore.restoreUnzipped(dir)：本端 help/storage/Restore.ets 只有 buildRestorePlan /
   *     RestoreDataParser / 阅读记录归一，没有把解压结果写回数据库的执行面；
   *   - BackupRestoreLock（恢复期间互斥）、LocalConfig.lastBackup（恢复后置为当前时刻）；
   *   - Backup.backupPath / Backup.zipFilePath 在 WebDav 层的可见入口（本端为 Backup.ets 内部常量）。
   * 抛错发生在任何本地写入之前（fail-closed），不会出现「删了本地备份目录却没恢复成功」。
   */
  async restore(name: string): Promise<void> {
    throw new Error('WebDavBackupRepository.restore(' + name + '): 缺恢复执行链 —— 缺 WebDav.downloadTo、'
      + 'Restore.restoreUnzipped 执行入口（本端 Restore 只有计划/解析）、BackupRestoreLock 与 '
      + 'LocalConfig.lastBackup；破坏性操作未实现前先抛错，不静默跳过、不做半套恢复');
  }
}
