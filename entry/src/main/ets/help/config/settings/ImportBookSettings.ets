/**
 * 上游 domain/model/settings/ImportBookSettings.kt（9 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 ImportBookSettingsRepository.kt 的
 * Preferences.toImportBookSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsInt, compatDsLong, compatDsStringOrNull
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';


export class ImportBookSettings {
  /** importBookPath */
  importBookPath: string | null = null;
  /** bookImportFileName */
  bookImportFileName: string | null = null;
  /** localBookImportSort */
  localBookImportSort: number = 0;
  /** remoteServerId */
  remoteServerId: number = 0;

  /**
   * 上游 Preferences.toImportBookSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): ImportBookSettings {
    const s: ImportBookSettings = new ImportBookSettings();
    s.importBookPath = compatDsStringOrNull(prefs, PreferKey.importBookPath);
    s.bookImportFileName = compatDsStringOrNull(prefs, PreferKey.bookImportFileName);
    s.localBookImportSort = compatDsInt(prefs, PreferKey.localBookImportSort, 0);
    s.remoteServerId = compatDsLong(prefs, PreferKey.remoteServerId, 0);
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.importBookPath, this.importBookPath);
    values.set(PreferKey.bookImportFileName, this.bookImportFileName);
    values.set(PreferKey.localBookImportSort, this.localBookImportSort);
    values.set(PreferKey.remoteServerId, this.remoteServerId);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): ImportBookSettings {
    const copy: ImportBookSettings = new ImportBookSettings();
    copy.importBookPath = this.importBookPath;
    copy.bookImportFileName = this.bookImportFileName;
    copy.localBookImportSort = this.localBookImportSort;
    copy.remoteServerId = this.remoteServerId;
    return copy;
  }
}
