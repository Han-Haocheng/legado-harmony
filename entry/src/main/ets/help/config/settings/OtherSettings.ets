/**
 * 上游 domain/model/settings/OtherSettings.kt（33 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 FeatureSettingsRepositories.kt 的
 * Preferences.toOtherSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsInt, compatDsString, compatDsStringOrNull
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';


export class OtherSettings {
  /** updateToVariant */
  updateToVariant: string = 'official_version';
  /** updateEndpoint */
  updateEndpoint: string = 'auto';
  /** autoCheckUpdateOnStart */
  autoCheckUpdateOnStart: boolean = true;
  /** webServiceAutoStart */
  webServiceAutoStart: boolean = false;
  /** autoRefresh */
  autoRefresh: boolean = false;
  /** defaultToRead */
  defaultToRead: boolean = false;
  /** notificationsPost */
  notificationsPost: boolean = true;
  /** ignoreBatteryPermission */
  ignoreBatteryPermission: boolean = true;
  /** firebaseEnable */
  firebaseEnable: boolean = true;
  /** defaultBookTreeUri */
  defaultBookTreeUri: string | null = null;
  /** antiAlias */
  antiAlias: boolean = false;
  /** replaceEnableDefault */
  replaceEnableDefault: boolean = true;
  /** autoClearExpired */
  autoClearExpired: boolean = true;
  /** showAddToShelfAlert */
  showAddToShelfAlert: boolean = true;
  /** showMangaUi */
  showMangaUi: boolean = true;
  /** webServiceWakeLock */
  webServiceWakeLock: boolean = false;
  /** sourceEditMaxLine */
  sourceEditMaxLine: number = 2147483647;
  /** webPort */
  webPort: number = 1122;
  /** processText */
  processText: boolean = true;
  /** recordLog */
  recordLog: boolean = false;
  /** recordHeapDump */
  recordHeapDump: boolean = false;
  /** audioPlayUseWakeLock */
  audioPlayUseWakeLock: boolean = false;
  /** importKeepName */
  importKeepName: boolean = false;
  /** importKeepGroup */
  importKeepGroup: boolean = false;
  /** importKeepEnable */
  importKeepEnable: boolean = false;
  /** fontSort */
  fontSort: number = 0;
  /** blockSourceBrowser */
  blockSourceBrowser: boolean = false;

  /**
   * 上游 Preferences.toOtherSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): OtherSettings {
    const s: OtherSettings = new OtherSettings();
    s.updateToVariant = compatDsString(prefs, PreferKey.updateToVariant, 'official_version');
    s.updateEndpoint = compatDsString(prefs, PreferKey.updateEndpoint, 'auto');
    s.autoCheckUpdateOnStart = compatDsBoolean(prefs, PreferKey.autoCheckUpdateOnStart, true);
    s.webServiceAutoStart = compatDsBoolean(prefs, PreferKey.webServiceAutoStart, false);
    s.autoRefresh = compatDsBoolean(prefs, PreferKey.autoRefresh, false);
    s.defaultToRead = compatDsBoolean(prefs, PreferKey.defaultToRead, false);
    s.notificationsPost = compatDsBoolean(prefs, PreferKey.notificationsPost, true);
    s.ignoreBatteryPermission = compatDsBoolean(prefs, PreferKey.ignoreBatteryPermission, true);
    s.firebaseEnable = compatDsBoolean(prefs, PreferKey.firebaseEnable, true);
    s.defaultBookTreeUri = compatDsStringOrNull(prefs, PreferKey.defaultBookTreeUri);
    s.antiAlias = compatDsBoolean(prefs, PreferKey.antiAlias, false);
    s.replaceEnableDefault = compatDsBoolean(prefs, PreferKey.replaceEnableDefault, true);
    s.autoClearExpired = compatDsBoolean(prefs, PreferKey.autoClearExpired, true);
    s.showAddToShelfAlert = compatDsBoolean(prefs, PreferKey.showAddToShelfAlert, true);
    s.showMangaUi = compatDsBoolean(prefs, PreferKey.showMangaUi, true);
    s.webServiceWakeLock = compatDsBoolean(prefs, PreferKey.webServiceWakeLock, false);
    const rawSourceEditMaxLine: number = compatDsInt(prefs, PreferKey.sourceEditMaxLine, 2147483647);
    s.sourceEditMaxLine = rawSourceEditMaxLine >= 10 ? rawSourceEditMaxLine : 2147483647;
    s.webPort = compatDsInt(prefs, PreferKey.webPort, 1122);
    s.processText = compatDsBoolean(prefs, PreferKey.processText, true);
    s.recordLog = compatDsBoolean(prefs, PreferKey.recordLog, false);
    s.recordHeapDump = compatDsBoolean(prefs, PreferKey.recordHeapDump, false);
    s.audioPlayUseWakeLock = compatDsBoolean(prefs, PreferKey.audioPlayWakeLock, false);
    s.importKeepName = compatDsBoolean(prefs, PreferKey.importKeepName, false);
    s.importKeepGroup = compatDsBoolean(prefs, PreferKey.importKeepGroup, false);
    s.importKeepEnable = compatDsBoolean(prefs, PreferKey.importKeepEnable, false);
    s.fontSort = compatDsInt(prefs, PreferKey.fontSort, 0);
    s.blockSourceBrowser = compatDsBoolean(prefs, PreferKey.blockSourceBrowser, false);
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.updateToVariant, this.updateToVariant);
    values.set(PreferKey.updateEndpoint, this.updateEndpoint);
    values.set(PreferKey.autoCheckUpdateOnStart, this.autoCheckUpdateOnStart);
    values.set(PreferKey.webServiceAutoStart, this.webServiceAutoStart);
    values.set(PreferKey.autoRefresh, this.autoRefresh);
    values.set(PreferKey.defaultToRead, this.defaultToRead);
    values.set(PreferKey.notificationsPost, this.notificationsPost);
    values.set(PreferKey.ignoreBatteryPermission, this.ignoreBatteryPermission);
    values.set(PreferKey.firebaseEnable, this.firebaseEnable);
    values.set(PreferKey.defaultBookTreeUri, this.defaultBookTreeUri);
    values.set(PreferKey.antiAlias, this.antiAlias);
    values.set(PreferKey.replaceEnableDefault, this.replaceEnableDefault);
    values.set(PreferKey.autoClearExpired, this.autoClearExpired);
    values.set(PreferKey.showAddToShelfAlert, this.showAddToShelfAlert);
    values.set(PreferKey.showMangaUi, this.showMangaUi);
    values.set(PreferKey.webServiceWakeLock, this.webServiceWakeLock);
    values.set(PreferKey.sourceEditMaxLine, this.sourceEditMaxLine);
    values.set(PreferKey.webPort, this.webPort);
    values.set(PreferKey.processText, this.processText);
    values.set(PreferKey.recordLog, this.recordLog);
    values.set(PreferKey.recordHeapDump, this.recordHeapDump);
    values.set(PreferKey.audioPlayWakeLock, this.audioPlayUseWakeLock);
    values.set(PreferKey.importKeepName, this.importKeepName);
    values.set(PreferKey.importKeepGroup, this.importKeepGroup);
    values.set(PreferKey.importKeepEnable, this.importKeepEnable);
    values.set(PreferKey.fontSort, this.fontSort);
    values.set(PreferKey.blockSourceBrowser, this.blockSourceBrowser);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): OtherSettings {
    const copy: OtherSettings = new OtherSettings();
    copy.updateToVariant = this.updateToVariant;
    copy.updateEndpoint = this.updateEndpoint;
    copy.autoCheckUpdateOnStart = this.autoCheckUpdateOnStart;
    copy.webServiceAutoStart = this.webServiceAutoStart;
    copy.autoRefresh = this.autoRefresh;
    copy.defaultToRead = this.defaultToRead;
    copy.notificationsPost = this.notificationsPost;
    copy.ignoreBatteryPermission = this.ignoreBatteryPermission;
    copy.firebaseEnable = this.firebaseEnable;
    copy.defaultBookTreeUri = this.defaultBookTreeUri;
    copy.antiAlias = this.antiAlias;
    copy.replaceEnableDefault = this.replaceEnableDefault;
    copy.autoClearExpired = this.autoClearExpired;
    copy.showAddToShelfAlert = this.showAddToShelfAlert;
    copy.showMangaUi = this.showMangaUi;
    copy.webServiceWakeLock = this.webServiceWakeLock;
    copy.sourceEditMaxLine = this.sourceEditMaxLine;
    copy.webPort = this.webPort;
    copy.processText = this.processText;
    copy.recordLog = this.recordLog;
    copy.recordHeapDump = this.recordHeapDump;
    copy.audioPlayUseWakeLock = this.audioPlayUseWakeLock;
    copy.importKeepName = this.importKeepName;
    copy.importKeepGroup = this.importKeepGroup;
    copy.importKeepEnable = this.importKeepEnable;
    copy.fontSort = this.fontSort;
    copy.blockSourceBrowser = this.blockSourceBrowser;
    return copy;
  }
}
