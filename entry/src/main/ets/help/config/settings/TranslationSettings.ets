/**
 * 上游 domain/model/settings/TranslationSettings.kt（12 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 FeatureSettingsRepositories.kt 的
 * Preferences.toTranslationSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsInt, compatDsString
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';
import { TranslationConstants } from './TranslationConstants';


export class TranslationSettings {
  /** provider */
  provider: string = 'google';
  /** targetLanguage */
  targetLanguage: string = 'zh';
  /** maxCharsPerChunk */
  maxCharsPerChunk: number = 10000;
  /** concurrentChunks */
  concurrentChunks: number = 1;
  /** retryCount */
  retryCount: number = 2;

  /**
   * 上游 Preferences.toTranslationSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): TranslationSettings {
    const s: TranslationSettings = new TranslationSettings();
    const storedProvider: string = compatDsString(prefs, PreferKey.llmProvider, TranslationConstants.PROVIDER_GOOGLE);
    s.provider = storedProvider === TranslationConstants.PROVIDER_OPENAI
      ? TranslationConstants.PROVIDER_APP_AI
      : storedProvider;
    s.targetLanguage = compatDsString(prefs, PreferKey.llmTargetLanguage, 'zh');
    s.maxCharsPerChunk = compatDsInt(prefs, PreferKey.llmMaxCharsPerChunk, 10000);
    s.concurrentChunks = compatDsInt(prefs, PreferKey.llmConcurrentChunks, 1);
    s.retryCount = compatDsInt(prefs, PreferKey.llmRetryCount, 2);
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.llmProvider, this.provider);
    values.set(PreferKey.llmTargetLanguage, this.targetLanguage);
    values.set(PreferKey.llmMaxCharsPerChunk, this.maxCharsPerChunk);
    values.set(PreferKey.llmConcurrentChunks, this.concurrentChunks);
    values.set(PreferKey.llmRetryCount, this.retryCount);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): TranslationSettings {
    const copy: TranslationSettings = new TranslationSettings();
    copy.provider = this.provider;
    copy.targetLanguage = this.targetLanguage;
    copy.maxCharsPerChunk = this.maxCharsPerChunk;
    copy.concurrentChunks = this.concurrentChunks;
    copy.retryCount = this.retryCount;
    return copy;
  }
}
