/**
 * 上游 domain/model/settings/CoverSettings.kt（27 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 FeatureSettingsRepositories.kt 的
 * Preferences.toCoverSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsInt, compatDsString
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';


export class CoverSettings {
  /** loadOnlyOnWifi */
  loadOnlyOnWifi: boolean = false;
  /** useDefaultCover */
  useDefaultCover: boolean = false;
  /** 限制封面比例：开启（默认）时搜索/发现/详情页封面固定 5:7， 关闭后按原图宽高比自适应（书架、网格等其他布局不受影响）。 / */
  restrictCoverRatio: boolean = true;
  /** showShadow */
  showShadow: boolean = false;
  /** showStroke */
  showStroke: boolean = true;
  /** useDefaultColor */
  useDefaultColor: boolean = true;
  /** textColor */
  textColor: number = -16777216;
  /** shadowColor */
  shadowColor: number = -16777216;
  /** showName */
  showName: boolean = true;
  /** showAuthor */
  showAuthor: boolean = true;
  /** textColorDark */
  textColorDark: number = -1;
  /** shadowColorDark */
  shadowColorDark: number = -1;
  /** showNameDark */
  showNameDark: boolean = true;
  /** showAuthorDark */
  showAuthorDark: boolean = true;
  /** infoOrientation */
  infoOrientation: string = '0';
  /** exploreFilterState */
  exploreFilterState: number = 0;
  /** defaultCover */
  defaultCover: string = '';
  /** defaultCoverDark */
  defaultCoverDark: string = '';

  /**
   * 上游 Preferences.toCoverSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): CoverSettings {
    const s: CoverSettings = new CoverSettings();
    s.loadOnlyOnWifi = compatDsBoolean(prefs, PreferKey.loadCoverOnlyWifi, false);
    s.useDefaultCover = compatDsBoolean(prefs, PreferKey.useDefaultCover, false);
    s.restrictCoverRatio = compatDsBoolean(prefs, PreferKey.coverRestrictRatio, true);
    s.showShadow = compatDsBoolean(prefs, PreferKey.coverShowShadow, false);
    s.showStroke = compatDsBoolean(prefs, PreferKey.coverShowStroke, true);
    s.useDefaultColor = compatDsBoolean(prefs, PreferKey.coverDefaultColor, true);
    s.textColor = compatDsInt(prefs, PreferKey.coverTextColor, -16777216);
    s.shadowColor = compatDsInt(prefs, PreferKey.coverShadowColor, -16777216);
    s.showName = compatDsBoolean(prefs, PreferKey.coverShowName, true);
    s.showAuthor = compatDsBoolean(prefs, PreferKey.coverShowAuthor, true);
    s.textColorDark = compatDsInt(prefs, PreferKey.coverTextColorN, -1);
    s.shadowColorDark = compatDsInt(prefs, PreferKey.coverShadowColorN, -1);
    s.showNameDark = compatDsBoolean(prefs, PreferKey.coverShowNameN, true);
    s.showAuthorDark = compatDsBoolean(prefs, PreferKey.coverShowAuthorN, true);
    s.infoOrientation = compatDsString(prefs, PreferKey.coverInfoOrientation, '0');
    s.exploreFilterState = compatDsInt(prefs, PreferKey.exploreFilterState, 0);
    s.defaultCover = compatDsString(prefs, PreferKey.defaultCover, '');
    s.defaultCoverDark = compatDsString(prefs, PreferKey.defaultCoverDark, '');
    return s;
  }

  /**
   * 上游 toPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.loadCoverOnlyWifi, this.loadOnlyOnWifi);
    values.set(PreferKey.useDefaultCover, this.useDefaultCover);
    values.set(PreferKey.coverRestrictRatio, this.restrictCoverRatio);
    values.set(PreferKey.coverShowShadow, this.showShadow);
    values.set(PreferKey.coverShowStroke, this.showStroke);
    values.set(PreferKey.coverDefaultColor, this.useDefaultColor);
    values.set(PreferKey.coverTextColor, this.textColor);
    values.set(PreferKey.coverShadowColor, this.shadowColor);
    values.set(PreferKey.coverShowName, this.showName);
    values.set(PreferKey.coverShowAuthor, this.showAuthor);
    values.set(PreferKey.coverTextColorN, this.textColorDark);
    values.set(PreferKey.coverShadowColorN, this.shadowColorDark);
    values.set(PreferKey.coverShowNameN, this.showNameDark);
    values.set(PreferKey.coverShowAuthorN, this.showAuthorDark);
    values.set(PreferKey.coverInfoOrientation, this.infoOrientation);
    values.set(PreferKey.exploreFilterState, this.exploreFilterState);
    values.set(PreferKey.defaultCover, this.defaultCover);
    values.set(PreferKey.defaultCoverDark, this.defaultCoverDark);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): CoverSettings {
    const copy: CoverSettings = new CoverSettings();
    copy.loadOnlyOnWifi = this.loadOnlyOnWifi;
    copy.useDefaultCover = this.useDefaultCover;
    copy.restrictCoverRatio = this.restrictCoverRatio;
    copy.showShadow = this.showShadow;
    copy.showStroke = this.showStroke;
    copy.useDefaultColor = this.useDefaultColor;
    copy.textColor = this.textColor;
    copy.shadowColor = this.shadowColor;
    copy.showName = this.showName;
    copy.showAuthor = this.showAuthor;
    copy.textColorDark = this.textColorDark;
    copy.shadowColorDark = this.shadowColorDark;
    copy.showNameDark = this.showNameDark;
    copy.showAuthorDark = this.showAuthorDark;
    copy.infoOrientation = this.infoOrientation;
    copy.exploreFilterState = this.exploreFilterState;
    copy.defaultCover = this.defaultCover;
    copy.defaultCoverDark = this.defaultCoverDark;
    return copy;
  }
}
