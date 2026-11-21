/**
 * 上游 domain/model/settings/LabSettings.kt（8 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 FeatureSettingsRepositories.kt 的
 * Preferences.toLabSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';


export class LabSettings {
  /** enabled */
  enabled: boolean = false;
  /** eInkDisplay */
  eInkDisplay: boolean = false;
  /** eyeProtection */
  eyeProtection: boolean = false;

  /**
   * 上游 Preferences.toLabSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): LabSettings {
    const s: LabSettings = new LabSettings();
    s.enabled = compatDsBoolean(prefs, PreferKey.labEnabled, false);
    s.eInkDisplay = compatDsBoolean(prefs, PreferKey.labEInkDisplay, false);
    s.eyeProtection = compatDsBoolean(prefs, PreferKey.labEyeProtection, false);
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.labEnabled, this.enabled);
    values.set(PreferKey.labEInkDisplay, this.eInkDisplay);
    values.set(PreferKey.labEyeProtection, this.eyeProtection);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): LabSettings {
    const copy: LabSettings = new LabSettings();
    copy.enabled = this.enabled;
    copy.eInkDisplay = this.eInkDisplay;
    copy.eyeProtection = this.eyeProtection;
    return copy;
  }
}
