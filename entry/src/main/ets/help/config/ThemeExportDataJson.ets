import { ThemeExportData } from '../../domain/model/settings/ThemeExportData';

/**
 * ThemeExportData 的 JSON 面 —— 上游 domain/model/settings/ThemeExportData.kt（123 行）经 GSON 的序列化行为。
 *
 * 为什么单开一个文件：上游用 GSON 反射＋Kotlin 默认值，本端没有反射，字段必须逐个写；
 * 放到 ThemeImportExport / ThemePackageManifest 任一处都会造成循环 import（SavedTheme 持有 manifest，
 * manifest 持有 config），所以 JSON 面单独成文件。字段名、默认值、null 语义与上游逐项对齐。
 *
 * GSON 口径（与本文件一致）：
 *  - 反序列化：字段缺失或为 null → 用 Kotlin 构造器默认值（本端类字段默认值同源）；
 *  - 序列化：null 字段**省略**（GSON 默认 serializeNulls=false）；assets（Map）单独处理，不在此文件。
 *
 * 数据面依据：ThemeImportExport.kt:parseThemeData / parseObfuscatedThemeV1 / ThemePackageManager.kt:writeSavedManifest。
 */
export class ThemeExportDataJson {
  /** 上游 data class copy()（GSON 反序列化也会走同一套默认值） */
  static clone(src: ThemeExportData): ThemeExportData {
    const copy: ThemeExportData = new ThemeExportData();
    copy.appTheme = src.appTheme;
    copy.themeMode = src.themeMode;
    copy.isPureBlack = src.isPureBlack;
    copy.composeEngine = src.composeEngine;
    copy.paletteStyle = src.paletteStyle;
    copy.materialVersion = src.materialVersion;
    copy.customMode = src.customMode;
    copy.customContrast = src.customContrast;
    copy.launcherIcon = src.launcherIcon;
    copy.isPredictiveBackEnabled = src.isPredictiveBackEnabled;
    copy.fontScale = src.fontScale;
    copy.enableDeepPersonalization = src.enableDeepPersonalization;
    copy.cPrimary = src.cPrimary;
    copy.cNPrimary = src.cNPrimary;
    copy.themeColor = src.themeColor;
    copy.secondaryThemeColor = src.secondaryThemeColor;
    copy.primaryTextColor = src.primaryTextColor;
    copy.secondaryTextColor = src.secondaryTextColor;
    copy.themeBackgroundColor = src.themeBackgroundColor;
    copy.labelContainerColor = src.labelContainerColor;
    copy.themeColorNight = src.themeColorNight;
    copy.secondaryThemeColorNight = src.secondaryThemeColorNight;
    copy.primaryTextColorNight = src.primaryTextColorNight;
    copy.secondaryTextColorNight = src.secondaryTextColorNight;
    copy.themeBackgroundColorNight = src.themeBackgroundColorNight;
    copy.labelContainerColorNight = src.labelContainerColorNight;
    copy.bookInfoInputColor = src.bookInfoInputColor;
    copy.bookInfoFollowCoverColor = src.bookInfoFollowCoverColor;
    copy.bookInfoBackgroundBlur = src.bookInfoBackgroundBlur;
    copy.bookInfoNetworkCoverBackground = src.bookInfoNetworkCoverBackground;
    copy.bookInfoDefaultCoverBackground = src.bookInfoDefaultCoverBackground;
    copy.bookInfoAuthorSearchFallback = src.bookInfoAuthorSearchFallback;
    copy.containerOpacity = src.containerOpacity;
    copy.overrideBaseCardCornerRadius = src.overrideBaseCardCornerRadius;
    copy.baseCardCornerRadius = src.baseCardCornerRadius;
    copy.overrideBaseCardBorder = src.overrideBaseCardBorder;
    copy.baseCardBorderWidth = src.baseCardBorderWidth;
    copy.baseCardBorderColor = src.baseCardBorderColor;
    copy.baseCardBorderColorNight = src.baseCardBorderColorNight;
    copy.disableSplicedColumnGroupCornerRadius = src.disableSplicedColumnGroupCornerRadius;
    copy.enableItemDivider = src.enableItemDivider;
    copy.itemDividerWidth = src.itemDividerWidth;
    copy.itemDividerLength = src.itemDividerLength;
    copy.itemDividerColor = src.itemDividerColor;
    copy.enableBlur = src.enableBlur;
    copy.enableProgressiveBlur = src.enableProgressiveBlur;
    copy.topBarBlurRadius = src.topBarBlurRadius;
    copy.bottomBarBlurRadius = src.bottomBarBlurRadius;
    copy.topBarBlurAlpha = src.topBarBlurAlpha;
    copy.bottomBarBlurAlpha = src.bottomBarBlurAlpha;
    copy.bottomBarLensRadius = src.bottomBarLensRadius;
    copy.topBarOpacity = src.topBarOpacity;
    copy.bottomBarOpacity = src.bottomBarOpacity;
    copy.enableCustomTagColors = src.enableCustomTagColors;
    copy.customTagColorsJson = src.customTagColorsJson;
    copy.bookshelfCardColor = src.bookshelfCardColor;
    copy.bookshelfCardColorDark = src.bookshelfCardColorDark;
    copy.showHome = src.showHome;
    copy.showDiscovery = src.showDiscovery;
    copy.showRss = src.showRss;
    copy.showStatusBar = src.showStatusBar;
    copy.swipeAnimation = src.swipeAnimation;
    copy.showBottomView = src.showBottomView;
    copy.useFloatingBottomBar = src.useFloatingBottomBar;
    copy.useFloatingBottomBarLiquidGlass = src.useFloatingBottomBarLiquidGlass;
    copy.tabletInterface = src.tabletInterface;
    copy.labelVisibilityMode = src.labelVisibilityMode;
    copy.defaultHomePage = src.defaultHomePage;
    copy.mainNavigationOrder = src.mainNavigationOrder;
    copy.navIconHome = src.navIconHome;
    copy.navIconBookshelf = src.navIconBookshelf;
    copy.navIconExplore = src.navIconExplore;
    copy.navIconRss = src.navIconRss;
    copy.navIconMy = src.navIconMy;
    copy.navIconHomeSelected = src.navIconHomeSelected;
    copy.navIconBookshelfSelected = src.navIconBookshelfSelected;
    copy.navIconExploreSelected = src.navIconExploreSelected;
    copy.navIconRssSelected = src.navIconRssSelected;
    copy.navIconMySelected = src.navIconMySelected;
    copy.useMiuixMonet = src.useMiuixMonet;
    copy.useFlexibleTopAppBar = src.useFlexibleTopAppBar;
    copy.topBarButtonStyle = src.topBarButtonStyle;
    copy.mergeTopBarActions = src.mergeTopBarActions;
    copy.mochiTopBarLiquidGlass = src.mochiTopBarLiquidGlass;
    copy.mochiScrollEdgeBlurEnabled = src.mochiScrollEdgeBlurEnabled;
    copy.miuixTopBarLiquidGlass = src.miuixTopBarLiquidGlass;
    copy.bgImageLight = src.bgImageLight;
    copy.bgImageDark = src.bgImageDark;
    copy.bgImageBlurring = src.bgImageBlurring;
    copy.bgImageNBlurring = src.bgImageNBlurring;
    copy.largeContainerBackgroundImageLight = src.largeContainerBackgroundImageLight;
    copy.largeContainerBackgroundImageDark = src.largeContainerBackgroundImageDark;
    copy.itemBackgroundImageLight = src.itemBackgroundImageLight;
    copy.itemBackgroundImageDark = src.itemBackgroundImageDark;
    copy.enableContainerBackgroundImage = src.enableContainerBackgroundImage;
    copy.appColumnBackgroundOpacity = src.appColumnBackgroundOpacity;
    copy.glassCardBackgroundOpacity = src.glassCardBackgroundOpacity;
    copy.appFontPath = src.appFontPath;
    copy.selectedCoverAlbumId = src.selectedCoverAlbumId;
    copy.coverLoadOnlyWifi = src.coverLoadOnlyWifi;
    copy.coverUseDefault = src.coverUseDefault;
    copy.coverShowShadow = src.coverShowShadow;
    copy.coverShowStroke = src.coverShowStroke;
    copy.coverDefaultColor = src.coverDefaultColor;
    copy.coverDefaultImage = src.coverDefaultImage;
    copy.coverTextColor = src.coverTextColor;
    copy.coverShadowColor = src.coverShadowColor;
    copy.coverShowName = src.coverShowName;
    copy.coverShowAuthor = src.coverShowAuthor;
    copy.coverDefaultImageDark = src.coverDefaultImageDark;
    copy.coverTextColorN = src.coverTextColorN;
    copy.coverShadowColorN = src.coverShadowColorN;
    copy.coverShowNameN = src.coverShowNameN;
    copy.coverShowAuthorN = src.coverShowAuthorN;
    copy.coverInfoOrientation = src.coverInfoOrientation;
    copy.assets = src.assets;
    return copy;
  }

  /** GSON.toJson(data)：null 省略、Map 不输出（assets 由调用方按主题包格式单独写） */
  static toJsonObject(src: ThemeExportData): Record<string, Object> {
    const out: Record<string, Object> = {};
    out['appTheme'] = src.appTheme;
    out['themeMode'] = src.themeMode;
    out['isPureBlack'] = src.isPureBlack;
    out['composeEngine'] = src.composeEngine;
    out['paletteStyle'] = src.paletteStyle;
    out['materialVersion'] = src.materialVersion;
    putStr(out, 'customMode', src.customMode);
    out['customContrast'] = src.customContrast;
    out['launcherIcon'] = src.launcherIcon;
    out['isPredictiveBackEnabled'] = src.isPredictiveBackEnabled;
    out['fontScale'] = src.fontScale;
    out['enableDeepPersonalization'] = src.enableDeepPersonalization;
    out['cPrimary'] = src.cPrimary;
    out['cNPrimary'] = src.cNPrimary;
    out['themeColor'] = src.themeColor;
    out['secondaryThemeColor'] = src.secondaryThemeColor;
    out['primaryTextColor'] = src.primaryTextColor;
    out['secondaryTextColor'] = src.secondaryTextColor;
    out['themeBackgroundColor'] = src.themeBackgroundColor;
    out['labelContainerColor'] = src.labelContainerColor;
    out['themeColorNight'] = src.themeColorNight;
    out['secondaryThemeColorNight'] = src.secondaryThemeColorNight;
    out['primaryTextColorNight'] = src.primaryTextColorNight;
    out['secondaryTextColorNight'] = src.secondaryTextColorNight;
    out['themeBackgroundColorNight'] = src.themeBackgroundColorNight;
    out['labelContainerColorNight'] = src.labelContainerColorNight;
    out['bookInfoInputColor'] = src.bookInfoInputColor;
    out['bookInfoFollowCoverColor'] = src.bookInfoFollowCoverColor;
    out['bookInfoBackgroundBlur'] = src.bookInfoBackgroundBlur;
    putStr(out, 'bookInfoNetworkCoverBackground', src.bookInfoNetworkCoverBackground);
    putStr(out, 'bookInfoDefaultCoverBackground', src.bookInfoDefaultCoverBackground);
    out['bookInfoAuthorSearchFallback'] = src.bookInfoAuthorSearchFallback;
    out['containerOpacity'] = src.containerOpacity;
    out['overrideBaseCardCornerRadius'] = src.overrideBaseCardCornerRadius;
    out['baseCardCornerRadius'] = src.baseCardCornerRadius;
    out['overrideBaseCardBorder'] = src.overrideBaseCardBorder;
    out['baseCardBorderWidth'] = src.baseCardBorderWidth;
    out['baseCardBorderColor'] = src.baseCardBorderColor;
    out['baseCardBorderColorNight'] = src.baseCardBorderColorNight;
    out['disableSplicedColumnGroupCornerRadius'] = src.disableSplicedColumnGroupCornerRadius;
    out['enableItemDivider'] = src.enableItemDivider;
    out['itemDividerWidth'] = src.itemDividerWidth;
    out['itemDividerLength'] = src.itemDividerLength;
    out['itemDividerColor'] = src.itemDividerColor;
    out['enableBlur'] = src.enableBlur;
    out['enableProgressiveBlur'] = src.enableProgressiveBlur;
    out['topBarBlurRadius'] = src.topBarBlurRadius;
    out['bottomBarBlurRadius'] = src.bottomBarBlurRadius;
    out['topBarBlurAlpha'] = src.topBarBlurAlpha;
    out['bottomBarBlurAlpha'] = src.bottomBarBlurAlpha;
    out['bottomBarLensRadius'] = src.bottomBarLensRadius;
    out['topBarOpacity'] = src.topBarOpacity;
    out['bottomBarOpacity'] = src.bottomBarOpacity;
    out['enableCustomTagColors'] = src.enableCustomTagColors;
    putStr(out, 'customTagColorsJson', src.customTagColorsJson);
    out['bookshelfCardColor'] = src.bookshelfCardColor;
    out['bookshelfCardColorDark'] = src.bookshelfCardColorDark;
    out['showHome'] = src.showHome;
    out['showDiscovery'] = src.showDiscovery;
    out['showRss'] = src.showRss;
    out['showStatusBar'] = src.showStatusBar;
    out['swipeAnimation'] = src.swipeAnimation;
    out['showBottomView'] = src.showBottomView;
    out['useFloatingBottomBar'] = src.useFloatingBottomBar;
    out['useFloatingBottomBarLiquidGlass'] = src.useFloatingBottomBarLiquidGlass;
    out['tabletInterface'] = src.tabletInterface;
    out['labelVisibilityMode'] = src.labelVisibilityMode;
    out['defaultHomePage'] = src.defaultHomePage;
    out['mainNavigationOrder'] = src.mainNavigationOrder;
    out['navIconHome'] = src.navIconHome;
    out['navIconBookshelf'] = src.navIconBookshelf;
    out['navIconExplore'] = src.navIconExplore;
    out['navIconRss'] = src.navIconRss;
    out['navIconMy'] = src.navIconMy;
    out['navIconHomeSelected'] = src.navIconHomeSelected;
    out['navIconBookshelfSelected'] = src.navIconBookshelfSelected;
    out['navIconExploreSelected'] = src.navIconExploreSelected;
    out['navIconRssSelected'] = src.navIconRssSelected;
    out['navIconMySelected'] = src.navIconMySelected;
    out['useMiuixMonet'] = src.useMiuixMonet;
    out['useFlexibleTopAppBar'] = src.useFlexibleTopAppBar;
    out['topBarButtonStyle'] = src.topBarButtonStyle;
    out['mergeTopBarActions'] = src.mergeTopBarActions;
    out['mochiTopBarLiquidGlass'] = src.mochiTopBarLiquidGlass;
    out['mochiScrollEdgeBlurEnabled'] = src.mochiScrollEdgeBlurEnabled;
    out['miuixTopBarLiquidGlass'] = src.miuixTopBarLiquidGlass;
    putStr(out, 'bgImageLight', src.bgImageLight);
    putStr(out, 'bgImageDark', src.bgImageDark);
    out['bgImageBlurring'] = src.bgImageBlurring;
    out['bgImageNBlurring'] = src.bgImageNBlurring;
    putStr(out, 'largeContainerBackgroundImageLight', src.largeContainerBackgroundImageLight);
    putStr(out, 'largeContainerBackgroundImageDark', src.largeContainerBackgroundImageDark);
    putStr(out, 'itemBackgroundImageLight', src.itemBackgroundImageLight);
    putStr(out, 'itemBackgroundImageDark', src.itemBackgroundImageDark);
    out['enableContainerBackgroundImage'] = src.enableContainerBackgroundImage;
    out['appColumnBackgroundOpacity'] = src.appColumnBackgroundOpacity;
    out['glassCardBackgroundOpacity'] = src.glassCardBackgroundOpacity;
    putStr(out, 'appFontPath', src.appFontPath);
    putStr(out, 'selectedCoverAlbumId', src.selectedCoverAlbumId);
    out['coverLoadOnlyWifi'] = src.coverLoadOnlyWifi;
    out['coverUseDefault'] = src.coverUseDefault;
    out['coverShowShadow'] = src.coverShowShadow;
    out['coverShowStroke'] = src.coverShowStroke;
    out['coverDefaultColor'] = src.coverDefaultColor;
    out['coverDefaultImage'] = src.coverDefaultImage;
    out['coverTextColor'] = src.coverTextColor;
    out['coverShadowColor'] = src.coverShadowColor;
    out['coverShowName'] = src.coverShowName;
    out['coverShowAuthor'] = src.coverShowAuthor;
    out['coverDefaultImageDark'] = src.coverDefaultImageDark;
    out['coverTextColorN'] = src.coverTextColorN;
    out['coverShadowColorN'] = src.coverShadowColorN;
    out['coverShowNameN'] = src.coverShowNameN;
    out['coverShowAuthorN'] = src.coverShowAuthorN;
    out['coverInfoOrientation'] = src.coverInfoOrientation;
    return out;
  }

  /** GSON.fromJson(json, ThemeExportData::class.java) */
  static fromJsonObject(raw: Record<string, Object | null>): ThemeExportData {
    const data: ThemeExportData = new ThemeExportData();
    data.appTheme = ThemeExportDataJson.textOf(raw['appTheme'], '0');
    data.themeMode = ThemeExportDataJson.textOf(raw['themeMode'], '0');
    data.isPureBlack = ThemeExportDataJson.boolOf(raw['isPureBlack'], false);
    data.composeEngine = ThemeExportDataJson.textOf(raw['composeEngine'], 'material');
    data.paletteStyle = ThemeExportDataJson.textOf(raw['paletteStyle'], 'tonalSpot');
    data.materialVersion = ThemeExportDataJson.textOf(raw['materialVersion'], 'material3');
    data.customMode = ThemeExportDataJson.nullableTextOf(raw['customMode']);
    data.customContrast = ThemeExportDataJson.textOf(raw['customContrast'], 'Default');
    data.launcherIcon = ThemeExportDataJson.textOf(raw['launcherIcon'], 'ic_launcher');
    data.isPredictiveBackEnabled = ThemeExportDataJson.boolOf(raw['isPredictiveBackEnabled'], true);
    data.fontScale = ThemeExportDataJson.numberOf(raw['fontScale'], 10);
    data.enableDeepPersonalization = ThemeExportDataJson.boolOf(raw['enableDeepPersonalization'], false);
    data.cPrimary = ThemeExportDataJson.numberOf(raw['cPrimary'], 0);
    data.cNPrimary = ThemeExportDataJson.numberOf(raw['cNPrimary'], 0);
    data.themeColor = ThemeExportDataJson.numberOf(raw['themeColor'], 0);
    data.secondaryThemeColor = ThemeExportDataJson.numberOf(raw['secondaryThemeColor'], 0);
    data.primaryTextColor = ThemeExportDataJson.numberOf(raw['primaryTextColor'], 0);
    data.secondaryTextColor = ThemeExportDataJson.numberOf(raw['secondaryTextColor'], 0);
    data.themeBackgroundColor = ThemeExportDataJson.numberOf(raw['themeBackgroundColor'], 0);
    data.labelContainerColor = ThemeExportDataJson.numberOf(raw['labelContainerColor'], 0);
    data.themeColorNight = ThemeExportDataJson.numberOf(raw['themeColorNight'], 0);
    data.secondaryThemeColorNight = ThemeExportDataJson.numberOf(raw['secondaryThemeColorNight'], 0);
    data.primaryTextColorNight = ThemeExportDataJson.numberOf(raw['primaryTextColorNight'], 0);
    data.secondaryTextColorNight = ThemeExportDataJson.numberOf(raw['secondaryTextColorNight'], 0);
    data.themeBackgroundColorNight = ThemeExportDataJson.numberOf(raw['themeBackgroundColorNight'], 0);
    data.labelContainerColorNight = ThemeExportDataJson.numberOf(raw['labelContainerColorNight'], 0);
    data.bookInfoInputColor = ThemeExportDataJson.numberOf(raw['bookInfoInputColor'], 0);
    data.bookInfoFollowCoverColor = ThemeExportDataJson.boolOf(raw['bookInfoFollowCoverColor'], true);
    data.bookInfoBackgroundBlur = ThemeExportDataJson.textOf(raw['bookInfoBackgroundBlur'], 'on');
    data.bookInfoNetworkCoverBackground = ThemeExportDataJson.nullableTextOf(raw['bookInfoNetworkCoverBackground']);
    data.bookInfoDefaultCoverBackground = ThemeExportDataJson.nullableTextOf(raw['bookInfoDefaultCoverBackground']);
    data.bookInfoAuthorSearchFallback = ThemeExportDataJson.boolOf(raw['bookInfoAuthorSearchFallback'], false);
    data.containerOpacity = ThemeExportDataJson.numberOf(raw['containerOpacity'], 100);
    data.overrideBaseCardCornerRadius = ThemeExportDataJson.boolOf(raw['overrideBaseCardCornerRadius'], false);
    data.baseCardCornerRadius = ThemeExportDataJson.numberOf(raw['baseCardCornerRadius'], 16);
    data.overrideBaseCardBorder = ThemeExportDataJson.boolOf(raw['overrideBaseCardBorder'], false);
    data.baseCardBorderWidth = ThemeExportDataJson.numberOf(raw['baseCardBorderWidth'], 1);
    data.baseCardBorderColor = ThemeExportDataJson.numberOf(raw['baseCardBorderColor'], 0);
    data.baseCardBorderColorNight = ThemeExportDataJson.numberOf(raw['baseCardBorderColorNight'], 0);
    data.disableSplicedColumnGroupCornerRadius = ThemeExportDataJson.boolOf(raw['disableSplicedColumnGroupCornerRadius'], false);
    data.enableItemDivider = ThemeExportDataJson.boolOf(raw['enableItemDivider'], false);
    data.itemDividerWidth = ThemeExportDataJson.numberOf(raw['itemDividerWidth'], 1);
    data.itemDividerLength = ThemeExportDataJson.numberOf(raw['itemDividerLength'], 80);
    data.itemDividerColor = ThemeExportDataJson.numberOf(raw['itemDividerColor'], 0);
    data.enableBlur = ThemeExportDataJson.boolOf(raw['enableBlur'], false);
    data.enableProgressiveBlur = ThemeExportDataJson.boolOf(raw['enableProgressiveBlur'], false);
    data.topBarBlurRadius = ThemeExportDataJson.numberOf(raw['topBarBlurRadius'], 24);
    data.bottomBarBlurRadius = ThemeExportDataJson.numberOf(raw['bottomBarBlurRadius'], 8);
    data.topBarBlurAlpha = ThemeExportDataJson.numberOf(raw['topBarBlurAlpha'], 73);
    data.bottomBarBlurAlpha = ThemeExportDataJson.numberOf(raw['bottomBarBlurAlpha'], 40);
    data.bottomBarLensRadius = ThemeExportDataJson.numberOf(raw['bottomBarLensRadius'], 24);
    data.topBarOpacity = ThemeExportDataJson.numberOf(raw['topBarOpacity'], 100);
    data.bottomBarOpacity = ThemeExportDataJson.numberOf(raw['bottomBarOpacity'], 100);
    data.enableCustomTagColors = ThemeExportDataJson.boolOf(raw['enableCustomTagColors'], false);
    data.customTagColorsJson = ThemeExportDataJson.nullableTextOf(raw['customTagColorsJson']);
    data.bookshelfCardColor = ThemeExportDataJson.numberOf(raw['bookshelfCardColor'], 0);
    data.bookshelfCardColorDark = ThemeExportDataJson.numberOf(raw['bookshelfCardColorDark'], 0);
    data.showHome = ThemeExportDataJson.boolOf(raw['showHome'], true);
    data.showDiscovery = ThemeExportDataJson.boolOf(raw['showDiscovery'], true);
    data.showRss = ThemeExportDataJson.boolOf(raw['showRss'], true);
    data.showStatusBar = ThemeExportDataJson.boolOf(raw['showStatusBar'], true);
    data.swipeAnimation = ThemeExportDataJson.boolOf(raw['swipeAnimation'], true);
    data.showBottomView = ThemeExportDataJson.boolOf(raw['showBottomView'], true);
    data.useFloatingBottomBar = ThemeExportDataJson.boolOf(raw['useFloatingBottomBar'], false);
    data.useFloatingBottomBarLiquidGlass = ThemeExportDataJson.boolOf(raw['useFloatingBottomBarLiquidGlass'], false);
    data.tabletInterface = ThemeExportDataJson.textOf(raw['tabletInterface'], 'auto');
    data.labelVisibilityMode = ThemeExportDataJson.textOf(raw['labelVisibilityMode'], 'auto');
    const homePage: string = ThemeExportDataJson.textOf(raw['defaultHomePage'], 'bookshelf');
    // 首页已删（#183 总账 8）：历史值 'home' 导入映射到书架（用户拍板 P1）
    data.defaultHomePage = homePage === 'home' ? 'bookshelf' : homePage;
    data.mainNavigationOrder = ThemeExportDataJson.textOf(raw['mainNavigationOrder'], 'home,bookshelf,explore,rss,my');
    data.navIconHome = ThemeExportDataJson.textOf(raw['navIconHome'], '');
    data.navIconBookshelf = ThemeExportDataJson.textOf(raw['navIconBookshelf'], '');
    data.navIconExplore = ThemeExportDataJson.textOf(raw['navIconExplore'], '');
    data.navIconRss = ThemeExportDataJson.textOf(raw['navIconRss'], '');
    data.navIconMy = ThemeExportDataJson.textOf(raw['navIconMy'], '');
    data.navIconHomeSelected = ThemeExportDataJson.textOf(raw['navIconHomeSelected'], '');
    data.navIconBookshelfSelected = ThemeExportDataJson.textOf(raw['navIconBookshelfSelected'], '');
    data.navIconExploreSelected = ThemeExportDataJson.textOf(raw['navIconExploreSelected'], '');
    data.navIconRssSelected = ThemeExportDataJson.textOf(raw['navIconRssSelected'], '');
    data.navIconMySelected = ThemeExportDataJson.textOf(raw['navIconMySelected'], '');
    data.useMiuixMonet = ThemeExportDataJson.boolOf(raw['useMiuixMonet'], false);
    data.useFlexibleTopAppBar = ThemeExportDataJson.boolOf(raw['useFlexibleTopAppBar'], true);
    data.topBarButtonStyle = ThemeExportDataJson.textOf(raw['topBarButtonStyle'], 'tonal');
    data.mergeTopBarActions = ThemeExportDataJson.boolOf(raw['mergeTopBarActions'], false);
    data.mochiTopBarLiquidGlass = ThemeExportDataJson.boolOf(raw['mochiTopBarLiquidGlass'], true);
    data.mochiScrollEdgeBlurEnabled = ThemeExportDataJson.boolOf(raw['mochiScrollEdgeBlurEnabled'], true);
    data.miuixTopBarLiquidGlass = ThemeExportDataJson.boolOf(raw['miuixTopBarLiquidGlass'], false);
    data.bgImageLight = ThemeExportDataJson.nullableTextOf(raw['bgImageLight']);
    data.bgImageDark = ThemeExportDataJson.nullableTextOf(raw['bgImageDark']);
    data.bgImageBlurring = ThemeExportDataJson.numberOf(raw['bgImageBlurring'], 0);
    data.bgImageNBlurring = ThemeExportDataJson.numberOf(raw['bgImageNBlurring'], 0);
    data.largeContainerBackgroundImageLight = ThemeExportDataJson.nullableTextOf(raw['largeContainerBackgroundImageLight']);
    data.largeContainerBackgroundImageDark = ThemeExportDataJson.nullableTextOf(raw['largeContainerBackgroundImageDark']);
    data.itemBackgroundImageLight = ThemeExportDataJson.nullableTextOf(raw['itemBackgroundImageLight']);
    data.itemBackgroundImageDark = ThemeExportDataJson.nullableTextOf(raw['itemBackgroundImageDark']);
    data.enableContainerBackgroundImage = ThemeExportDataJson.boolOf(raw['enableContainerBackgroundImage'], false);
    data.appColumnBackgroundOpacity = ThemeExportDataJson.numberOf(raw['appColumnBackgroundOpacity'], 100);
    data.glassCardBackgroundOpacity = ThemeExportDataJson.numberOf(raw['glassCardBackgroundOpacity'], 100);
    data.appFontPath = ThemeExportDataJson.nullableTextOf(raw['appFontPath']);
    data.selectedCoverAlbumId = ThemeExportDataJson.nullableTextOf(raw['selectedCoverAlbumId']);
    data.coverLoadOnlyWifi = ThemeExportDataJson.boolOf(raw['coverLoadOnlyWifi'], false);
    data.coverUseDefault = ThemeExportDataJson.boolOf(raw['coverUseDefault'], false);
    data.coverShowShadow = ThemeExportDataJson.boolOf(raw['coverShowShadow'], false);
    data.coverShowStroke = ThemeExportDataJson.boolOf(raw['coverShowStroke'], true);
    data.coverDefaultColor = ThemeExportDataJson.boolOf(raw['coverDefaultColor'], true);
    data.coverDefaultImage = ThemeExportDataJson.textOf(raw['coverDefaultImage'], '');
    data.coverTextColor = ThemeExportDataJson.numberOf(raw['coverTextColor'], -16777216);
    data.coverShadowColor = ThemeExportDataJson.numberOf(raw['coverShadowColor'], -16777216);
    data.coverShowName = ThemeExportDataJson.boolOf(raw['coverShowName'], true);
    data.coverShowAuthor = ThemeExportDataJson.boolOf(raw['coverShowAuthor'], true);
    data.coverDefaultImageDark = ThemeExportDataJson.textOf(raw['coverDefaultImageDark'], '');
    data.coverTextColorN = ThemeExportDataJson.numberOf(raw['coverTextColorN'], -1);
    data.coverShadowColorN = ThemeExportDataJson.numberOf(raw['coverShadowColorN'], -1);
    data.coverShowNameN = ThemeExportDataJson.boolOf(raw['coverShowNameN'], true);
    data.coverShowAuthorN = ThemeExportDataJson.boolOf(raw['coverShowAuthorN'], true);
    data.coverInfoOrientation = ThemeExportDataJson.textOf(raw['coverInfoOrientation'], '0');
    return data;
  }

  static fromJson(text: string): ThemeExportData {
    return ThemeExportDataJson.fromJsonObject(
      JSON.parse(text) as Record<string, Object | null>);
  }

  private static textOf(value: Object | null | undefined, fallback: string): string {
    return value === null || value === undefined ? fallback : String(value);
  }

  private static nullableTextOf(value: Object | null | undefined): string | null {
    return value === null || value === undefined ? null : String(value);
  }

  private static boolOf(value: Object | null | undefined, fallback: boolean): boolean {
    if (value === null || value === undefined) {
      return fallback;
    }
    const text: string = String(value);
    return text === 'true' || text === '1';
  }

  private static numberOf(value: Object | null | undefined, fallback: number): number {
    if (value === null || value === undefined) {
      return fallback;
    }
    const parsed: number = Number(value);
    return Number.isFinite(parsed) ? parsed : fallback;
  }
}

/** GSON 的 JsonPrimitive.asString 兜底：null/缺失走默认值（manifest.assets 用） */
export function putStr(out: Record<string, Object>, key: string, value: string | null): void {
  if (value !== null) {
    out[key] = value;
  }
}
