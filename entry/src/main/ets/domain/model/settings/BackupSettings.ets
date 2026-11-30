/**
 * BackupSettings —— 上游 domain/model/settings/BackupSettings.kt（15 行）逐项复刻。
 *
 * data class -> 带只读字段与默认值构造参数的类；11 个字段的默认值逐个照抄。
 */
export class BackupSettings {
  readonly webDavUrl: string;
  readonly webDavAccount: string;
  readonly webDavPassword: string;
  readonly webDavDir: string;
  readonly webDavDeviceName: string;
  readonly syncBookProgress: boolean;
  readonly syncBookProgressPlus: boolean;
  readonly autoCheckNewBackup: boolean;
  readonly onlyLatestBackup: boolean;
  /** 上游 backupSyncMode: String = "both" */
  readonly backupSyncMode: string;
  readonly backupPath: string | null;

  constructor(webDavUrl: string = '', webDavAccount: string = '', webDavPassword: string = '',
    webDavDir: string = 'legado', webDavDeviceName: string = '', syncBookProgress: boolean = true,
    syncBookProgressPlus: boolean = false, autoCheckNewBackup: boolean = true,
    onlyLatestBackup: boolean = true, backupSyncMode: string = 'both',
    backupPath: string | null = null) {
    this.webDavUrl = webDavUrl;
    this.webDavAccount = webDavAccount;
    this.webDavPassword = webDavPassword;
    this.webDavDir = webDavDir;
    this.webDavDeviceName = webDavDeviceName;
    this.syncBookProgress = syncBookProgress;
    this.syncBookProgressPlus = syncBookProgressPlus;
    this.autoCheckNewBackup = autoCheckNewBackup;
    this.onlyLatestBackup = onlyLatestBackup;
    this.backupSyncMode = backupSyncMode;
    this.backupPath = backupPath;
  }
}
