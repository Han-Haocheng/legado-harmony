// ReadSettings 的 TS 转写（defaults-b：toGatewayPrefMap 反向映射 + 遗留回退分支）。
// 语义边界：datastore/Flow/compatDs* 是边界桩，但键名与默认值都取自上游真源码（PreferKey.kt / ReadSettings.kt / ReadSettingsRepository.kt）。

export type Prefs = { values: Map<string, string | number | boolean | string[]> };

function readString(prefs: Prefs, key: string, def: string): string {
  const v = prefs.values.get(key);
  return typeof v === "string" ? v : def;
}

function readNumber(prefs: Prefs, key: string, def: number): number {
  const v = prefs.values.get(key);
  return typeof v === "number" ? v : def;
}

function readBoolean(prefs: Prefs, key: string, def: boolean): boolean {
  const v = prefs.values.get(key);
  return typeof v === "boolean" ? v : def;
}

export class ReadSettings {
  screenOrientation: string = "0";
  keepLight: string = "0";
  hideStatusBar: boolean = false;
  hideNavigationBar: boolean = false;
  paddingDisplayCutouts: boolean = false;
  titleBarMode: string = "1";
  menuAlpha: number = 100;
  readBodyToLh: boolean = true;
  defaultSourceChangeAll: boolean = true;
  textFullJustify: boolean = true;
  textBottomJustify: boolean = true;
  adaptSpecialStyle: boolean = true;
  useZhLayout: boolean = false;
  showBrightnessView: string = "0";
  brightnessVwPos: string = "1";
  readBrightness: number = 100;
  brightnessAuto: boolean = true;
  useUnderline: boolean = false;
  readSliderMode: string = "0";
  doubleHorizontalPage: string = "0";
  progressBarBehavior: string = "page";
  mouseWheelPage: boolean = true;
  volumeKeyPage: boolean = true;
  volumeKeyPageOnPlay: boolean = true;
  keyPageOnLongPress: boolean = false;
  swipeToAddBookmark: boolean = false;
  bookmarkBadgeImage: string = "";
  bookmarkBadgeSize: number = 10;
  pageTouchSlop: number = 0;
  sliderVibrator: boolean = false;
  useNewTocSheet: boolean = true;
  maxLengthWithNoToc: number = 3000;
  themeGridColumns: number = 4;
  selectVibrator: boolean = false;
  autoChangeSource: boolean = true;
  autoSuggestDayNight: boolean = false;
  readingAnchorEnabled: boolean = true;
  readAloudDetachReminderEnabled: boolean = false;
  selectText: boolean = true;
  noAnimScrollPage: boolean = false;
  clickImgWay: string = "2";
  optimizeRender: boolean = false;
  disableReturnKey: boolean = false;
  expandTextMenu: boolean = false;
  showSelectMenuIcon: boolean = true;
  textSelectMenuConfig: string = "";
  lastMarkingStyle: string = "";
  showReadTitleAddition: boolean = true;
  autoReadSpeed: number = 10;
  systemTypefaces: number = 0;
  paragraphBubblePackage: string = "builtin_default";
  forceSoftwareParagraphBubble: boolean = false;
  preDownloadNum: number = 10;
  preDownloadNumPrev: number = 0;
  prevKeys: string = "";
  nextKeys: string = "";
  tocUiUseReplace: boolean = false;
  tocCountWords: boolean = true;
  readUrlInBrowser: boolean = false;
  readStyleSelect: number = 0;
  comicStyleSelect: number = 0;
  shareLayout: boolean = false;
  readBarStyleFollowPage: boolean = false;
  readBarStyle: number = 1;
  clickActionTL: number = 2;
  clickActionTC: number = 2;
  clickActionTR: number = 1;
  clickActionML: number = 2;
  clickActionMC: number = 0;
  clickActionMR: number = 1;
  clickActionBL: number = 2;
  clickActionBC: number = 1;
  clickActionBR: number = 1;
  fontFolder: string = "";
  readMenuBgColor: number = 0;
  readMenuAccentColor: number = 0;
  readMenuContainerColor: number = 0;
  readMenuBgColorNight: number = 0;
  readMenuAccentColorNight: number = 0;
  readMenuContainerColorNight: number = 0;
  readMenuTextColor: number = 0;
  readMenuTextColorNight: number = 0;
  readMenuColorMode: number = 1;
  readMenuIconShowText: boolean = false;
  readMenuIconStyle: number = 0;
  titleBarIconStyle: number = 0;
  readMenuIconItemsPerRow: number = 5;
  readMenuIconRowCount: number = 1;
  readMenuBottomCornerRadius: number = 32;
  readMenuFloatingBottomBar: boolean = true;
  readMenuTopBarBlurMode: number = 0;
  readMenuBottomBarBlurMode: number = 0;
  readMenuTopBarLiquidGlassButtons: boolean = false;
  readMenuTopBarMergeButtons: boolean = false;
  readMenuTopBarTitleCapsule: boolean = false;
  readMenuBottomBarLiquidGlassButtons: boolean = false;
  readMenuFloatingIconLiquidGlass: boolean = false;
  readMenuTopBarBlurStyle: number = 0;
  readMenuBottomBarBlurStyle: number = 0;
  readMenuBlurRadius: number = 24;
  readMenuBlurAlpha: number = 85;
  readMenuBlurColor: number = 0;
  readMenuBlurColorNight: number = 0;
  readMenuPaletteStyle: string = "";
  readMenuLensRadius: number = 24;
  readMenuBorderWidth: number = 1;
  readMenuBorderColor: number = 0;
  readMenuBorderColorNight: number = 0;
  readMenuCustomIcons: string = "";
  titleBarCustomIcons: string = "";
  titleBarIconPosition: number = 3;
  showTitleBarIcons: boolean = false;
  chineseConverterType: number = 0;
  showMenuIcon: boolean = false;
  titleBarCompact: boolean = false;
  moreActionsConfig: string = "";
  paragraphCommentHeightPercent: number = 0;

  /** 上游 buildReadSettings()：逐字段按 Keys.*（= PreferKey 字符串）取值，读不到回落默认 */
  static fromPreferences(preferences: Prefs): ReadSettings {
    const s = new ReadSettings();
  s.screenOrientation = readString(preferences, "screenOrientation", "0");
  s.keepLight = readString(preferences, "keep_light", "0");
  s.hideStatusBar = readBoolean(preferences, "hideStatusBar", false);
  s.hideNavigationBar = readBoolean(preferences, "hideNavigationBar", false);
  s.paddingDisplayCutouts = readBoolean(preferences, "paddingDisplayCutouts", false);
  s.titleBarMode = readString(preferences, "titleBarMode", "1");
  s.menuAlpha = readNumber(preferences, "menuAlpha", 100);
  s.readBodyToLh = readBoolean(preferences, "readBodyToLh", true);
  s.defaultSourceChangeAll = readBoolean(preferences, "defaultSourceChangeAll", true);
  s.textFullJustify = readBoolean(preferences, "textFullJustify", true);
  s.textBottomJustify = readBoolean(preferences, "textBottomJustify", true);
  s.adaptSpecialStyle = readBoolean(preferences, "adaptSpecialStyle", true);
  s.useZhLayout = readBoolean(preferences, "useZhLayout", false);
  s.readBrightness = readNumber(preferences, "brightness", 100);
  s.brightnessAuto = readBoolean(preferences, "brightnessAuto", true);
  s.useUnderline = readBoolean(preferences, "useUnderline", false);
  s.readSliderMode = readString(preferences, "read_slider_mode", "0");
  s.doubleHorizontalPage = readString(preferences, "doubleHorizontalPage", "0");
  s.progressBarBehavior = readString(preferences, "progressBarBehavior", "page");
  s.mouseWheelPage = readBoolean(preferences, "mouseWheelPage", true);
  s.volumeKeyPage = readBoolean(preferences, "volumeKeyPage", true);
  s.volumeKeyPageOnPlay = readBoolean(preferences, "volumeKeyPageOnPlay", true);
  s.keyPageOnLongPress = readBoolean(preferences, "keyPageOnLongPress", false);
  s.swipeToAddBookmark = readBoolean(preferences, "swipeToAddBookmark", false);
  s.bookmarkBadgeImage = readString(preferences, "bookmarkBadgeImage", "");
  s.bookmarkBadgeSize = readNumber(preferences, "bookmarkBadgeSize", 10);
  s.pageTouchSlop = readNumber(preferences, "pageTouchSlop", 0);
  s.sliderVibrator = readBoolean(preferences, "sliderVibrator", false);
  s.useNewTocSheet = readBoolean(preferences, "useNewTocSheet", true);
  s.maxLengthWithNoToc = readNumber(preferences, "maxLengthWithNoToc", 3000);
  s.themeGridColumns = readNumber(preferences, "themeGridColumns", 4);
  s.selectVibrator = readBoolean(preferences, "selectVibrator", false);
  s.autoChangeSource = readBoolean(preferences, "autoChangeSource", true);
  s.autoSuggestDayNight = readBoolean(preferences, "autoSuggestDayNight", false);
  s.readingAnchorEnabled = readBoolean(preferences, "readingAnchorEnabled", true);
  s.readAloudDetachReminderEnabled = readBoolean(preferences, "readAloudDetachReminderEnabled", false);
  s.selectText = readBoolean(preferences, "selectText", true);
  s.noAnimScrollPage = readBoolean(preferences, "noAnimScrollPage", false);
  s.clickImgWay = readString(preferences, "clickImgWay", "2");
  s.optimizeRender = readBoolean(preferences, "optimizeRender", false);
  s.disableReturnKey = readBoolean(preferences, "disableReturnKey", false);
  s.expandTextMenu = readBoolean(preferences, "expandTextMenu", false);
  s.showSelectMenuIcon = readBoolean(preferences, "showSelectMenuIcon", true);
  s.textSelectMenuConfig = readString(preferences, "textSelectMenuConfig", "");
  s.lastMarkingStyle = readString(preferences, "lastMarkingStyle", "");
  s.showReadTitleAddition = readBoolean(preferences, "showReadTitleAddition", true);
  s.autoReadSpeed = readNumber(preferences, "autoReadSpeed", 10);
  s.systemTypefaces = readNumber(preferences, "system_typefaces", 0);
  s.paragraphBubblePackage = readString(preferences, "paragraphBubblePackage", "builtin_default");
  s.preDownloadNum = readNumber(preferences, "preDownloadNum", 10);
  s.preDownloadNumPrev = readNumber(preferences, "preDownloadNumPrev", 0);
  s.prevKeys = readString(preferences, "prevKeyCodes", "");
  s.nextKeys = readString(preferences, "nextKeyCodes", "");
  s.tocUiUseReplace = readBoolean(preferences, "tocUiUseReplace", false);
  s.tocCountWords = readBoolean(preferences, "tocCountWords", true);
  s.readUrlInBrowser = readBoolean(preferences, "readUrlInBrowser", false);
  s.comicStyleSelect = readNumber(preferences, "comicStyleSelect", 0);
  s.shareLayout = readBoolean(preferences, "shareLayout", false);
  s.readBarStyleFollowPage = readBoolean(preferences, "readBarStyleFollowPage", false);
  s.readBarStyle = readNumber(preferences, "readBarStyle", 1);
  s.clickActionTL = readNumber(preferences, "clickActionTopLeft", 2);
  s.clickActionTC = readNumber(preferences, "clickActionTopCenter", 2);
  s.clickActionTR = readNumber(preferences, "clickActionTopRight", 1);
  s.clickActionML = readNumber(preferences, "clickActionMiddleLeft", 2);
  s.clickActionMC = readNumber(preferences, "clickActionMiddleCenter", 0);
  s.clickActionMR = readNumber(preferences, "clickActionMiddleRight", 1);
  s.clickActionBL = readNumber(preferences, "clickActionBottomLeft", 2);
  s.clickActionBC = readNumber(preferences, "clickActionBottomCenter", 1);
  s.clickActionBR = readNumber(preferences, "clickActionBottomRight", 1);
  s.fontFolder = readString(preferences, "fontFolder", "");
  s.readMenuBgColor = readNumber(preferences, "readMenuBgColor", 0);
  s.readMenuAccentColor = readNumber(preferences, "readMenuAccentColor", 0);
  s.readMenuContainerColor = readNumber(preferences, "readMenuContainerColor", 0);
  s.readMenuBgColorNight = readNumber(preferences, "readMenuBgColorNight", 0);
  s.readMenuAccentColorNight = readNumber(preferences, "readMenuAccentColorNight", 0);
  s.readMenuContainerColorNight = readNumber(preferences, "readMenuContainerColorNight", 0);
  s.readMenuTextColor = readNumber(preferences, "readMenuTextColor", 0);
  s.readMenuTextColorNight = readNumber(preferences, "readMenuTextColorNight", 0);
  s.readMenuColorMode = readNumber(preferences, "readMenuColorMode", 1);
  s.readMenuIconShowText = readBoolean(preferences, "readMenuIconShowText", false);
  s.readMenuIconStyle = readNumber(preferences, "readMenuIconStyle", 0);
  s.titleBarIconStyle = readNumber(preferences, "titleBarIconStyle", 0);
  s.readMenuIconItemsPerRow = readNumber(preferences, "readMenuIconItemsPerRow", 5);
  s.readMenuIconRowCount = readNumber(preferences, "readMenuIconRowCount", 1);
  s.readMenuBottomCornerRadius = readNumber(preferences, "readMenuBottomCornerRadius", 32);
  s.readMenuFloatingBottomBar = readBoolean(preferences, "readMenuFloatingBottomBar", true);
  s.readMenuTopBarBlurMode = readNumber(preferences, "readMenuTopBarBlurMode", 0);
  s.readMenuBottomBarBlurMode = readNumber(preferences, "readMenuBottomBarBlurMode", 0);
  s.readMenuBottomBarBlurStyle = readNumber(preferences, "readMenuBottomBarBlurStyle", 0);
  s.readMenuBlurRadius = readNumber(preferences, "readMenuBlurRadius", 24);
  s.readMenuBlurAlpha = readNumber(preferences, "readMenuBlurAlpha", 85);
  s.readMenuBlurColor = readNumber(preferences, "readMenuBlurColor", 0);
  s.readMenuBlurColorNight = readNumber(preferences, "readMenuBlurColorNight", 0);
  s.readMenuPaletteStyle = readString(preferences, "readMenuPaletteStyle", "");
  s.readMenuLensRadius = readNumber(preferences, "readMenuLensRadius", 24);
  s.readMenuBorderWidth = readNumber(preferences, "readMenuBorderWidth", 1);
  s.readMenuBorderColor = readNumber(preferences, "readMenuBorderColor", 0);
  s.readMenuBorderColorNight = readNumber(preferences, "readMenuBorderColorNight", 0);
  s.readMenuCustomIcons = readString(preferences, "readMenuCustomIcons", "");
  s.titleBarCustomIcons = readString(preferences, "titleBarCustomIcons", "");
  s.titleBarIconPosition = readNumber(preferences, "titleBarIconPosition", 3);
  s.showTitleBarIcons = readBoolean(preferences, "showTitleBarIcons", false);
  s.chineseConverterType = readNumber(preferences, "chineseConverterType", 0);
  s.showMenuIcon = readBoolean(preferences, "showMenuIcon", false);
  s.titleBarCompact = readBoolean(preferences, "titleBarCompact", false);
  s.moreActionsConfig = readString(preferences, "moreActionsConfig", "");

    s.readStyleSelect = readNumber(preferences, "readStyleSelect", 0);
    // 4 个遗留/依赖分支
    const mode = readString(preferences, "readBrightnessMode", "");
    if (mode.length > 0) {
      s.showBrightnessView = mode;
    } else {
      s.showBrightnessView = readString(preferences, "showBrightnessView", "0");
    }
    const pos = readString(preferences, "readBrightnessControlPosition", "");
    if (pos.length > 0) {
      s.brightnessVwPos = pos;
    } else {
      const legacy = preferences.values.get("brightnessVwPos");
      if (typeof legacy === "string") s.brightnessVwPos = legacy;
      else if (typeof legacy === "boolean") s.brightnessVwPos = legacy ? "1" : "0";
      else s.brightnessVwPos = "1";
    }
    s.comicStyleSelect = readNumber(preferences, "comicStyleSelect", s.readStyleSelect);
    s.readMenuTopBarBlurStyle = readNumber(preferences, "readMenuTopBarBlurStyle", 0);
    return s;
  }

  /** 上游 ReadSettings.toGatewayPrefMap()：字段 -> PreferKey 字符串（顺序同上游 mapOf） */
  toGatewayPrefMap(): [string, string | number | boolean | string[] | null][] {
    const s = this;
    const out: [string, string | number | boolean | string[] | null][] = [
    ["screenOrientation", s.screenOrientation],
    ["keep_light", s.keepLight],
    ["hideStatusBar", s.hideStatusBar],
    ["hideNavigationBar", s.hideNavigationBar],
    ["paddingDisplayCutouts", s.paddingDisplayCutouts],
    ["titleBarMode", s.titleBarMode],
    ["menuAlpha", s.menuAlpha],
    ["readBodyToLh", s.readBodyToLh],
    ["defaultSourceChangeAll", s.defaultSourceChangeAll],
    ["textFullJustify", s.textFullJustify],
    ["textBottomJustify", s.textBottomJustify],
    ["adaptSpecialStyle", s.adaptSpecialStyle],
    ["useZhLayout", s.useZhLayout],
    ["themeGridColumns", s.themeGridColumns],
    ["readBrightnessMode", s.showBrightnessView],
    ["readBrightnessControlPosition", s.brightnessVwPos],
    ["brightness", s.readBrightness],
    ["brightnessAuto", s.brightnessAuto],
    ["useUnderline", s.useUnderline],
    ["read_slider_mode", s.readSliderMode],
    ["doubleHorizontalPage", s.doubleHorizontalPage],
    ["progressBarBehavior", s.progressBarBehavior],
    ["mouseWheelPage", s.mouseWheelPage],
    ["volumeKeyPage", s.volumeKeyPage],
    ["volumeKeyPageOnPlay", s.volumeKeyPageOnPlay],
    ["keyPageOnLongPress", s.keyPageOnLongPress],
    ["swipeToAddBookmark", s.swipeToAddBookmark],
    ["bookmarkBadgeImage", s.bookmarkBadgeImage],
    ["bookmarkBadgeSize", s.bookmarkBadgeSize],
    ["pageTouchSlop", s.pageTouchSlop],
    ["sliderVibrator", s.sliderVibrator],
    ["useNewTocSheet", s.useNewTocSheet],
    ["maxLengthWithNoToc", s.maxLengthWithNoToc],
    ["selectVibrator", s.selectVibrator],
    ["autoChangeSource", s.autoChangeSource],
    ["autoSuggestDayNight", s.autoSuggestDayNight],
    ["readingAnchorEnabled", s.readingAnchorEnabled],
    ["readAloudDetachReminderEnabled", s.readAloudDetachReminderEnabled],
    ["selectText", s.selectText],
    ["noAnimScrollPage", s.noAnimScrollPage],
    ["clickImgWay", s.clickImgWay],
    ["optimizeRender", s.optimizeRender],
    ["disableReturnKey", s.disableReturnKey],
    ["expandTextMenu", s.expandTextMenu],
    ["showSelectMenuIcon", s.showSelectMenuIcon],
    ["textSelectMenuConfig", s.textSelectMenuConfig],
    ["lastMarkingStyle", s.lastMarkingStyle],
    ["showReadTitleAddition", s.showReadTitleAddition],
    ["autoReadSpeed", s.autoReadSpeed],
    ["system_typefaces", s.systemTypefaces],
    ["paragraphBubblePackage", s.paragraphBubblePackage],
    ["forceSoftwareParagraphBubble", s.forceSoftwareParagraphBubble],
    ["paragraphCommentHeightPercent", s.paragraphCommentHeightPercent],
    ["preDownloadNum", s.preDownloadNum],
    ["preDownloadNumPrev", s.preDownloadNumPrev],
    ["prevKeyCodes", s.prevKeys],
    ["nextKeyCodes", s.nextKeys],
    ["tocUiUseReplace", s.tocUiUseReplace],
    ["tocCountWords", s.tocCountWords],
    ["readUrlInBrowser", s.readUrlInBrowser],
    ["readStyleSelect", s.readStyleSelect],
    ["comicStyleSelect", s.comicStyleSelect],
    ["shareLayout", s.shareLayout],
    ["readBarStyleFollowPage", s.readBarStyleFollowPage],
    ["readBarStyle", s.readBarStyle],
    ["clickActionTopLeft", s.clickActionTL],
    ["clickActionTopCenter", s.clickActionTC],
    ["clickActionTopRight", s.clickActionTR],
    ["clickActionMiddleLeft", s.clickActionML],
    ["clickActionMiddleCenter", s.clickActionMC],
    ["clickActionMiddleRight", s.clickActionMR],
    ["clickActionBottomLeft", s.clickActionBL],
    ["clickActionBottomCenter", s.clickActionBC],
    ["clickActionBottomRight", s.clickActionBR],
    ["fontFolder", s.fontFolder],
    ["readMenuBgColor", s.readMenuBgColor],
    ["readMenuAccentColor", s.readMenuAccentColor],
    ["readMenuContainerColor", s.readMenuContainerColor],
    ["readMenuBgColorNight", s.readMenuBgColorNight],
    ["readMenuAccentColorNight", s.readMenuAccentColorNight],
    ["readMenuContainerColorNight", s.readMenuContainerColorNight],
    ["readMenuTextColor", s.readMenuTextColor],
    ["readMenuTextColorNight", s.readMenuTextColorNight],
    ["readMenuColorMode", s.readMenuColorMode],
    ["readMenuIconShowText", s.readMenuIconShowText],
    ["readMenuIconStyle", s.readMenuIconStyle],
    ["titleBarIconStyle", s.titleBarIconStyle],
    ["readMenuIconItemsPerRow", s.readMenuIconItemsPerRow],
    ["readMenuIconRowCount", s.readMenuIconRowCount],
    ["readMenuBottomCornerRadius", s.readMenuBottomCornerRadius],
    ["readMenuFloatingBottomBar", s.readMenuFloatingBottomBar],
    ["readMenuTopBarBlurMode", s.readMenuTopBarBlurMode],
    ["readMenuBottomBarBlurMode", s.readMenuBottomBarBlurMode],
    ["readMenuTopBarLiquidGlassButtons", s.readMenuTopBarLiquidGlassButtons],
    ["readMenuTopBarMergeButtons", s.readMenuTopBarMergeButtons],
    ["readMenuTopBarTitleCapsule", s.readMenuTopBarTitleCapsule],
    ["readMenuBottomBarLiquidGlassButtons", s.readMenuBottomBarLiquidGlassButtons],
    ["readMenuFloatingIconLiquidGlass", s.readMenuFloatingIconLiquidGlass],
    ["readMenuTopBarBlurStyle", s.readMenuTopBarBlurStyle],
    ["readMenuBottomBarBlurStyle", s.readMenuBottomBarBlurStyle],
    ["readMenuBlurRadius", s.readMenuBlurRadius],
    ["readMenuBlurAlpha", s.readMenuBlurAlpha],
    ["readMenuBlurColor", s.readMenuBlurColor],
    ["readMenuBlurColorNight", s.readMenuBlurColorNight],
    ["readMenuPaletteStyle", s.readMenuPaletteStyle],
    ["readMenuLensRadius", s.readMenuLensRadius],
    ["readMenuBorderWidth", s.readMenuBorderWidth],
    ["readMenuBorderColor", s.readMenuBorderColor],
    ["readMenuBorderColorNight", s.readMenuBorderColorNight],
    ["readMenuCustomIcons", s.readMenuCustomIcons],
    ["titleBarCustomIcons", s.titleBarCustomIcons],
    ["titleBarIconPosition", s.titleBarIconPosition],
    ["showTitleBarIcons", s.showTitleBarIcons],
    ["chineseConverterType", s.chineseConverterType],
    ["showMenuIcon", s.showMenuIcon],
    ["titleBarCompact", s.titleBarCompact],
    ["moreActionsConfig", s.moreActionsConfig],
    ];
    return out;
  }
}
