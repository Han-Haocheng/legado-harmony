import { PreferKeys } from '../../constant/PreferKeys';

/**
 * 转写上游 `help/storage/BackupConfig.kt` 的配置语义部分：`keyIsNotIgnore` / `dbIsNotIgnored`。
 * 键分组（生成的键名清单）与判定函数在同一个文件里；`when` 分支顺序与上游逐行一致。
 *
 * 边界：4 个 ignoreConfig 的 json 文件读写、`R.string` 标题、`save*Config()` 未转写（见 README §3），
 * 判定入参换成显式的 IgnoreFlags / dbIgnore 映射（`config[key] == true` 口径不变）。
 */
export class IgnoreFlags {
  readonly ignoreReadConfig: boolean;
  readonly ignoreThemeMode: boolean;
  readonly ignoreThemeConfig: boolean;
  readonly ignoreCoverConfig: boolean;
  readonly ignoreBookshelfLayout: boolean;
  readonly ignoreShowRss: boolean;
  readonly ignoreThreadCount: boolean;
  readonly ignoreLocalBook: boolean;
  readonly ignoreManga: boolean;

  constructor(
    ignoreReadConfig: boolean = false,
    ignoreThemeMode: boolean = false,
    ignoreThemeConfig: boolean = false,
    ignoreCoverConfig: boolean = false,
    ignoreBookshelfLayout: boolean = false,
    ignoreShowRss: boolean = false,
    ignoreThreadCount: boolean = false,
    ignoreLocalBook: boolean = false,
    ignoreManga: boolean = false,
  ) {
    this.ignoreReadConfig = ignoreReadConfig;
    this.ignoreThemeMode = ignoreThemeMode;
    this.ignoreThemeConfig = ignoreThemeConfig;
    this.ignoreCoverConfig = ignoreCoverConfig;
    this.ignoreBookshelfLayout = ignoreBookshelfLayout;
    this.ignoreShowRss = ignoreShowRss;
    this.ignoreThreadCount = ignoreThreadCount;
    this.ignoreLocalBook = ignoreLocalBook;
    this.ignoreManga = ignoreManga;
  }

  /** 上游 `ignoreConfig[...] == true` 的 9 个 getter，入参换成「key -> Boolean」表 */
  static of(config: Map<string, boolean>): IgnoreFlags {
    return new IgnoreFlags(
      config.get(BackupKeyGroups.readConfigKey) === true,
      config.get(PreferKeys.themeMode) === true,
      config.get(BackupKeyGroups.themeConfigKey) === true,
      config.get(BackupKeyGroups.coverConfigKey) === true,
      config.get(PreferKeys.bookshelfLayout) === true,
      config.get(PreferKeys.showRss) === true,
      config.get(PreferKeys.threadCount) === true,
      config.get(BackupKeyGroups.localBookKey) === true,
      config.get(BackupKeyGroups.mangaKey) === true,
    );
  }
}

/** 上游 `BackupConfig.dbIsNotIgnored(key, isBackup)`：对应 map 里 == true 表示忽略 */
export function dbIsNotIgnored(
  key: string,
  isBackup: boolean,
  restoreDbIgnoreConfig: Map<string, boolean>,
  backupDbIgnoreConfig: Map<string, boolean>,
): boolean {
  const config = isBackup ? backupDbIgnoreConfig : restoreDbIgnoreConfig;
  return config.get(key) !== true;
}

function inGroup(group: string[], key: string): boolean {
  for (const item of group) {
    if (item === key) {
      return true;
    }
  }
  return false;
}

/** 上游 `BackupConfig.keyIsNotIgnore(key, isBackup)`，when 分支顺序逐行保留 */
export function keyIsNotIgnore(key: string, isBackup: boolean, flags: IgnoreFlags): boolean {
  for (const ignored of BackupKeyGroups.alwaysIgnoredPreferenceKeys) {
    if (ignored === key) {
      return false;
    }
  }
  if (isBackup) {
    if (flags.ignoreReadConfig && inGroup(BackupKeyGroups.readPrefKeys, key)) return false;
    if (flags.ignoreThemeConfig && inGroup(BackupKeyGroups.themePrefKeys, key)) return false;
    if (flags.ignoreCoverConfig && inGroup(BackupKeyGroups.coverPrefKeys, key)) return false;
    if (flags.ignoreBookshelfLayout && inGroup(BackupKeyGroups.bookshelfPrefKeys, key)) return false;
    if (flags.ignoreManga && inGroup(BackupKeyGroups.mangaPrefKeys, key)) return false;
    if (PreferKeys.themeMode === key && flags.ignoreThemeMode) return false;
    if (PreferKeys.showRss === key && flags.ignoreShowRss) return false;
    if (PreferKeys.threadCount === key && flags.ignoreThreadCount) return false;
    return true;
  }
  if (flags.ignoreReadConfig && inGroup(BackupKeyGroups.readPrefKeys, key)) return false;
  if (flags.ignoreThemeConfig && inGroup(BackupKeyGroups.themePrefKeys, key)) return false;
  if (flags.ignoreCoverConfig && inGroup(BackupKeyGroups.coverPrefKeys, key)) return false;
  if (flags.ignoreBookshelfLayout && inGroup(BackupKeyGroups.bookshelfPrefKeys, key)) return false;
  if (flags.ignoreManga && inGroup(BackupKeyGroups.mangaPrefKeys, key)) return false;
  if (PreferKeys.themeMode === key && flags.ignoreThemeMode) return false;
  if (PreferKeys.showRss === key && flags.ignoreShowRss) return false;
  if (PreferKeys.threadCount === key && flags.ignoreThreadCount) return false;
  return true;
}

// ===========================================================================
// 键分组：原 service/backup/model/BackupKeyGroups.ets，批 4 并入本文件（同一上游 BackupConfig.kt）
// ===========================================================================

/**
 * 从上游 \`help/storage/BackupConfig.kt\` 抽出的键分组，字符串值生成自
 * \`constant/PreferKey.kt\` + \`data/local/preferences/LocalPreferences.kt\`（tools/gen_key_groups.py）。
 * 数组顺序与上游一致：\`keyIsNotIgnore\` 只做包含判断，顺序不影响结果，但保留以便与上游逐行对照。
 */
export class BackupKeyGroups {
  static readonly readConfigKey: string = "readConfig";
  static readonly themeConfigKey: string = "themeConfig";
  static readonly coverConfigKey: string = "coverConfig";
  static readonly localBookKey: string = "localBook";
  static readonly mangaKey: string = "mangaConfig";

  static readonly alwaysIgnoredPreferenceKeys: string[] = [
    "defaultCover",
    "defaultCoverDark",
    "backupUri",
    "defaultBookTreeUri",
    "webDavDeviceName",
    "launcherIcon",
    "bitmapCacheSize",
    "webServiceWakeLock",
    "readAloudWakeLock",
    "audioPlayWakeLock",
    "password",
    "__local_ui_status_migrated_to_settings",
    "private_password_salt",
    "private_password_verifier",
    "private_biometric_enabled",
    "private_biometric_envelope",
    "private_biometric_iv",
  ];

  static readonly dbIgnoreKeys: string[] = [
    "bookmark",
    "bookGroup",
    "bookSource",
    "rssSource",
    "rssStar",
    "replaceRule",
    "readRecord",
    "searchHistory",
    "sourceSub",
    "txtTocRule",
    "httpTTS",
    "keyboardAssists",
    "dictRule",
    "homepageModules",
    "homepageCustomSets",
    "highlightRule",
    "highlightTagRule",
    "tagGroupRule",
    "server",
  ];

  static readonly readPrefKeys: string[] = [
    "readStyleSelect",
    "comicStyleSelect",
    "shareLayout",
    "hideStatusBar",
    "hideNavigationBar",
    "autoReadSpeed",
    "readBrightnessMode",
    "readBrightnessControlPosition",
    "clickActionTopLeft",
    "clickActionTopCenter",
    "clickActionTopRight",
    "clickActionMiddleLeft",
    "clickActionMiddleCenter",
    "clickActionMiddleRight",
    "clickActionBottomLeft",
    "clickActionBottomCenter",
    "clickActionBottomRight",
    "readBarStyle",
    "readBarStyleFollowPage",
    "readMenuBgColor",
    "readMenuAccentColor",
    "readMenuContainerColor",
    "readMenuBgColorNight",
    "readMenuAccentColorNight",
    "readMenuContainerColorNight",
    "readMenuTextColor",
    "readMenuTextColorNight",
    "readMenuColorMode",
    "readMenuIconShowText",
    "readMenuIconStyle",
    "readMenuIconItemsPerRow",
    "readMenuIconRowCount",
    "readMenuBottomCornerRadius",
    "readMenuFloatingBottomBar",
    "readMenuTopBarBlurMode",
    "readMenuBottomBarBlurMode",
    "readMenuTopBarLiquidGlassButtons",
    "readMenuTopBarMergeButtons",
    "readMenuTopBarTitleCapsule",
    "readMenuBottomBarLiquidGlassButtons",
    "readMenuFloatingIconLiquidGlass",
    "readMenuTopBarBlurStyle",
    "readMenuBottomBarBlurStyle",
    "readMenuBlurRadius",
    "readMenuBlurAlpha",
    "readMenuBlurColor",
    "readMenuBlurColorNight",
    "readMenuPaletteStyle",
    "readMenuLensRadius",
    "readMenuBorderWidth",
    "readMenuBorderColor",
    "readMenuBorderColorNight",
    "readMenuCustomIcons",
    "titleBarIconStyle",
    "titleBarCustomIcons",
    "titleBarIconPosition",
    "showTitleBarIcons",
    "showMenuIcon",
    "titleBarMode",
    "shouldShowExpandButton",
  ];

  static readonly themePrefKeys: string[] = [
    "colorPrimary",
    "colorPrimaryNight",
    "backgroundImage",
    "backgroundImageBlurring",
    "backgroundImageNight",
    "backgroundImageNightBlurring",
    "colorMD3Primary",
    "colorMD3Secondary",
    "colorMD3PrimaryNight",
    "colorMD3SecondaryNight",
    "paletteStyle",
    "materialVersion",
    "composeEngine",
    "navigationAnimationStyle",
    "textAnimationLevel",
    "customContrast",
    "customMode",
    "useMiuixMonet",
    "containerOpacity",
    "topBarOpacity",
    "bottomBarOpacity",
    "enableBlur",
    "enableProgressiveBlur",
    "topBarBlurRadius",
    "bottomBarBlurRadius",
    "topBarBlurAlpha",
    "bottomBarBlurAlpha",
    "bottomBarLensRadius",
    "useFlexibleTopAppBar",
    "topBarButtonStyle",
    "mergeTopBarActions",
    "mochiTopBarLiquidGlass",
    "mochiScrollEdgeBlurEnabled",
    "miuixTopBarLiquidGlass",
    "bookInfoFollowCoverColor",
    "bookInfoBackgroundBlur",
    "bookInfoNetworkCoverBackground",
    "bookInfoDefaultCoverBackground",
    "bookInfoAuthorSearchFallback",
    "colorBackground",
    "colorBottomBackground",
    "colorBackgroundNight",
    "colorBottomBackgroundNight",
    "enableDeepPersonalization",
    "colorMD3OnSurface",
    "colorMD3OnPrimaryContainer",
    "colorMD3Background",
    "colorMD3SurfaceContainerLow",
    "colorMD3OnSurfaceNight",
    "colorMD3OnPrimaryContainerNight",
    "colorMD3BackgroundNight",
    "colorMD3SurfaceContainerLowNight",
    "eyeProtectionEnabled",
    "colorTemperature",
    "eyeProtectionAutoNight",
    "eyeProtectionSchedule",
    "eyeProtectionStartTime",
    "eyeProtectionEndTime",
  ];

  static readonly bookshelfPrefKeys: string[] = [
    "bookshelfLayout",
    "bookshelfLayoutPortrait",
    "bookshelf_layout_landscape",
    "bookshelfLayoutCompact",
    "bookshelfListCoverCenter",
    "bookshelfListIntroBelowContent",
    "bookshelfShowDivider",
    "bookshelfGridLayout",
    "bookshelfSort",
    "bookshelfSortOrder",
    "bookshelfLayoutGridLandscape",
    "bookshelfLayoutGridPortrait",
    "bookshelfLayoutListLandscape",
    "bookshelfLayoutListPortrait",
    "bookshelfFolderLayoutModePortrait",
    "bookshelfFolderLayoutModeLandscape",
    "bookshelfFolderLayoutGridPortrait",
    "bookshelfFolderLayoutGridLandscape",
    "bookshelfFolderLayoutListPortrait",
    "bookshelfFolderLayoutListLandscape",
    "bookshelfTitleSmallFont",
    "bookshelfTitleCenter",
    "bookshelfTitleMaxLines",
    "bookshelfCoverShadow",
    "bookshelfSearchActionDirectToSearch",
    "bookshelfCardColor",
    "bookshelfCardColorDark",
    "bookshelfGroupListStyle",
    "bookshelfGroupCoverCount",
    "bookshelfListCoverWidth",
    "bookshelfGridCoverWidth",
    "bookshelfGridFixedColumns",
    "bookshelfGridFixedCoverWidth",
    "bookshelfRefreshingLimit",
    "bookshelfShowIntro",
    "bookshelfShowTag",
    "bookshelfShowCustomTags",
    "bookshelfShowSourceTags",
    "bookshelfShowWordCount",
    "bookshelfShowLatestChapter",
    "bookshelfIntroMaxLines",
  ];

  static readonly mangaPrefKeys: string[] = [
    "showMangaUi",
    "mangaScrollMode",
    "webtoonSidePaddingDp",
    "mangaPreDownloadNum",
    "mangaChapterPrefetchCount",
    "mangaAutoOfflineCache",
    "mangaAutoPageSpeed",
    "mangaFooterConfig",
    "disableClickScroll",
    "hideMangaTitle",
    "mangaColorFilter",
    "enableMangaEInk",
    "mangaEInkThreshold",
    "enableMangaGray",
    "doubleHorizontalPage",
    "mouseWheelPage",
    "disableMangaScale",
    "disableMangaScrollAnimation",
    "disableMangaCrossFade",
    "mangaVolumeKeyPage",
    "reverseVolumeKeyPage",
    "mangaLongClick",
    "mangaBackground",
    "mangaClickActionTopLeft",
    "mangaClickActionTopCenter",
    "mangaClickActionTopRight",
    "mangaClickActionMiddleLeft",
    "mangaClickActionMiddleCenter",
    "mangaClickActionMiddleRight",
    "mangaClickActionBottomLeft",
    "mangaClickActionBottomCenter",
    "mangaClickActionBottomRight",
  ];

  static readonly coverPrefKeys: string[] = [
    "useDefaultCover",
    "loadCoverOnlyWifi",
    "coverShowName",
    "coverShowAuthor",
    "coverShowNameN",
    "coverShowAuthorN",
    "coverShowShadow",
    "coverShowStroke",
    "coverTextColor",
    "coverTextColorN",
    "coverShadowColor",
    "coverShadowColorN",
    "coverDefaultColor",
    "coverInfoOrientation",
  ];
}
