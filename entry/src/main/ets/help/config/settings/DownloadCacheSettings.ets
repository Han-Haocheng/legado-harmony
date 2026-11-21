/**
 * 上游 domain/model/settings/DownloadCacheSettings.kt（13 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 FeatureSettingsRepositories.kt 的
 * Preferences.toDownloadCacheSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsInt, compatDsString
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';

/** 上游 BuildConfig.Cronet_Main_Version = 128.0.6613.40（gradle.properties CronetVersion）拼出的默认 UA */
export const DEFAULT_USER_AGENT: string = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.6613.40 Safari/537.36';

export class DownloadCacheSettings {
  /** bitmapCacheSize */
  bitmapCacheSize: number = 50;
  /** imageRetainNum */
  imageRetainNum: number = 0;
  /** preDownloadNum */
  preDownloadNum: number = 10;
  /** preDownloadNumPrev */
  preDownloadNumPrev: number = 0;
  /** threadCount */
  threadCount: number = 16;
  /** cacheBookThreadCount */
  cacheBookThreadCount: number = 16;
  /** userAgent */
  userAgent: string = '';
  /** cronetEnabled */
  cronetEnabled: boolean = false;

  /**
   * 上游 Preferences.toDownloadCacheSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): DownloadCacheSettings {
    const s: DownloadCacheSettings = new DownloadCacheSettings();
    s.bitmapCacheSize = compatDsInt(prefs, PreferKey.bitmapCacheSize, 50);
    s.imageRetainNum = compatDsInt(prefs, PreferKey.imageRetainNum, 0);
    s.preDownloadNum = compatDsInt(prefs, PreferKey.preDownloadNum, 10);
    s.preDownloadNumPrev = compatDsInt(prefs, PreferKey.preDownloadNumPrev, 0);
    s.threadCount = compatDsInt(prefs, PreferKey.threadCount, 16);
    s.cacheBookThreadCount = compatDsInt(prefs, PreferKey.cacheBookThreadCount, 16);
    const storedUserAgent: string = compatDsString(prefs, PreferKey.userAgent, '');
    s.userAgent = storedUserAgent.trim().length === 0 ? DEFAULT_USER_AGENT : storedUserAgent;
    s.cronetEnabled = compatDsBoolean(prefs, PreferKey.cronet, false);
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.bitmapCacheSize, this.bitmapCacheSize);
    values.set(PreferKey.imageRetainNum, this.imageRetainNum);
    values.set(PreferKey.preDownloadNum, this.preDownloadNum);
    values.set(PreferKey.preDownloadNumPrev, this.preDownloadNumPrev);
    values.set(PreferKey.threadCount, this.threadCount);
    values.set(PreferKey.cacheBookThreadCount, this.cacheBookThreadCount);
    values.set(PreferKey.userAgent, this.userAgent);
    values.set(PreferKey.cronet, this.cronetEnabled);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): DownloadCacheSettings {
    const copy: DownloadCacheSettings = new DownloadCacheSettings();
    copy.bitmapCacheSize = this.bitmapCacheSize;
    copy.imageRetainNum = this.imageRetainNum;
    copy.preDownloadNum = this.preDownloadNum;
    copy.preDownloadNumPrev = this.preDownloadNumPrev;
    copy.threadCount = this.threadCount;
    copy.cacheBookThreadCount = this.cacheBookThreadCount;
    copy.userAgent = this.userAgent;
    copy.cronetEnabled = this.cronetEnabled;
    return copy;
  }
}
