/**
 * 上游 domain/model/settings/BookExportSettings.kt（18 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 BookExportSettingsRepository.kt 的
 * Preferences.toBookExportSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsInt, compatDsString, compatDsStringOrNull
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';
import { MangaExportFormat } from './SettingsEnums';


export class BookExportSettings {
  /** bookExportFileName */
  bookExportFileName: string | null = null;
  /** episodeExportFileName */
  episodeExportFileName: string = '';
  /** exportCharset */
  exportCharset: string = 'UTF-8';
  /** exportUseReplace */
  exportUseReplace: boolean = true;
  /** exportToWebDav */
  exportToWebDav: boolean = false;
  /** exportNoChapterName */
  exportNoChapterName: boolean = false;
  /** enableCustomExport */
  enableCustomExport: boolean = false;
  /** exportType */
  exportType: number = 0;
  /** exportPictureFile */
  exportPictureFile: boolean = false;
  /** parallelExportBook */
  parallelExportBook: boolean = false;
  /** mangaExportFormat */
  mangaExportFormat: string = 'cbz';

  /**
   * 上游 Preferences.toBookExportSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): BookExportSettings {
    const s: BookExportSettings = new BookExportSettings();
    s.bookExportFileName = compatDsStringOrNull(prefs, PreferKey.bookExportFileName);
    s.episodeExportFileName = compatDsString(prefs, PreferKey.episodeExportFileName, '');
    s.exportCharset = compatDsString(prefs, PreferKey.exportCharset, 'UTF-8');
    s.exportUseReplace = compatDsBoolean(prefs, PreferKey.exportUseReplace, true);
    s.exportToWebDav = compatDsBoolean(prefs, PreferKey.exportToWebDav, false);
    s.exportNoChapterName = compatDsBoolean(prefs, PreferKey.exportNoChapterName, false);
    s.enableCustomExport = compatDsBoolean(prefs, PreferKey.enableCustomExport, false);
    s.exportType = compatDsInt(prefs, PreferKey.exportType, 0);
    s.exportPictureFile = compatDsBoolean(prefs, PreferKey.exportPictureFile, false);
    s.parallelExportBook = compatDsBoolean(prefs, PreferKey.parallelExportBook, false);
    s.mangaExportFormat = MangaExportFormat.fromValue(compatDsStringOrNull(prefs, PreferKey.mangaExportFormat));
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.bookExportFileName, this.bookExportFileName);
    values.set(PreferKey.episodeExportFileName, this.episodeExportFileName);
    values.set(PreferKey.exportCharset, this.exportCharset);
    values.set(PreferKey.exportUseReplace, this.exportUseReplace);
    values.set(PreferKey.exportToWebDav, this.exportToWebDav);
    values.set(PreferKey.exportNoChapterName, this.exportNoChapterName);
    values.set(PreferKey.enableCustomExport, this.enableCustomExport);
    values.set(PreferKey.exportType, this.exportType);
    values.set(PreferKey.exportPictureFile, this.exportPictureFile);
    values.set(PreferKey.parallelExportBook, this.parallelExportBook);
    values.set(PreferKey.mangaExportFormat, this.mangaExportFormat);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): BookExportSettings {
    const copy: BookExportSettings = new BookExportSettings();
    copy.bookExportFileName = this.bookExportFileName;
    copy.episodeExportFileName = this.episodeExportFileName;
    copy.exportCharset = this.exportCharset;
    copy.exportUseReplace = this.exportUseReplace;
    copy.exportToWebDav = this.exportToWebDav;
    copy.exportNoChapterName = this.exportNoChapterName;
    copy.enableCustomExport = this.enableCustomExport;
    copy.exportType = this.exportType;
    copy.exportPictureFile = this.exportPictureFile;
    copy.parallelExportBook = this.parallelExportBook;
    copy.mangaExportFormat = this.mangaExportFormat;
    return copy;
  }
}
