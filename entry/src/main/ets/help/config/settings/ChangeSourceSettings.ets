/**
 * 上游 domain/model/settings/ChangeSourceSettings.kt（33 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 ChangeSourceSettingsRepository.kt 的
 * Preferences.toChangeSourceSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsString
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { LocalPreferenceKeys } from '../../../constant/LocalPreferenceKeys';


export class ChangeSourceSettings {
  /** searchScope */
  searchScope: string = '';
  /** checkAuthor */
  checkAuthor: boolean = false;
  /** loadInfo */
  loadInfo: boolean = false;
  /** loadToc */
  loadToc: boolean = false;
  /** loadWordCount */
  loadWordCount: boolean = false;
  /** migrateChapters */
  migrateChapters: boolean = true;
  /** migrateReadingProgress */
  migrateReadingProgress: boolean = true;
  /** migrateGroup */
  migrateGroup: boolean = true;
  /** migrateCover */
  migrateCover: boolean = true;
  /** migrateCategory */
  migrateCategory: boolean = true;
  /** migrateRemark */
  migrateRemark: boolean = true;
  /** migrateAuthor */
  migrateAuthor: boolean = true;
  /** migrateReadConfig */
  migrateReadConfig: boolean = true;
  /** deleteDownloadedChapters */
  deleteDownloadedChapters: boolean = false;

  /**
   * 上游 Preferences.toChangeSourceSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): ChangeSourceSettings {
    const s: ChangeSourceSettings = new ChangeSourceSettings();
    s.searchScope = compatDsString(prefs, LocalPreferenceKeys.CHANGE_SOURCE_SEARCH_SCOPE, '');
    s.checkAuthor = compatDsBoolean(prefs, LocalPreferenceKeys.CHANGE_SOURCE_CHECK_AUTHOR, false);
    s.loadInfo = compatDsBoolean(prefs, LocalPreferenceKeys.CHANGE_SOURCE_LOAD_INFO, false);
    s.loadToc = compatDsBoolean(prefs, LocalPreferenceKeys.CHANGE_SOURCE_LOAD_TOC, false);
    s.loadWordCount = compatDsBoolean(prefs, LocalPreferenceKeys.CHANGE_SOURCE_LOAD_WORD_COUNT, false);
    s.migrateChapters = compatDsBoolean(prefs, 'migrateChapters', true);
    s.migrateReadingProgress = compatDsBoolean(prefs, 'migrateReadingProgress', true);
    s.migrateGroup = compatDsBoolean(prefs, 'migrateGroup', true);
    s.migrateCover = compatDsBoolean(prefs, 'migrateCover', true);
    s.migrateCategory = compatDsBoolean(prefs, 'migrateCategory', true);
    s.migrateRemark = compatDsBoolean(prefs, 'migrateRemark', true);
    s.migrateAuthor = compatDsBoolean(prefs, 'migrateAuthor', true);
    s.migrateReadConfig = compatDsBoolean(prefs, 'migrateReadConfig', true);
    s.deleteDownloadedChapters = compatDsBoolean(prefs, 'deleteDownloadedChapters', false);
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(LocalPreferenceKeys.CHANGE_SOURCE_SEARCH_SCOPE, this.searchScope);
    values.set(LocalPreferenceKeys.CHANGE_SOURCE_CHECK_AUTHOR, this.checkAuthor);
    values.set(LocalPreferenceKeys.CHANGE_SOURCE_LOAD_INFO, this.loadInfo);
    values.set(LocalPreferenceKeys.CHANGE_SOURCE_LOAD_TOC, this.loadToc);
    values.set(LocalPreferenceKeys.CHANGE_SOURCE_LOAD_WORD_COUNT, this.loadWordCount);
    values.set('migrateChapters', this.migrateChapters);
    values.set('migrateReadingProgress', this.migrateReadingProgress);
    values.set('migrateGroup', this.migrateGroup);
    values.set('migrateCover', this.migrateCover);
    values.set('migrateCategory', this.migrateCategory);
    values.set('migrateRemark', this.migrateRemark);
    values.set('migrateAuthor', this.migrateAuthor);
    values.set('migrateReadConfig', this.migrateReadConfig);
    values.set('deleteDownloadedChapters', this.deleteDownloadedChapters);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): ChangeSourceSettings {
    const copy: ChangeSourceSettings = new ChangeSourceSettings();
    copy.searchScope = this.searchScope;
    copy.checkAuthor = this.checkAuthor;
    copy.loadInfo = this.loadInfo;
    copy.loadToc = this.loadToc;
    copy.loadWordCount = this.loadWordCount;
    copy.migrateChapters = this.migrateChapters;
    copy.migrateReadingProgress = this.migrateReadingProgress;
    copy.migrateGroup = this.migrateGroup;
    copy.migrateCover = this.migrateCover;
    copy.migrateCategory = this.migrateCategory;
    copy.migrateRemark = this.migrateRemark;
    copy.migrateAuthor = this.migrateAuthor;
    copy.migrateReadConfig = this.migrateReadConfig;
    copy.deleteDownloadedChapters = this.deleteDownloadedChapters;
    return copy;
  }
}
