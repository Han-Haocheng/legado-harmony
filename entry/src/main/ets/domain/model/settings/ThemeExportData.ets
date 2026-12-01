/**
 * ThemeExportData —— 上游 domain/model/settings/ThemeExportData.kt（123 行，约 120 个字段）逐项复刻。
 *
 * 形态差异（只此一处，且是必要的）：
 *  - 上游是 @Keep data class，全部字段有默认值；本端字段改用「带默认值的可写字段」而不是
 *    120 个构造参数——它是 JSON 导入导出的载体，按字段赋值/读取才是实际用法（本仓实体类同约定，
 *    见 data/entities/AiChatConversation.ets）。字段名、类型、默认值逐个照抄。
 *  - Float -> number；Int 颜色值 -> number（负值是 ARGB）；String? -> string | null；
 *    Map<String, String>? -> Map<string, string> | null。
 */
export class ThemeExportData {
  appTheme: string = '0';
  themeMode: string = '0';
  isPureBlack: boolean = false;
  composeEngine: string = 'material';
  paletteStyle: string = 'tonalSpot';
  materialVersion: string = 'material3';
  customMode: string | null = 'tonalSpot';
  customContrast: string = 'Default';
  launcherIcon: string = 'ic_launcher';
  isPredictiveBackEnabled: boolean = true;
  fontScale: number = 10;
  enableDeepPersonalization: boolean = false;
  cPrimary: number = 0;
  cNPrimary: number = 0;
  themeColor: number = 0;
  secondaryThemeColor: number = 0;
  primaryTextColor: number = 0;
  secondaryTextColor: number = 0;
  themeBackgroundColor: number = 0;
  labelContainerColor: number = 0;
  themeColorNight: number = 0;
  secondaryThemeColorNight: number = 0;
  primaryTextColorNight: number = 0;
  secondaryTextColorNight: number = 0;
  themeBackgroundColorNight: number = 0;
  labelContainerColorNight: number = 0;
  bookInfoInputColor: number = 0;
  bookInfoFollowCoverColor: boolean = true;
  bookInfoBackgroundBlur: string = 'on';
  bookInfoNetworkCoverBackground: string | null = null;
  bookInfoDefaultCoverBackground: string | null = null;
  bookInfoAuthorSearchFallback: boolean = false;
  containerOpacity: number = 100;
  overrideBaseCardCornerRadius: boolean = false;
  baseCardCornerRadius: number = 16;
  overrideBaseCardBorder: boolean = false;
  baseCardBorderWidth: number = 1;
  baseCardBorderColor: number = 0;
  baseCardBorderColorNight: number = 0;
  disableSplicedColumnGroupCornerRadius: boolean = false;
  enableItemDivider: boolean = false;
  itemDividerWidth: number = 1;
  itemDividerLength: number = 80;
  itemDividerColor: number = 0;
  enableBlur: boolean = false;
  enableProgressiveBlur: boolean = false;
  topBarBlurRadius: number = 24;
  bottomBarBlurRadius: number = 8;
  topBarBlurAlpha: number = 73;
  bottomBarBlurAlpha: number = 40;
  bottomBarLensRadius: number = 24;
  topBarOpacity: number = 100;
  bottomBarOpacity: number = 100;
  enableCustomTagColors: boolean = false;
  customTagColorsJson: string | null = null;
  bookshelfCardColor: number = 0;
  bookshelfCardColorDark: number = 0;
  showHome: boolean = true;
  showDiscovery: boolean = true;
  showRss: boolean = true;
  showStatusBar: boolean = true;
  swipeAnimation: boolean = true;
  showBottomView: boolean = true;
  useFloatingBottomBar: boolean = false;
  useFloatingBottomBarLiquidGlass: boolean = false;
  tabletInterface: string = 'auto';
  labelVisibilityMode: string = 'auto';
  defaultHomePage: string = 'bookshelf';
  mainNavigationOrder: string = 'home,bookshelf,explore,rss,my';
  navIconHome: string = '';
  navIconBookshelf: string = '';
  navIconExplore: string = '';
  navIconRss: string = '';
  navIconMy: string = '';
  navIconHomeSelected: string = '';
  navIconBookshelfSelected: string = '';
  navIconExploreSelected: string = '';
  navIconRssSelected: string = '';
  navIconMySelected: string = '';
  useMiuixMonet: boolean = false;
  useFlexibleTopAppBar: boolean = true;
  topBarButtonStyle: string = 'tonal';
  mergeTopBarActions: boolean = false;
  mochiTopBarLiquidGlass: boolean = true;
  mochiScrollEdgeBlurEnabled: boolean = true;
  miuixTopBarLiquidGlass: boolean = false;
  bgImageLight: string | null = null;
  bgImageDark: string | null = null;
  bgImageBlurring: number = 0;
  bgImageNBlurring: number = 0;
  largeContainerBackgroundImageLight: string | null = null;
  largeContainerBackgroundImageDark: string | null = null;
  itemBackgroundImageLight: string | null = null;
  itemBackgroundImageDark: string | null = null;
  enableContainerBackgroundImage: boolean = false;
  appColumnBackgroundOpacity: number = 100;
  glassCardBackgroundOpacity: number = 100;
  appFontPath: string | null = null;
  selectedCoverAlbumId: string | null = null;
  coverLoadOnlyWifi: boolean = false;
  coverUseDefault: boolean = false;
  coverShowShadow: boolean = false;
  coverShowStroke: boolean = true;
  coverDefaultColor: boolean = true;
  coverDefaultImage: string = '';
  coverTextColor: number = -16777216;
  coverShadowColor: number = -16777216;
  coverShowName: boolean = true;
  coverShowAuthor: boolean = true;
  coverDefaultImageDark: string = '';
  coverTextColorN: number = -1;
  coverShadowColorN: number = -1;
  coverShowNameN: boolean = true;
  coverShowAuthorN: boolean = true;
  coverInfoOrientation: string = '0';
  assets: Map<string, string> | null = null;
}
