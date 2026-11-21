/**
 * 上游 domain/model/settings/ThemeSettings.kt（120 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 FeatureSettingsRepositories.kt 的
 * Preferences.toThemeSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toGatewayPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsFloat, compatDsInt, compatDsString, compatDsStringOrNull
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';
import { LocalPreferenceKeys } from '../../../constant/LocalPreferenceKeys';


export class ThemeSettings {
  /** appTheme */
  appTheme: string = '0';
  /** useMiuixMonet */
  useMiuixMonet: boolean = false;
  /** isPureBlack */
  isPureBlack: boolean = false;
  /** paletteStyle */
  paletteStyle: string = 'tonalSpot';
  /** materialVersion */
  materialVersion: string = 'material3';
  /** customContrast */
  customContrast: string = 'Default';
  /** customMode */
  customMode: string = 'tonalSpot';
  /** appFontPath */
  appFontPath: string | null = null;
  /** customPrimary */
  customPrimary: number = 0;
  /** customNightPrimary */
  customNightPrimary: number = 0;
  /** enableDeepPersonalization */
  enableDeepPersonalization: boolean = false;
  /** themeColor */
  themeColor: number = 0;
  /** secondaryThemeColor */
  secondaryThemeColor: number = 0;
  /** primaryTextColor */
  primaryTextColor: number = 0;
  /** secondaryTextColor */
  secondaryTextColor: number = 0;
  /** themeBackgroundColor */
  themeBackgroundColor: number = 0;
  /** labelContainerColor */
  labelContainerColor: number = 0;
  /** themeColorNight */
  themeColorNight: number = 0;
  /** secondaryThemeColorNight */
  secondaryThemeColorNight: number = 0;
  /** primaryTextColorNight */
  primaryTextColorNight: number = 0;
  /** secondaryTextColorNight */
  secondaryTextColorNight: number = 0;
  /** themeBackgroundColorNight */
  themeBackgroundColorNight: number = 0;
  /** labelContainerColorNight */
  labelContainerColorNight: number = 0;
  /** containerOpacity */
  containerOpacity: number = 100;
  /** overrideBaseCardCornerRadius */
  overrideBaseCardCornerRadius: boolean = false;
  /** baseCardCornerRadius */
  baseCardCornerRadius: number = 16;
  /** overrideBaseCardBorder */
  overrideBaseCardBorder: boolean = false;
  /** baseCardBorderWidth */
  baseCardBorderWidth: number = 1;
  /** baseCardBorderColor */
  baseCardBorderColor: number = 0;
  /** baseCardBorderColorNight */
  baseCardBorderColorNight: number = 0;
  /** disableSplicedColumnGroupCornerRadius */
  disableSplicedColumnGroupCornerRadius: boolean = false;
  /** topBarOpacity */
  topBarOpacity: number = 100;
  /** bottomBarOpacity */
  bottomBarOpacity: number = 100;
  /** enableBlur */
  enableBlur: boolean = false;
  /** enableProgressiveBlur */
  enableProgressiveBlur: boolean = false;
  /** topBarBlurRadius */
  topBarBlurRadius: number = 24;
  /** bottomBarBlurRadius */
  bottomBarBlurRadius: number = 8;
  /** topBarBlurAlpha */
  topBarBlurAlpha: number = 73;
  /** bottomBarBlurAlpha */
  bottomBarBlurAlpha: number = 40;
  /** bottomBarLensRadius */
  bottomBarLensRadius: number = 24;
  /** useFlexibleTopAppBar */
  useFlexibleTopAppBar: boolean = true;
  /** topBarButtonStyle */
  topBarButtonStyle: string = 'tonal';
  /** mergeTopBarActions */
  mergeTopBarActions: boolean = false;
  /** mochiTopBarLiquidGlass */
  mochiTopBarLiquidGlass: boolean = true;
  /** mochiScrollEdgeBlurEnabled */
  mochiScrollEdgeBlurEnabled: boolean = true;
  /** miuixTopBarLiquidGlass */
  miuixTopBarLiquidGlass: boolean = false;
  /** bookInfoFollowCoverColor */
  bookInfoFollowCoverColor: boolean = true;
  /** bookInfoNetworkCoverBackground */
  bookInfoNetworkCoverBackground: string = 'on';
  /** bookInfoDefaultCoverBackground */
  bookInfoDefaultCoverBackground: string = 'on';
  /** bookInfoAuthorSearchFallback */
  bookInfoAuthorSearchFallback: boolean = false;
  /** bookInfoInputColor */
  bookInfoInputColor: number = 0;
  /** backgroundImageLight */
  backgroundImageLight: string | null = null;
  /** backgroundImageDark */
  backgroundImageDark: string | null = null;
  /** backgroundImageBlurring */
  backgroundImageBlurring: number = 0;
  /** backgroundImageDarkBlurring */
  backgroundImageDarkBlurring: number = 0;
  /** largeContainerBackgroundImageLight */
  largeContainerBackgroundImageLight: string | null = null;
  /** largeContainerBackgroundImageDark */
  largeContainerBackgroundImageDark: string | null = null;
  /** itemBackgroundImageLight */
  itemBackgroundImageLight: string | null = null;
  /** itemBackgroundImageDark */
  itemBackgroundImageDark: string | null = null;
  /** enableContainerBackgroundImage */
  enableContainerBackgroundImage: boolean = false;
  /** appColumnBackgroundOpacity */
  appColumnBackgroundOpacity: number = 100;
  /** glassCardBackgroundOpacity */
  glassCardBackgroundOpacity: number = 100;
  /** enableItemDivider */
  enableItemDivider: boolean = false;
  /** itemDividerWidth */
  itemDividerWidth: number = 1;
  /** itemDividerLength */
  itemDividerLength: number = 80;
  /** itemDividerColor */
  itemDividerColor: number = 0;
  /** eyeProtectionEnabled */
  eyeProtectionEnabled: boolean = false;
  /** colorTemperature */
  colorTemperature: number = 50;
  /** eyeProtectionAutoNight */
  eyeProtectionAutoNight: boolean = false;
  /** eyeProtectionSchedule */
  eyeProtectionSchedule: boolean = false;
  /** eyeProtectionStartTime */
  eyeProtectionStartTime: string = '22:00';
  /** eyeProtectionEndTime */
  eyeProtectionEndTime: string = '07:00';
  /** showRefactorTip */
  showRefactorTip: boolean = true;
  /** enableCustomTagColors */
  enableCustomTagColors: boolean = false;
  /** customTagColorsJson */
  customTagColorsJson: string | null = null;

  /**
   * 上游 Preferences.toThemeSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): ThemeSettings {
    const s: ThemeSettings = new ThemeSettings();
    s.appTheme = compatDsString(prefs, PreferKey.appTheme, '0');
    s.useMiuixMonet = compatDsBoolean(prefs, PreferKey.useMiuixMonet, false);
    s.isPureBlack = compatDsBoolean(prefs, PreferKey.pureBlack, false);
    s.paletteStyle = compatDsString(prefs, PreferKey.paletteStyle, 'tonalSpot');
    s.materialVersion = compatDsString(prefs, PreferKey.materialVersion, 'material3');
    s.customContrast = compatDsString(prefs, PreferKey.customContrast, 'Default');
    s.customMode = compatDsString(prefs, PreferKey.customMode, 'tonalSpot');
    s.appFontPath = compatDsStringOrNull(prefs, PreferKey.appFontPath);
    s.customPrimary = compatDsInt(prefs, PreferKey.cPrimary, 0);
    s.customNightPrimary = compatDsInt(prefs, PreferKey.cNPrimary, 0);
    s.enableDeepPersonalization = compatDsBoolean(prefs, PreferKey.enableDeepPersonalization, false);
    s.themeColor = compatDsInt(prefs, PreferKey.themeColor, 0);
    s.secondaryThemeColor = compatDsInt(prefs, PreferKey.secondaryThemeColor, 0);
    s.primaryTextColor = compatDsInt(prefs, PreferKey.primaryTextColor, 0);
    s.secondaryTextColor = compatDsInt(prefs, PreferKey.secondaryTextColor, 0);
    s.themeBackgroundColor = compatDsInt(prefs, PreferKey.themeBackgroundColor, 0);
    s.labelContainerColor = compatDsInt(prefs, PreferKey.labelContainerColor, 0);
    s.themeColorNight = compatDsInt(prefs, PreferKey.themeColorNight, 0);
    s.secondaryThemeColorNight = compatDsInt(prefs, PreferKey.secondaryThemeColorNight, 0);
    s.primaryTextColorNight = compatDsInt(prefs, PreferKey.primaryTextColorNight, 0);
    s.secondaryTextColorNight = compatDsInt(prefs, PreferKey.secondaryTextColorNight, 0);
    s.themeBackgroundColorNight = compatDsInt(prefs, PreferKey.themeBackgroundColorNight, 0);
    s.labelContainerColorNight = compatDsInt(prefs, PreferKey.labelContainerColorNight, 0);
    s.containerOpacity = compatDsInt(prefs, PreferKey.containerOpacity, 100);
    s.overrideBaseCardCornerRadius = compatDsBoolean(prefs, PreferKey.overrideBaseCardCornerRadius, false);
    s.baseCardCornerRadius = compatDsFloat(prefs, PreferKey.baseCardCornerRadius, 16);
    s.overrideBaseCardBorder = compatDsBoolean(prefs, PreferKey.overrideBaseCardBorder, false);
    s.baseCardBorderWidth = compatDsFloat(prefs, PreferKey.baseCardBorderWidth, 1);
    s.baseCardBorderColor = compatDsInt(prefs, PreferKey.baseCardBorderColor, 0);
    s.baseCardBorderColorNight = compatDsInt(prefs, PreferKey.baseCardBorderColorNight, 0);
    s.disableSplicedColumnGroupCornerRadius = compatDsBoolean(prefs, PreferKey.disableSplicedColumnGroupCornerRadius, false);
    s.topBarOpacity = compatDsInt(prefs, PreferKey.topBarOpacity, 100);
    s.bottomBarOpacity = compatDsInt(prefs, PreferKey.bottomBarOpacity, 100);
    s.enableBlur = compatDsBoolean(prefs, PreferKey.enableBlur, false);
    s.enableProgressiveBlur = compatDsBoolean(prefs, PreferKey.enableProgressiveBlur, false);
    s.topBarBlurRadius = compatDsInt(prefs, PreferKey.topBarBlurRadius, 24);
    s.bottomBarBlurRadius = compatDsInt(prefs, PreferKey.bottomBarBlurRadius, 8);
    s.topBarBlurAlpha = compatDsInt(prefs, PreferKey.topBarBlurAlpha, 73);
    s.bottomBarBlurAlpha = compatDsInt(prefs, PreferKey.bottomBarBlurAlpha, 40);
    s.bottomBarLensRadius = compatDsFloat(prefs, PreferKey.bottomBarLensRadius, 24);
    s.useFlexibleTopAppBar = compatDsBoolean(prefs, PreferKey.useFlexibleTopAppBar, true);
    s.topBarButtonStyle = compatDsString(prefs, PreferKey.topBarButtonStyle, 'tonal');
    s.mergeTopBarActions = compatDsBoolean(prefs, PreferKey.mergeTopBarActions, false);
    s.mochiTopBarLiquidGlass = compatDsBoolean(prefs, PreferKey.mochiTopBarLiquidGlass, true);
    s.mochiScrollEdgeBlurEnabled = compatDsBoolean(prefs, PreferKey.mochiScrollEdgeBlurEnabled, true);
    s.miuixTopBarLiquidGlass = compatDsBoolean(prefs, PreferKey.miuixTopBarLiquidGlass, false);
    s.bookInfoFollowCoverColor = compatDsBoolean(prefs, PreferKey.bookInfoFollowCoverColor, true);
    s.bookInfoNetworkCoverBackground = compatDsString(prefs, PreferKey.bookInfoNetworkCoverBackground, 'on');
    s.bookInfoDefaultCoverBackground = compatDsString(prefs, PreferKey.bookInfoDefaultCoverBackground, 'on');
    s.bookInfoAuthorSearchFallback = compatDsBoolean(prefs, PreferKey.bookInfoAuthorSearchFallback, false);
    s.bookInfoInputColor = compatDsInt(prefs, PreferKey.bookInfoInputColor, 0);
    s.backgroundImageLight = compatDsStringOrNull(prefs, PreferKey.bgImage);
    s.backgroundImageDark = compatDsStringOrNull(prefs, PreferKey.bgImageN);
    s.backgroundImageBlurring = compatDsInt(prefs, PreferKey.bgImageBlurring, 0);
    s.backgroundImageDarkBlurring = compatDsInt(prefs, PreferKey.bgImageNBlurring, 0);
    s.largeContainerBackgroundImageLight = compatDsStringOrNull(prefs, PreferKey.largeContainerBackgroundImageLight);
    s.largeContainerBackgroundImageDark = compatDsStringOrNull(prefs, PreferKey.largeContainerBackgroundImageDark);
    s.itemBackgroundImageLight = compatDsStringOrNull(prefs, PreferKey.itemBackgroundImageLight);
    s.itemBackgroundImageDark = compatDsStringOrNull(prefs, PreferKey.itemBackgroundImageDark);
    s.enableContainerBackgroundImage = compatDsBoolean(prefs, PreferKey.enableContainerBackgroundImage, false);
    s.appColumnBackgroundOpacity = compatDsInt(prefs, PreferKey.appColumnBackgroundOpacity, 100);
    s.glassCardBackgroundOpacity = compatDsInt(prefs, PreferKey.glassCardBackgroundOpacity, 100);
    s.enableItemDivider = compatDsBoolean(prefs, PreferKey.enableItemDivider, false);
    s.itemDividerWidth = compatDsFloat(prefs, PreferKey.itemDividerWidth, 1);
    s.itemDividerLength = compatDsFloat(prefs, PreferKey.itemDividerLength, 80);
    s.itemDividerColor = compatDsInt(prefs, PreferKey.itemDividerColor, 0);
    s.eyeProtectionEnabled = compatDsBoolean(prefs, PreferKey.eyeProtectionEnabled, false);
    s.colorTemperature = compatDsInt(prefs, PreferKey.colorTemperature, 50);
    s.eyeProtectionAutoNight = compatDsBoolean(prefs, PreferKey.eyeProtectionAutoNight, false);
    s.eyeProtectionSchedule = compatDsBoolean(prefs, PreferKey.eyeProtectionSchedule, false);
    s.eyeProtectionStartTime = compatDsString(prefs, PreferKey.eyeProtectionStartTime, '22:00');
    s.eyeProtectionEndTime = compatDsString(prefs, PreferKey.eyeProtectionEndTime, '07:00');
    s.showRefactorTip = compatDsBoolean(prefs, LocalPreferenceKeys.SHOW_THEME_REFACTOR_TIP, true);
    s.enableCustomTagColors = compatDsBoolean(prefs, PreferKey.enableCustomTagColors, false);
    s.customTagColorsJson = compatDsStringOrNull(prefs, PreferKey.customTagColors);
    return s;
  }

  /**
   * 上游 toGatewayPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.appTheme, this.appTheme);
    values.set(PreferKey.useMiuixMonet, this.useMiuixMonet);
    values.set(PreferKey.pureBlack, this.isPureBlack);
    values.set(PreferKey.paletteStyle, this.paletteStyle);
    values.set(PreferKey.materialVersion, this.materialVersion);
    values.set(PreferKey.customContrast, this.customContrast);
    values.set(PreferKey.appFontPath, this.appFontPath);
    values.set(PreferKey.cPrimary, this.customPrimary);
    values.set(PreferKey.cNPrimary, this.customNightPrimary);
    values.set(PreferKey.enableDeepPersonalization, this.enableDeepPersonalization);
    values.set(PreferKey.themeColor, this.themeColor);
    values.set(PreferKey.secondaryThemeColor, this.secondaryThemeColor);
    values.set(PreferKey.primaryTextColor, this.primaryTextColor);
    values.set(PreferKey.secondaryTextColor, this.secondaryTextColor);
    values.set(PreferKey.themeBackgroundColor, this.themeBackgroundColor);
    values.set(PreferKey.labelContainerColor, this.labelContainerColor);
    values.set(PreferKey.themeColorNight, this.themeColorNight);
    values.set(PreferKey.secondaryThemeColorNight, this.secondaryThemeColorNight);
    values.set(PreferKey.primaryTextColorNight, this.primaryTextColorNight);
    values.set(PreferKey.secondaryTextColorNight, this.secondaryTextColorNight);
    values.set(PreferKey.themeBackgroundColorNight, this.themeBackgroundColorNight);
    values.set(PreferKey.labelContainerColorNight, this.labelContainerColorNight);
    values.set(PreferKey.containerOpacity, this.containerOpacity);
    values.set(PreferKey.overrideBaseCardCornerRadius, this.overrideBaseCardCornerRadius);
    values.set(PreferKey.baseCardCornerRadius, this.baseCardCornerRadius);
    values.set(PreferKey.overrideBaseCardBorder, this.overrideBaseCardBorder);
    values.set(PreferKey.baseCardBorderWidth, this.baseCardBorderWidth);
    values.set(PreferKey.baseCardBorderColor, this.baseCardBorderColor);
    values.set(PreferKey.baseCardBorderColorNight, this.baseCardBorderColorNight);
    values.set(PreferKey.disableSplicedColumnGroupCornerRadius, this.disableSplicedColumnGroupCornerRadius);
    values.set(PreferKey.topBarOpacity, this.topBarOpacity);
    values.set(PreferKey.bottomBarOpacity, this.bottomBarOpacity);
    values.set(PreferKey.enableBlur, this.enableBlur);
    values.set(PreferKey.enableProgressiveBlur, this.enableProgressiveBlur);
    values.set(PreferKey.topBarBlurRadius, this.topBarBlurRadius);
    values.set(PreferKey.bottomBarBlurRadius, this.bottomBarBlurRadius);
    values.set(PreferKey.topBarBlurAlpha, this.topBarBlurAlpha);
    values.set(PreferKey.bottomBarBlurAlpha, this.bottomBarBlurAlpha);
    values.set(PreferKey.bottomBarLensRadius, this.bottomBarLensRadius);
    values.set(PreferKey.useFlexibleTopAppBar, this.useFlexibleTopAppBar);
    values.set(PreferKey.topBarButtonStyle, this.topBarButtonStyle);
    values.set(PreferKey.mergeTopBarActions, this.mergeTopBarActions);
    values.set(PreferKey.mochiTopBarLiquidGlass, this.mochiTopBarLiquidGlass);
    values.set(PreferKey.mochiScrollEdgeBlurEnabled, this.mochiScrollEdgeBlurEnabled);
    values.set(PreferKey.miuixTopBarLiquidGlass, this.miuixTopBarLiquidGlass);
    values.set(PreferKey.bookInfoFollowCoverColor, this.bookInfoFollowCoverColor);
    values.set(PreferKey.bookInfoNetworkCoverBackground, this.bookInfoNetworkCoverBackground);
    values.set(PreferKey.bookInfoDefaultCoverBackground, this.bookInfoDefaultCoverBackground);
    values.set(PreferKey.bookInfoAuthorSearchFallback, this.bookInfoAuthorSearchFallback);
    values.set(PreferKey.bgImage, this.backgroundImageLight);
    values.set(PreferKey.bgImageN, this.backgroundImageDark);
    values.set(PreferKey.bgImageBlurring, this.backgroundImageBlurring);
    values.set(PreferKey.bgImageNBlurring, this.backgroundImageDarkBlurring);
    values.set(PreferKey.largeContainerBackgroundImageLight, this.largeContainerBackgroundImageLight);
    values.set(PreferKey.largeContainerBackgroundImageDark, this.largeContainerBackgroundImageDark);
    values.set(PreferKey.itemBackgroundImageLight, this.itemBackgroundImageLight);
    values.set(PreferKey.itemBackgroundImageDark, this.itemBackgroundImageDark);
    values.set(PreferKey.enableContainerBackgroundImage, this.enableContainerBackgroundImage);
    values.set(PreferKey.appColumnBackgroundOpacity, this.appColumnBackgroundOpacity);
    values.set(PreferKey.glassCardBackgroundOpacity, this.glassCardBackgroundOpacity);
    values.set(PreferKey.enableItemDivider, this.enableItemDivider);
    values.set(PreferKey.itemDividerWidth, this.itemDividerWidth);
    values.set(PreferKey.itemDividerLength, this.itemDividerLength);
    values.set(PreferKey.itemDividerColor, this.itemDividerColor);
    values.set(PreferKey.eyeProtectionEnabled, this.eyeProtectionEnabled);
    values.set(PreferKey.colorTemperature, this.colorTemperature);
    values.set(PreferKey.eyeProtectionAutoNight, this.eyeProtectionAutoNight);
    values.set(PreferKey.eyeProtectionSchedule, this.eyeProtectionSchedule);
    values.set(PreferKey.eyeProtectionStartTime, this.eyeProtectionStartTime);
    values.set(PreferKey.eyeProtectionEndTime, this.eyeProtectionEndTime);
    values.set(LocalPreferenceKeys.SHOW_THEME_REFACTOR_TIP, this.showRefactorTip);
    values.set(PreferKey.enableCustomTagColors, this.enableCustomTagColors);
    values.set(PreferKey.customTagColors, this.customTagColorsJson);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): ThemeSettings {
    const copy: ThemeSettings = new ThemeSettings();
    copy.appTheme = this.appTheme;
    copy.useMiuixMonet = this.useMiuixMonet;
    copy.isPureBlack = this.isPureBlack;
    copy.paletteStyle = this.paletteStyle;
    copy.materialVersion = this.materialVersion;
    copy.customContrast = this.customContrast;
    copy.customMode = this.customMode;
    copy.appFontPath = this.appFontPath;
    copy.customPrimary = this.customPrimary;
    copy.customNightPrimary = this.customNightPrimary;
    copy.enableDeepPersonalization = this.enableDeepPersonalization;
    copy.themeColor = this.themeColor;
    copy.secondaryThemeColor = this.secondaryThemeColor;
    copy.primaryTextColor = this.primaryTextColor;
    copy.secondaryTextColor = this.secondaryTextColor;
    copy.themeBackgroundColor = this.themeBackgroundColor;
    copy.labelContainerColor = this.labelContainerColor;
    copy.themeColorNight = this.themeColorNight;
    copy.secondaryThemeColorNight = this.secondaryThemeColorNight;
    copy.primaryTextColorNight = this.primaryTextColorNight;
    copy.secondaryTextColorNight = this.secondaryTextColorNight;
    copy.themeBackgroundColorNight = this.themeBackgroundColorNight;
    copy.labelContainerColorNight = this.labelContainerColorNight;
    copy.containerOpacity = this.containerOpacity;
    copy.overrideBaseCardCornerRadius = this.overrideBaseCardCornerRadius;
    copy.baseCardCornerRadius = this.baseCardCornerRadius;
    copy.overrideBaseCardBorder = this.overrideBaseCardBorder;
    copy.baseCardBorderWidth = this.baseCardBorderWidth;
    copy.baseCardBorderColor = this.baseCardBorderColor;
    copy.baseCardBorderColorNight = this.baseCardBorderColorNight;
    copy.disableSplicedColumnGroupCornerRadius = this.disableSplicedColumnGroupCornerRadius;
    copy.topBarOpacity = this.topBarOpacity;
    copy.bottomBarOpacity = this.bottomBarOpacity;
    copy.enableBlur = this.enableBlur;
    copy.enableProgressiveBlur = this.enableProgressiveBlur;
    copy.topBarBlurRadius = this.topBarBlurRadius;
    copy.bottomBarBlurRadius = this.bottomBarBlurRadius;
    copy.topBarBlurAlpha = this.topBarBlurAlpha;
    copy.bottomBarBlurAlpha = this.bottomBarBlurAlpha;
    copy.bottomBarLensRadius = this.bottomBarLensRadius;
    copy.useFlexibleTopAppBar = this.useFlexibleTopAppBar;
    copy.topBarButtonStyle = this.topBarButtonStyle;
    copy.mergeTopBarActions = this.mergeTopBarActions;
    copy.mochiTopBarLiquidGlass = this.mochiTopBarLiquidGlass;
    copy.mochiScrollEdgeBlurEnabled = this.mochiScrollEdgeBlurEnabled;
    copy.miuixTopBarLiquidGlass = this.miuixTopBarLiquidGlass;
    copy.bookInfoFollowCoverColor = this.bookInfoFollowCoverColor;
    copy.bookInfoNetworkCoverBackground = this.bookInfoNetworkCoverBackground;
    copy.bookInfoDefaultCoverBackground = this.bookInfoDefaultCoverBackground;
    copy.bookInfoAuthorSearchFallback = this.bookInfoAuthorSearchFallback;
    copy.bookInfoInputColor = this.bookInfoInputColor;
    copy.backgroundImageLight = this.backgroundImageLight;
    copy.backgroundImageDark = this.backgroundImageDark;
    copy.backgroundImageBlurring = this.backgroundImageBlurring;
    copy.backgroundImageDarkBlurring = this.backgroundImageDarkBlurring;
    copy.largeContainerBackgroundImageLight = this.largeContainerBackgroundImageLight;
    copy.largeContainerBackgroundImageDark = this.largeContainerBackgroundImageDark;
    copy.itemBackgroundImageLight = this.itemBackgroundImageLight;
    copy.itemBackgroundImageDark = this.itemBackgroundImageDark;
    copy.enableContainerBackgroundImage = this.enableContainerBackgroundImage;
    copy.appColumnBackgroundOpacity = this.appColumnBackgroundOpacity;
    copy.glassCardBackgroundOpacity = this.glassCardBackgroundOpacity;
    copy.enableItemDivider = this.enableItemDivider;
    copy.itemDividerWidth = this.itemDividerWidth;
    copy.itemDividerLength = this.itemDividerLength;
    copy.itemDividerColor = this.itemDividerColor;
    copy.eyeProtectionEnabled = this.eyeProtectionEnabled;
    copy.colorTemperature = this.colorTemperature;
    copy.eyeProtectionAutoNight = this.eyeProtectionAutoNight;
    copy.eyeProtectionSchedule = this.eyeProtectionSchedule;
    copy.eyeProtectionStartTime = this.eyeProtectionStartTime;
    copy.eyeProtectionEndTime = this.eyeProtectionEndTime;
    copy.showRefactorTip = this.showRefactorTip;
    copy.enableCustomTagColors = this.enableCustomTagColors;
    copy.customTagColorsJson = this.customTagColorsJson;
    return copy;
  }
}
