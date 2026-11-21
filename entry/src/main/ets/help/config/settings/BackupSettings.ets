/**
 * 上游 domain/model/settings/BackupSettings.kt（16 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 FeatureSettingsRepositories.kt 的
 * Preferences.toBackupSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsString, compatDsStringOrNull
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';


export class BackupSettings {
  /** webDavUrl */
  webDavUrl: string = '';
  /** webDavAccount */
  webDavAccount: string = '';
  /** webDavPassword */
  webDavPassword: string = '';
  /** webDavDir */
  webDavDir: string = 'legado';
  /** webDavDeviceName */
  webDavDeviceName: string = '';
  /** syncBookProgress */
  syncBookProgress: boolean = true;
  /** syncBookProgressPlus */
  syncBookProgressPlus: boolean = false;
  /** autoCheckNewBackup */
  autoCheckNewBackup: boolean = true;
  /** onlyLatestBackup */
  onlyLatestBackup: boolean = true;
  /** backupSyncMode */
  backupSyncMode: string = 'both';
  /** backupPath */
  backupPath: string | null = null;

  /**
   * 上游 Preferences.toBackupSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): BackupSettings {
    const s: BackupSettings = new BackupSettings();
    s.webDavUrl = compatDsString(prefs, PreferKey.webDavUrl, '');
    s.webDavAccount = compatDsString(prefs, PreferKey.webDavAccount, '');
    s.webDavPassword = compatDsString(prefs, PreferKey.webDavPassword, '');
    s.webDavDir = compatDsString(prefs, PreferKey.webDavDir, 'legado');
    s.webDavDeviceName = compatDsString(prefs, PreferKey.webDavDeviceName, '');
    s.syncBookProgress = compatDsBoolean(prefs, PreferKey.syncBookProgress, true);
    s.syncBookProgressPlus = compatDsBoolean(prefs, PreferKey.syncBookProgressPlus, false);
    s.autoCheckNewBackup = compatDsBoolean(prefs, PreferKey.autoCheckNewBackup, true);
    s.onlyLatestBackup = compatDsBoolean(prefs, PreferKey.onlyLatestBackup, true);
    s.backupSyncMode = compatDsString(prefs, PreferKey.backupSyncMode, 'both');
    s.backupPath = compatDsStringOrNull(prefs, PreferKey.backupPath);
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.webDavUrl, this.webDavUrl);
    values.set(PreferKey.webDavAccount, this.webDavAccount);
    values.set(PreferKey.webDavPassword, this.webDavPassword);
    values.set(PreferKey.webDavDir, this.webDavDir);
    values.set(PreferKey.webDavDeviceName, this.webDavDeviceName);
    values.set(PreferKey.syncBookProgress, this.syncBookProgress);
    values.set(PreferKey.syncBookProgressPlus, this.syncBookProgressPlus);
    values.set(PreferKey.autoCheckNewBackup, this.autoCheckNewBackup);
    values.set(PreferKey.onlyLatestBackup, this.onlyLatestBackup);
    values.set(PreferKey.backupSyncMode, this.backupSyncMode);
    values.set(PreferKey.backupPath, this.backupPath);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): BackupSettings {
    const copy: BackupSettings = new BackupSettings();
    copy.webDavUrl = this.webDavUrl;
    copy.webDavAccount = this.webDavAccount;
    copy.webDavPassword = this.webDavPassword;
    copy.webDavDir = this.webDavDir;
    copy.webDavDeviceName = this.webDavDeviceName;
    copy.syncBookProgress = this.syncBookProgress;
    copy.syncBookProgressPlus = this.syncBookProgressPlus;
    copy.autoCheckNewBackup = this.autoCheckNewBackup;
    copy.onlyLatestBackup = this.onlyLatestBackup;
    copy.backupSyncMode = this.backupSyncMode;
    copy.backupPath = this.backupPath;
    return copy;
  }
}
