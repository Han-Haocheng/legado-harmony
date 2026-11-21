/**
 * 上游 domain/model/settings/HomepageSettings.kt（6 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 HomepageSettingsRepository.kt 的
 * Preferences.toHomepageSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * 上游缺失的映射（本类上游没有 toPrefMap）。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsString
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';


export class HomepageSettings {
  /** hiddenSourceUrlsJson */
  hiddenSourceUrlsJson: string = '';

  /**
   * 上游 Preferences.toHomepageSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): HomepageSettings {
    const s: HomepageSettings = new HomepageSettings();
    s.hiddenSourceUrlsJson = compatDsString(prefs, 'homepageSourceHidden', '');
    return s;
  }

  /**
   * 上游 （无）：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set('homepageSourceHidden', this.hiddenSourceUrlsJson);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): HomepageSettings {
    const copy: HomepageSettings = new HomepageSettings();
    copy.hiddenSourceUrlsJson = this.hiddenSourceUrlsJson;
    return copy;
  }
}
