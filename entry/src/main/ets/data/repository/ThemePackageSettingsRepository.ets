/**
 * 主题包设置仓储。上游：app/src/main/java/io/legado/app/data/repository/ThemePackageSettingsRepository.kt（284 行）。
 *
 * 1:1 面：exportCurrent 的 114 个字段读取（字段名、PreferKey 键、默认值逐条照抄）、
 * applyAndAwait 的整包写入，以及同文件扩展函数 ThemeExportData.toPreferenceValues()（114 条映射）。
 *
 * 形态差异（平台原因，不改语义）：
 *  1. 上游 AppConfigStore.getString/getInt/... 返回可空，本端走 help/config/ConfigPrefs 的 compatDs*；
 *  2. 上游 applyAndAwait 委托给扩展函数 toPreferenceValues()；ArkTS 无扩展函数，本文件导出
 *     themeExportToPreferenceValues(data) 承接同一函数（仍在上游同文件边界内，不挪进 domain/model）；
 *  3. exportCurrent 在网关里是 Promise（与同批 gateway 一致），上游是同步 fun；
 *  4. 本文件由 .tmp-work/gen-theme-package.mjs 从上游机械展开生成：遇到不认识的上游写法直接 throw，
 *     不做静默跳过；生成后核对「字段数 / 键名命中 PreferKey」两项。
 */
import { ThemePackageSettingsGateway } from '../../domain/gateway/ThemePackageSettingsGateway';
import { ThemeExportData } from '../../domain/model/settings/ThemeExportData';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigValue, compatDsBoolean, compatDsFloat, compatDsInt, compatDsString, compatDsStringOrNull } from '../../help/config/ConfigPrefs';
import { PreferKey } from '../../constant/PreferKey';

export class ThemePackageSettingsRepository implements ThemePackageSettingsGateway {
  /** 上游 override fun exportCurrent(): ThemeExportData */
  async exportCurrent(): Promise<ThemeExportData> {
    const data: ThemeExportData = new ThemeExportData();
    data.appTheme = compatDsString(AppConfigStore.preferences, PreferKey.appTheme, "0");
    data.themeMode = compatDsString(AppConfigStore.preferences, PreferKey.themeMode, "0");
    data.isPureBlack = compatDsBoolean(AppConfigStore.preferences, PreferKey.pureBlack, false);
    data.composeEngine = compatDsString(AppConfigStore.preferences, PreferKey.composeEngine, "material");
    data.paletteStyle = compatDsString(AppConfigStore.preferences, PreferKey.paletteStyle, "tonalSpot");
    data.materialVersion = compatDsString(AppConfigStore.preferences, PreferKey.materialVersion, "material3");
    data.customMode = compatDsString(AppConfigStore.preferences, PreferKey.customMode, "tonalSpot");
    data.customContrast = compatDsString(AppConfigStore.preferences, PreferKey.customContrast, "Default");
    data.launcherIcon = compatDsString(AppConfigStore.preferences, PreferKey.launcherIcon, "ic_launcher");
    data.isPredictiveBackEnabled = compatDsBoolean(AppConfigStore.preferences, PreferKey.isPredictiveBackEnabled, true);
    data.fontScale = compatDsInt(AppConfigStore.preferences, PreferKey.fontScale, 10);
    data.enableDeepPersonalization = compatDsBoolean(AppConfigStore.preferences, PreferKey.enableDeepPersonalization, false);
    data.cPrimary = compatDsInt(AppConfigStore.preferences, PreferKey.cPrimary, 0);
    data.cNPrimary = compatDsInt(AppConfigStore.preferences, PreferKey.cNPrimary, 0);
    data.themeColor = compatDsInt(AppConfigStore.preferences, PreferKey.themeColor, 0);
    data.secondaryThemeColor = compatDsInt(AppConfigStore.preferences, PreferKey.secondaryThemeColor, 0);
    data.primaryTextColor = compatDsInt(AppConfigStore.preferences, PreferKey.primaryTextColor, 0);
    data.secondaryTextColor = compatDsInt(AppConfigStore.preferences, PreferKey.secondaryTextColor, 0);
    data.themeBackgroundColor = compatDsInt(AppConfigStore.preferences, PreferKey.themeBackgroundColor, 0);
    data.labelContainerColor = compatDsInt(AppConfigStore.preferences, PreferKey.labelContainerColor, 0);
    data.themeColorNight = compatDsInt(AppConfigStore.preferences, PreferKey.themeColorNight, 0);
    data.secondaryThemeColorNight = compatDsInt(AppConfigStore.preferences, PreferKey.secondaryThemeColorNight, 0);
    data.primaryTextColorNight = compatDsInt(AppConfigStore.preferences, PreferKey.primaryTextColorNight, 0);
    data.secondaryTextColorNight = compatDsInt(AppConfigStore.preferences, PreferKey.secondaryTextColorNight, 0);
    data.themeBackgroundColorNight = compatDsInt(AppConfigStore.preferences, PreferKey.themeBackgroundColorNight, 0);
    data.labelContainerColorNight = compatDsInt(AppConfigStore.preferences, PreferKey.labelContainerColorNight, 0);
    data.bookInfoInputColor = compatDsInt(AppConfigStore.preferences, PreferKey.bookInfoInputColor, 0);
    data.bookInfoFollowCoverColor = compatDsBoolean(AppConfigStore.preferences, PreferKey.bookInfoFollowCoverColor, true);
    data.bookInfoBackgroundBlur = compatDsString(AppConfigStore.preferences, PreferKey.bookInfoBackgroundBlur, "on");
    data.bookInfoNetworkCoverBackground = compatDsStringOrNull(AppConfigStore.preferences, PreferKey.bookInfoNetworkCoverBackground);
    data.bookInfoDefaultCoverBackground = compatDsStringOrNull(AppConfigStore.preferences, PreferKey.bookInfoDefaultCoverBackground);
    data.bookInfoAuthorSearchFallback = compatDsBoolean(AppConfigStore.preferences, PreferKey.bookInfoAuthorSearchFallback, false);
    data.containerOpacity = compatDsInt(AppConfigStore.preferences, PreferKey.containerOpacity, 100);
    data.overrideBaseCardCornerRadius = compatDsBoolean(AppConfigStore.preferences, PreferKey.overrideBaseCardCornerRadius, false);
    data.baseCardCornerRadius = compatDsFloat(AppConfigStore.preferences, PreferKey.baseCardCornerRadius, 16);
    data.overrideBaseCardBorder = compatDsBoolean(AppConfigStore.preferences, PreferKey.overrideBaseCardBorder, false);
    data.baseCardBorderWidth = compatDsFloat(AppConfigStore.preferences, PreferKey.baseCardBorderWidth, 1);
    data.baseCardBorderColor = compatDsInt(AppConfigStore.preferences, PreferKey.baseCardBorderColor, 0);
    data.baseCardBorderColorNight = compatDsInt(AppConfigStore.preferences, PreferKey.baseCardBorderColorNight, 0);
    data.disableSplicedColumnGroupCornerRadius = compatDsBoolean(AppConfigStore.preferences, PreferKey.disableSplicedColumnGroupCornerRadius, false);
    data.enableItemDivider = compatDsBoolean(AppConfigStore.preferences, PreferKey.enableItemDivider, false);
    data.itemDividerWidth = compatDsFloat(AppConfigStore.preferences, PreferKey.itemDividerWidth, 1);
    data.itemDividerLength = compatDsFloat(AppConfigStore.preferences, PreferKey.itemDividerLength, 80);
    data.itemDividerColor = compatDsInt(AppConfigStore.preferences, PreferKey.itemDividerColor, 0);
    data.enableBlur = compatDsBoolean(AppConfigStore.preferences, PreferKey.enableBlur, false);
    data.enableProgressiveBlur = compatDsBoolean(AppConfigStore.preferences, PreferKey.enableProgressiveBlur, false);
    data.topBarBlurRadius = compatDsInt(AppConfigStore.preferences, PreferKey.topBarBlurRadius, 24);
    data.bottomBarBlurRadius = compatDsInt(AppConfigStore.preferences, PreferKey.bottomBarBlurRadius, 8);
    data.topBarBlurAlpha = compatDsInt(AppConfigStore.preferences, PreferKey.topBarBlurAlpha, 73);
    data.bottomBarBlurAlpha = compatDsInt(AppConfigStore.preferences, PreferKey.bottomBarBlurAlpha, 40);
    data.bottomBarLensRadius = compatDsFloat(AppConfigStore.preferences, PreferKey.bottomBarLensRadius, 24);
    data.topBarOpacity = compatDsInt(AppConfigStore.preferences, PreferKey.topBarOpacity, 100);
    data.bottomBarOpacity = compatDsInt(AppConfigStore.preferences, PreferKey.bottomBarOpacity, 100);
    data.enableCustomTagColors = compatDsBoolean(AppConfigStore.preferences, PreferKey.enableCustomTagColors, false);
    data.customTagColorsJson = compatDsStringOrNull(AppConfigStore.preferences, PreferKey.customTagColors);
    data.bookshelfCardColor = compatDsInt(AppConfigStore.preferences, PreferKey.bookshelfCardColor, 0);
    data.bookshelfCardColorDark = compatDsInt(AppConfigStore.preferences, PreferKey.bookshelfCardColorDark, 0);
    data.showHome = compatDsBoolean(AppConfigStore.preferences, PreferKey.showHome, true);
    data.showDiscovery = compatDsBoolean(AppConfigStore.preferences, PreferKey.showDiscovery, true);
    data.showRss = compatDsBoolean(AppConfigStore.preferences, PreferKey.showRss, true);
    data.showStatusBar = compatDsBoolean(AppConfigStore.preferences, PreferKey.showStatusBar, true);
    data.swipeAnimation = compatDsBoolean(AppConfigStore.preferences, PreferKey.swipeAnimation, true);
    data.showBottomView = compatDsBoolean(AppConfigStore.preferences, PreferKey.showBottomView, true);
    data.useFloatingBottomBar = compatDsBoolean(AppConfigStore.preferences, PreferKey.useFloatingBottomBar, false);
    data.useFloatingBottomBarLiquidGlass = compatDsBoolean(AppConfigStore.preferences, PreferKey.useFloatingBottomBarLiquidGlass, false);
    data.tabletInterface = compatDsString(AppConfigStore.preferences, PreferKey.tabletInterface, "auto");
    data.labelVisibilityMode = compatDsString(AppConfigStore.preferences, PreferKey.labelVisibilityMode, "auto");
    const homePage: string = compatDsString(AppConfigStore.preferences, PreferKey.defaultHomePage, "bookshelf");
    // 首页已删（#183 总账 8）：历史值 'home' 导入映射到书架（用户拍板 P1）
    data.defaultHomePage = homePage === "home" ? "bookshelf" : homePage;
    data.mainNavigationOrder = compatDsString(AppConfigStore.preferences, PreferKey.mainNavigationOrder, "bookshelf,explore,rss,my");
    data.navIconHome = compatDsString(AppConfigStore.preferences, PreferKey.navIconHome, "");
    data.navIconBookshelf = compatDsString(AppConfigStore.preferences, PreferKey.navIconBookshelf, "");
    data.navIconExplore = compatDsString(AppConfigStore.preferences, PreferKey.navIconExplore, "");
    data.navIconRss = compatDsString(AppConfigStore.preferences, PreferKey.navIconRss, "");
    data.navIconMy = compatDsString(AppConfigStore.preferences, PreferKey.navIconMy, "");
    data.navIconHomeSelected = compatDsString(AppConfigStore.preferences, PreferKey.navIconHomeSelected, "");
    data.navIconBookshelfSelected = compatDsString(AppConfigStore.preferences, PreferKey.navIconBookshelfSelected, "");
    data.navIconExploreSelected = compatDsString(AppConfigStore.preferences, PreferKey.navIconExploreSelected, "");
    data.navIconRssSelected = compatDsString(AppConfigStore.preferences, PreferKey.navIconRssSelected, "");
    data.navIconMySelected = compatDsString(AppConfigStore.preferences, PreferKey.navIconMySelected, "");
    data.useMiuixMonet = compatDsBoolean(AppConfigStore.preferences, PreferKey.useMiuixMonet, false);
    data.useFlexibleTopAppBar = compatDsBoolean(AppConfigStore.preferences, PreferKey.useFlexibleTopAppBar, true);
    data.topBarButtonStyle = compatDsString(AppConfigStore.preferences, PreferKey.topBarButtonStyle, "tonal");
    data.mergeTopBarActions = compatDsBoolean(AppConfigStore.preferences, PreferKey.mergeTopBarActions, false);
    data.mochiTopBarLiquidGlass = compatDsBoolean(AppConfigStore.preferences, PreferKey.mochiTopBarLiquidGlass, true);
    data.mochiScrollEdgeBlurEnabled = compatDsBoolean(AppConfigStore.preferences, PreferKey.mochiScrollEdgeBlurEnabled, true);
    data.miuixTopBarLiquidGlass = compatDsBoolean(AppConfigStore.preferences, PreferKey.miuixTopBarLiquidGlass, false);
    data.bgImageLight = compatDsStringOrNull(AppConfigStore.preferences, PreferKey.bgImage);
    data.bgImageDark = compatDsStringOrNull(AppConfigStore.preferences, PreferKey.bgImageN);
    data.bgImageBlurring = compatDsInt(AppConfigStore.preferences, PreferKey.bgImageBlurring, 0);
    data.bgImageNBlurring = compatDsInt(AppConfigStore.preferences, PreferKey.bgImageNBlurring, 0);
    data.largeContainerBackgroundImageLight = compatDsStringOrNull(AppConfigStore.preferences, PreferKey.largeContainerBackgroundImageLight);
    data.largeContainerBackgroundImageDark = compatDsStringOrNull(AppConfigStore.preferences, PreferKey.largeContainerBackgroundImageDark);
    data.itemBackgroundImageLight = compatDsStringOrNull(AppConfigStore.preferences, PreferKey.itemBackgroundImageLight);
    data.itemBackgroundImageDark = compatDsStringOrNull(AppConfigStore.preferences, PreferKey.itemBackgroundImageDark);
    data.enableContainerBackgroundImage = compatDsBoolean(AppConfigStore.preferences, PreferKey.enableContainerBackgroundImage, false);
    data.appColumnBackgroundOpacity = compatDsInt(AppConfigStore.preferences, PreferKey.appColumnBackgroundOpacity, 100);
    data.glassCardBackgroundOpacity = compatDsInt(AppConfigStore.preferences, PreferKey.glassCardBackgroundOpacity, 100);
    data.appFontPath = compatDsStringOrNull(AppConfigStore.preferences, PreferKey.appFontPath);
    data.coverLoadOnlyWifi = compatDsBoolean(AppConfigStore.preferences, PreferKey.loadCoverOnlyWifi, false);
    data.coverUseDefault = compatDsBoolean(AppConfigStore.preferences, PreferKey.useDefaultCover, false);
    data.coverShowShadow = compatDsBoolean(AppConfigStore.preferences, PreferKey.coverShowShadow, false);
    data.coverShowStroke = compatDsBoolean(AppConfigStore.preferences, PreferKey.coverShowStroke, true);
    data.coverDefaultColor = compatDsBoolean(AppConfigStore.preferences, PreferKey.coverDefaultColor, true);
    data.coverDefaultImage = compatDsString(AppConfigStore.preferences, PreferKey.defaultCover, "");
    data.coverTextColor = compatDsInt(AppConfigStore.preferences, PreferKey.coverTextColor, -16777216);
    data.coverShadowColor = compatDsInt(AppConfigStore.preferences, PreferKey.coverShadowColor, -16777216);
    data.coverShowName = compatDsBoolean(AppConfigStore.preferences, PreferKey.coverShowName, true);
    data.coverShowAuthor = compatDsBoolean(AppConfigStore.preferences, PreferKey.coverShowAuthor, true);
    data.coverDefaultImageDark = compatDsString(AppConfigStore.preferences, PreferKey.defaultCoverDark, "");
    data.coverTextColorN = compatDsInt(AppConfigStore.preferences, PreferKey.coverTextColorN, -1);
    data.coverShadowColorN = compatDsInt(AppConfigStore.preferences, PreferKey.coverShadowColorN, -1);
    data.coverShowNameN = compatDsBoolean(AppConfigStore.preferences, PreferKey.coverShowNameN, true);
    data.coverShowAuthorN = compatDsBoolean(AppConfigStore.preferences, PreferKey.coverShowAuthorN, true);
    data.coverInfoOrientation = compatDsString(AppConfigStore.preferences, PreferKey.coverInfoOrientation, "0");
    return data;
  }

  /** 上游 override suspend fun applyAndAwait(data: ThemeExportData) */
  async applyAndAwait(data: ThemeExportData): Promise<void> {
    await AppConfigStore.putAllAndAwait(themeExportToPreferenceValues(data));
  }
}

/** 上游 internal fun ThemeExportData.toPreferenceValues(): Map<String, Any?>（同文件扩展函数） */
export function themeExportToPreferenceValues(data: ThemeExportData): Map<string, ConfigValue> {
  const bookInfoBackground: string = data.bookInfoBackgroundBlur;
  const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
  values.set(PreferKey.appTheme, data.appTheme);
  values.set(PreferKey.themeMode, data.themeMode);
  values.set(PreferKey.pureBlack, data.isPureBlack);
  values.set(PreferKey.composeEngine, data.composeEngine);
  values.set(PreferKey.paletteStyle, data.paletteStyle);
  values.set(PreferKey.materialVersion, data.materialVersion);
  values.set(PreferKey.customMode, data.customMode);
  values.set(PreferKey.customContrast, data.customContrast);
  values.set(PreferKey.launcherIcon, data.launcherIcon);
  values.set(PreferKey.isPredictiveBackEnabled, data.isPredictiveBackEnabled);
  values.set(PreferKey.fontScale, data.fontScale);
  values.set(PreferKey.enableDeepPersonalization, data.enableDeepPersonalization);
  values.set(PreferKey.cPrimary, data.cPrimary);
  values.set(PreferKey.cNPrimary, data.cNPrimary);
  values.set(PreferKey.themeColor, data.themeColor);
  values.set(PreferKey.secondaryThemeColor, data.secondaryThemeColor);
  values.set(PreferKey.primaryTextColor, data.primaryTextColor);
  values.set(PreferKey.secondaryTextColor, data.secondaryTextColor);
  values.set(PreferKey.themeBackgroundColor, data.themeBackgroundColor);
  values.set(PreferKey.labelContainerColor, data.labelContainerColor);
  values.set(PreferKey.themeColorNight, data.themeColorNight);
  values.set(PreferKey.secondaryThemeColorNight, data.secondaryThemeColorNight);
  values.set(PreferKey.primaryTextColorNight, data.primaryTextColorNight);
  values.set(PreferKey.secondaryTextColorNight, data.secondaryTextColorNight);
  values.set(PreferKey.themeBackgroundColorNight, data.themeBackgroundColorNight);
  values.set(PreferKey.labelContainerColorNight, data.labelContainerColorNight);
  values.set(PreferKey.bookInfoInputColor, data.bookInfoInputColor);
  values.set(PreferKey.bookInfoFollowCoverColor, data.bookInfoFollowCoverColor);
  values.set(PreferKey.bookInfoBackgroundBlur, bookInfoBackground);
  values.set(PreferKey.bookInfoNetworkCoverBackground, data.bookInfoNetworkCoverBackground !== null ? (data.bookInfoNetworkCoverBackground as string) : bookInfoBackground);
  values.set(PreferKey.bookInfoDefaultCoverBackground, data.bookInfoDefaultCoverBackground !== null ? (data.bookInfoDefaultCoverBackground as string) : bookInfoBackground);
  values.set(PreferKey.bookInfoAuthorSearchFallback, data.bookInfoAuthorSearchFallback);
  values.set(PreferKey.containerOpacity, data.containerOpacity);
  values.set(PreferKey.overrideBaseCardCornerRadius, data.overrideBaseCardCornerRadius);
  values.set(PreferKey.baseCardCornerRadius, data.baseCardCornerRadius);
  values.set(PreferKey.overrideBaseCardBorder, data.overrideBaseCardBorder);
  values.set(PreferKey.baseCardBorderWidth, data.baseCardBorderWidth);
  values.set(PreferKey.baseCardBorderColor, data.baseCardBorderColor);
  values.set(PreferKey.baseCardBorderColorNight, data.baseCardBorderColorNight);
  values.set(PreferKey.disableSplicedColumnGroupCornerRadius, data.disableSplicedColumnGroupCornerRadius);
  values.set(PreferKey.enableItemDivider, data.enableItemDivider);
  values.set(PreferKey.itemDividerWidth, data.itemDividerWidth);
  values.set(PreferKey.itemDividerLength, data.itemDividerLength);
  values.set(PreferKey.itemDividerColor, data.itemDividerColor);
  values.set(PreferKey.enableBlur, data.enableBlur);
  values.set(PreferKey.enableProgressiveBlur, data.enableProgressiveBlur);
  values.set(PreferKey.topBarBlurRadius, data.topBarBlurRadius);
  values.set(PreferKey.bottomBarBlurRadius, data.bottomBarBlurRadius);
  values.set(PreferKey.topBarBlurAlpha, data.topBarBlurAlpha);
  values.set(PreferKey.bottomBarBlurAlpha, data.bottomBarBlurAlpha);
  values.set(PreferKey.bottomBarLensRadius, data.bottomBarLensRadius);
  values.set(PreferKey.topBarOpacity, data.topBarOpacity);
  values.set(PreferKey.bottomBarOpacity, data.bottomBarOpacity);
  values.set(PreferKey.enableCustomTagColors, data.enableCustomTagColors);
  values.set(PreferKey.customTagColors, data.customTagColorsJson);
  values.set(PreferKey.bookshelfCardColor, data.bookshelfCardColor);
  values.set(PreferKey.bookshelfCardColorDark, data.bookshelfCardColorDark);
  values.set(PreferKey.showHome, data.showHome);
  values.set(PreferKey.showDiscovery, data.showDiscovery);
  values.set(PreferKey.showRss, data.showRss);
  values.set(PreferKey.showStatusBar, data.showStatusBar);
  values.set(PreferKey.swipeAnimation, data.swipeAnimation);
  values.set(PreferKey.showBottomView, data.showBottomView);
  values.set(PreferKey.useFloatingBottomBar, data.useFloatingBottomBar);
  values.set(PreferKey.useFloatingBottomBarLiquidGlass, data.useFloatingBottomBarLiquidGlass);
  values.set(PreferKey.tabletInterface, data.tabletInterface);
  values.set(PreferKey.labelVisibilityMode, data.labelVisibilityMode);
  values.set(PreferKey.defaultHomePage, data.defaultHomePage);
  values.set(PreferKey.mainNavigationOrder, data.mainNavigationOrder);
  values.set(PreferKey.navIconHome, data.navIconHome);
  values.set(PreferKey.navIconBookshelf, data.navIconBookshelf);
  values.set(PreferKey.navIconExplore, data.navIconExplore);
  values.set(PreferKey.navIconRss, data.navIconRss);
  values.set(PreferKey.navIconMy, data.navIconMy);
  values.set(PreferKey.navIconHomeSelected, data.navIconHomeSelected);
  values.set(PreferKey.navIconBookshelfSelected, data.navIconBookshelfSelected);
  values.set(PreferKey.navIconExploreSelected, data.navIconExploreSelected);
  values.set(PreferKey.navIconRssSelected, data.navIconRssSelected);
  values.set(PreferKey.navIconMySelected, data.navIconMySelected);
  values.set(PreferKey.useMiuixMonet, data.useMiuixMonet);
  values.set(PreferKey.useFlexibleTopAppBar, data.useFlexibleTopAppBar);
  values.set(PreferKey.topBarButtonStyle, data.topBarButtonStyle);
  values.set(PreferKey.mergeTopBarActions, data.mergeTopBarActions);
  values.set(PreferKey.mochiTopBarLiquidGlass, data.mochiTopBarLiquidGlass);
  values.set(PreferKey.mochiScrollEdgeBlurEnabled, data.mochiScrollEdgeBlurEnabled);
  values.set(PreferKey.miuixTopBarLiquidGlass, data.miuixTopBarLiquidGlass);
  values.set(PreferKey.bgImage, data.bgImageLight);
  values.set(PreferKey.bgImageN, data.bgImageDark);
  values.set(PreferKey.bgImageBlurring, data.bgImageBlurring);
  values.set(PreferKey.bgImageNBlurring, data.bgImageNBlurring);
  values.set(PreferKey.largeContainerBackgroundImageLight, data.largeContainerBackgroundImageLight);
  values.set(PreferKey.largeContainerBackgroundImageDark, data.largeContainerBackgroundImageDark);
  values.set(PreferKey.itemBackgroundImageLight, data.itemBackgroundImageLight);
  values.set(PreferKey.itemBackgroundImageDark, data.itemBackgroundImageDark);
  values.set(PreferKey.enableContainerBackgroundImage, data.enableContainerBackgroundImage);
  values.set(PreferKey.appColumnBackgroundOpacity, data.appColumnBackgroundOpacity);
  values.set(PreferKey.glassCardBackgroundOpacity, data.glassCardBackgroundOpacity);
  values.set(PreferKey.appFontPath, data.appFontPath);
  values.set(PreferKey.loadCoverOnlyWifi, data.coverLoadOnlyWifi);
  values.set(PreferKey.useDefaultCover, data.coverUseDefault);
  values.set(PreferKey.coverShowShadow, data.coverShowShadow);
  values.set(PreferKey.coverShowStroke, data.coverShowStroke);
  values.set(PreferKey.coverDefaultColor, data.coverDefaultColor);
  values.set(PreferKey.defaultCover, data.coverDefaultImage);
  values.set(PreferKey.coverTextColor, data.coverTextColor);
  values.set(PreferKey.coverShadowColor, data.coverShadowColor);
  values.set(PreferKey.coverShowName, data.coverShowName);
  values.set(PreferKey.coverShowAuthor, data.coverShowAuthor);
  values.set(PreferKey.defaultCoverDark, data.coverDefaultImageDark);
  values.set(PreferKey.coverTextColorN, data.coverTextColorN);
  values.set(PreferKey.coverShadowColorN, data.coverShadowColorN);
  values.set(PreferKey.coverShowNameN, data.coverShowNameN);
  values.set(PreferKey.coverShowAuthorN, data.coverShowAuthorN);
  values.set(PreferKey.coverInfoOrientation, data.coverInfoOrientation);
  return values;
}
