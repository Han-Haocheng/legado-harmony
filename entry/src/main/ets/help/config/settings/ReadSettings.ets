/**
 * 上游 domain/model/settings/ReadSettings.kt（133 行）的 Config 数据类。
 *
 * 字段名、类型、构造默认值逐项照抄上游；read() 对齐 ReadSettingsRepository.kt 的
 * Preferences.buildReadSettings()（键缺失时的回退值 = 见各字段注释）；toPrefMap() 对齐
 * toGatewayPrefMap()。
 *
 * 生成器：help/config/verify/gen-settings.mjs（重新生成会覆盖本文件，手改请改 OVERRIDES）。
 */

import {
  compatDsBoolean, compatDsFloat, compatDsInt, compatDsString, rawPrefValue
} from '../ConfigPrefs';
import type { ConfigPrefs, ConfigValue } from '../ConfigPrefs';
import { PreferKey } from '../../../constant/PreferKey';

/** 上游 ReadSettings.paragraphCommentHeightOptions（0 表示使用书源提供的弹窗高度） */
export const PARAGRAPH_COMMENT_HEIGHT_OPTIONS: number[] = [0, 30, 50, 70, 90, 100];

export class ReadSettings {
  /** screenOrientation */
  screenOrientation: string = '0';
  /** keepLight */
  keepLight: string = '0';
  /** hideStatusBar */
  hideStatusBar: boolean = false;
  /** hideNavigationBar */
  hideNavigationBar: boolean = false;
  /** paddingDisplayCutouts */
  paddingDisplayCutouts: boolean = false;
  /** titleBarMode */
  titleBarMode: string = '1';
  /** menuAlpha */
  menuAlpha: number = 100;
  /** readBodyToLh */
  readBodyToLh: boolean = true;
  /** defaultSourceChangeAll */
  defaultSourceChangeAll: boolean = true;
  /** textFullJustify */
  textFullJustify: boolean = true;
  /** textBottomJustify */
  textBottomJustify: boolean = true;
  /** adaptSpecialStyle */
  adaptSpecialStyle: boolean = true;
  /** useZhLayout */
  useZhLayout: boolean = false;
  /** showBrightnessView */
  showBrightnessView: string = '0';
  /** brightnessVwPos */
  brightnessVwPos: string = '1';
  /** readBrightness */
  readBrightness: number = 100;
  /** brightnessAuto */
  brightnessAuto: boolean = true;
  /** useUnderline */
  useUnderline: boolean = false;
  /** readSliderMode */
  readSliderMode: string = '0';
  /** doubleHorizontalPage */
  doubleHorizontalPage: string = '0';
  /** progressBarBehavior */
  progressBarBehavior: string = 'page';
  /** mouseWheelPage */
  mouseWheelPage: boolean = true;
  /** volumeKeyPage */
  volumeKeyPage: boolean = true;
  /** volumeKeyPageOnPlay */
  volumeKeyPageOnPlay: boolean = true;
  /** keyPageOnLongPress */
  keyPageOnLongPress: boolean = false;
  /** swipeToAddBookmark */
  swipeToAddBookmark: boolean = false;
  /** bookmarkBadgeImage */
  bookmarkBadgeImage: string = '';
  /** bookmarkBadgeSize */
  bookmarkBadgeSize: number = 10;
  /** pageTouchSlop */
  pageTouchSlop: number = 0;
  /** sliderVibrator */
  sliderVibrator: boolean = false;
  /** useNewTocSheet */
  useNewTocSheet: boolean = true;
  /** maxLengthWithNoToc */
  maxLengthWithNoToc: number = 3000;
  /** 阅读主题弹窗（背景网格）的列数。 */
  themeGridColumns: number = 4;
  /** selectVibrator */
  selectVibrator: boolean = false;
  /** autoChangeSource */
  autoChangeSource: boolean = true;
  /** autoSuggestDayNight */
  autoSuggestDayNight: boolean = false;
  /** readingAnchorEnabled */
  readingAnchorEnabled: boolean = true;
  /** readAloudDetachReminderEnabled */
  readAloudDetachReminderEnabled: boolean = false;
  /** selectText */
  selectText: boolean = true;
  /** noAnimScrollPage */
  noAnimScrollPage: boolean = false;
  /** clickImgWay */
  clickImgWay: string = '2';
  /** optimizeRender */
  optimizeRender: boolean = false;
  /** disableReturnKey */
  disableReturnKey: boolean = false;
  /** expandTextMenu */
  expandTextMenu: boolean = false;
  /** showSelectMenuIcon */
  showSelectMenuIcon: boolean = true;
  /** textSelectMenuConfig */
  textSelectMenuConfig: string = '';
  /** lastMarkingStyle */
  lastMarkingStyle: string = '';
  /** showReadTitleAddition */
  showReadTitleAddition: boolean = true;
  /** autoReadSpeed */
  autoReadSpeed: number = 10;
  /** systemTypefaces */
  systemTypefaces: number = 0;
  /** 当前生效的段评气泡包目录名（`bubblePackages/<dirName>`）。 */
  paragraphBubblePackage: string = 'builtin_default';
  /** 正文里图片形式的段评入口是否强制改用软件气泡渲染。 */
  forceSoftwareParagraphBubble: boolean = false;
  /** preDownloadNum */
  preDownloadNum: number = 10;
  /** preDownloadNumPrev */
  preDownloadNumPrev: number = 0;
  /** prevKeys */
  prevKeys: string = '';
  /** nextKeys */
  nextKeys: string = '';
  /** tocUiUseReplace */
  tocUiUseReplace: boolean = false;
  /** tocCountWords */
  tocCountWords: boolean = true;
  /** readUrlInBrowser */
  readUrlInBrowser: boolean = false;
  /** readStyleSelect */
  readStyleSelect: number = 0;
  /** comicStyleSelect */
  comicStyleSelect: number = 0;
  /** shareLayout */
  shareLayout: boolean = false;
  /** readBarStyleFollowPage */
  readBarStyleFollowPage: boolean = false;
  /** readBarStyle */
  readBarStyle: number = 1;
  /** clickActionTL */
  clickActionTL: number = 2;
  /** clickActionTC */
  clickActionTC: number = 2;
  /** clickActionTR */
  clickActionTR: number = 1;
  /** clickActionML */
  clickActionML: number = 2;
  /** clickActionMC */
  clickActionMC: number = 0;
  /** clickActionMR */
  clickActionMR: number = 1;
  /** clickActionBL */
  clickActionBL: number = 2;
  /** clickActionBC */
  clickActionBC: number = 1;
  /** clickActionBR */
  clickActionBR: number = 1;
  /** fontFolder */
  fontFolder: string = '';
  /** readMenuBgColor */
  readMenuBgColor: number = 0;
  /** readMenuAccentColor */
  readMenuAccentColor: number = 0;
  /** readMenuContainerColor */
  readMenuContainerColor: number = 0;
  /** readMenuBgColorNight */
  readMenuBgColorNight: number = 0;
  /** readMenuAccentColorNight */
  readMenuAccentColorNight: number = 0;
  /** readMenuContainerColorNight */
  readMenuContainerColorNight: number = 0;
  /** readMenuTextColor */
  readMenuTextColor: number = 0;
  /** readMenuTextColorNight */
  readMenuTextColorNight: number = 0;
  /** readMenuColorMode */
  readMenuColorMode: number = 1;
  /** readMenuIconShowText */
  readMenuIconShowText: boolean = false;
  /** readMenuIconStyle */
  readMenuIconStyle: number = 0;
  /** titleBarIconStyle */
  titleBarIconStyle: number = 0;
  /** readMenuIconItemsPerRow */
  readMenuIconItemsPerRow: number = 5;
  /** readMenuIconRowCount */
  readMenuIconRowCount: number = 1;
  /** readMenuBottomCornerRadius */
  readMenuBottomCornerRadius: number = 32;
  /** readMenuFloatingBottomBar */
  readMenuFloatingBottomBar: boolean = true;
  /** readMenuTopBarBlurMode */
  readMenuTopBarBlurMode: number = 0;
  /** readMenuBottomBarBlurMode */
  readMenuBottomBarBlurMode: number = 0;
  /** readMenuTopBarLiquidGlassButtons */
  readMenuTopBarLiquidGlassButtons: boolean = false;
  /** readMenuTopBarMergeButtons */
  readMenuTopBarMergeButtons: boolean = false;
  /** readMenuTopBarTitleCapsule */
  readMenuTopBarTitleCapsule: boolean = false;
  /** readMenuBottomBarLiquidGlassButtons */
  readMenuBottomBarLiquidGlassButtons: boolean = false;
  /** readMenuFloatingIconLiquidGlass */
  readMenuFloatingIconLiquidGlass: boolean = false;
  /** readMenuTopBarBlurStyle */
  readMenuTopBarBlurStyle: number = 0;
  /** readMenuBottomBarBlurStyle */
  readMenuBottomBarBlurStyle: number = 0;
  /** readMenuBlurRadius */
  readMenuBlurRadius: number = 24;
  /** readMenuBlurAlpha */
  readMenuBlurAlpha: number = 85;
  /** readMenuBlurColor */
  readMenuBlurColor: number = 0;
  /** readMenuBlurColorNight */
  readMenuBlurColorNight: number = 0;
  /** readMenuPaletteStyle */
  readMenuPaletteStyle: string = '';
  /** readMenuLensRadius */
  readMenuLensRadius: number = 24;
  /** readMenuBorderWidth */
  readMenuBorderWidth: number = 1;
  /** readMenuBorderColor */
  readMenuBorderColor: number = 0;
  /** readMenuBorderColorNight */
  readMenuBorderColorNight: number = 0;
  /** readMenuCustomIcons */
  readMenuCustomIcons: string = '';
  /** titleBarCustomIcons */
  titleBarCustomIcons: string = '';
  /** titleBarIconPosition */
  titleBarIconPosition: number = 3;
  /** showTitleBarIcons */
  showTitleBarIcons: boolean = false;
  /** chineseConverterType */
  chineseConverterType: number = 0;
  /** showMenuIcon */
  showMenuIcon: boolean = false;
  /** titleBarCompact */
  titleBarCompact: boolean = false;
  /** moreActionsConfig */
  moreActionsConfig: string = '';
  /** 0 表示使用书源提供的弹窗高度。 */
  paragraphCommentHeightPercent: number = 0;

  /**
   * 上游 Preferences.buildReadSettings()：键不存在 / 存储类型漂移时回落到与构造默认值相同的值。
   * 键名与回退值逐项对齐上游，不做二次归一化。
   */
  static read(prefs: ConfigPrefs): ReadSettings {
    const s: ReadSettings = new ReadSettings();
    s.screenOrientation = compatDsString(prefs, PreferKey.screenOrientation, '0');
    s.keepLight = compatDsString(prefs, PreferKey.keepLight, '0');
    s.hideStatusBar = compatDsBoolean(prefs, PreferKey.hideStatusBar, false);
    s.hideNavigationBar = compatDsBoolean(prefs, PreferKey.hideNavigationBar, false);
    s.paddingDisplayCutouts = compatDsBoolean(prefs, PreferKey.paddingDisplayCutouts, false);
    s.titleBarMode = compatDsString(prefs, PreferKey.titleBarMode, '1');
    s.menuAlpha = compatDsInt(prefs, PreferKey.menuAlpha, 100);
    s.readBodyToLh = compatDsBoolean(prefs, PreferKey.readBodyToLh, true);
    s.defaultSourceChangeAll = compatDsBoolean(prefs, PreferKey.defaultSourceChangeAll, true);
    s.textFullJustify = compatDsBoolean(prefs, PreferKey.textFullJustify, true);
    s.textBottomJustify = compatDsBoolean(prefs, PreferKey.textBottomJustify, true);
    s.adaptSpecialStyle = compatDsBoolean(prefs, PreferKey.adaptSpecialStyle, true);
    s.useZhLayout = compatDsBoolean(prefs, PreferKey.useZhLayout, false);
    const legacyShowBrightnessView: ConfigValue | undefined = rawPrefValue(prefs, PreferKey.showBrightnessView);
    const legacyShowBrightnessViewStr: string = typeof legacyShowBrightnessView === 'string' ? legacyShowBrightnessView : '0';
    s.showBrightnessView = compatDsString(prefs, PreferKey.readBrightnessMode, legacyShowBrightnessViewStr);
    const legacyBrightnessPos: ConfigValue | undefined = rawPrefValue(prefs, PreferKey.brightnessVwPos);
    let legacyBrightnessPosStr: string | null = null;
    if (typeof legacyBrightnessPos === 'string') {
      legacyBrightnessPosStr = legacyBrightnessPos;
    } else if (typeof legacyBrightnessPos === 'boolean') {
      legacyBrightnessPosStr = legacyBrightnessPos ? '1' : '0';
    }
    s.brightnessVwPos = compatDsString(prefs, PreferKey.readBrightnessControlPosition, legacyBrightnessPosStr !== null ? legacyBrightnessPosStr : '1');
    s.readBrightness = compatDsInt(prefs, PreferKey.brightness, 100);
    s.brightnessAuto = compatDsBoolean(prefs, PreferKey.brightnessAuto, true);
    s.useUnderline = compatDsBoolean(prefs, PreferKey.useUnderline, false);
    s.readSliderMode = compatDsString(prefs, PreferKey.readSliderMode, '0');
    s.doubleHorizontalPage = compatDsString(prefs, PreferKey.doublePageHorizontal, '0');
    s.progressBarBehavior = compatDsString(prefs, PreferKey.progressBarBehavior, 'page');
    s.mouseWheelPage = compatDsBoolean(prefs, PreferKey.mouseWheelPage, true);
    s.volumeKeyPage = compatDsBoolean(prefs, PreferKey.volumeKeyPage, true);
    s.volumeKeyPageOnPlay = compatDsBoolean(prefs, PreferKey.volumeKeyPageOnPlay, true);
    s.keyPageOnLongPress = compatDsBoolean(prefs, PreferKey.keyPageOnLongPress, false);
    s.swipeToAddBookmark = compatDsBoolean(prefs, PreferKey.swipeToAddBookmark, false);
    s.bookmarkBadgeImage = compatDsString(prefs, PreferKey.bookmarkBadgeImage, '');
    s.bookmarkBadgeSize = compatDsInt(prefs, PreferKey.bookmarkBadgeSize, 10);
    s.pageTouchSlop = compatDsInt(prefs, PreferKey.pageTouchSlop, 0);
    s.sliderVibrator = compatDsBoolean(prefs, PreferKey.sliderVibrator, false);
    s.useNewTocSheet = compatDsBoolean(prefs, PreferKey.useNewTocSheet, true);
    s.maxLengthWithNoToc = compatDsInt(prefs, PreferKey.maxLengthWithNoToc, 3000);
    s.themeGridColumns = compatDsInt(prefs, PreferKey.themeGridColumns, 4);
    s.selectVibrator = compatDsBoolean(prefs, PreferKey.selectVibrator, false);
    s.autoChangeSource = compatDsBoolean(prefs, PreferKey.autoChangeSource, true);
    s.autoSuggestDayNight = compatDsBoolean(prefs, PreferKey.autoSuggestDayNight, false);
    s.readingAnchorEnabled = compatDsBoolean(prefs, PreferKey.readingAnchorEnabled, true);
    s.readAloudDetachReminderEnabled = compatDsBoolean(prefs, PreferKey.readAloudDetachReminderEnabled, false);
    s.selectText = compatDsBoolean(prefs, PreferKey.selectText, true);
    s.noAnimScrollPage = compatDsBoolean(prefs, PreferKey.noAnimScrollPage, false);
    s.clickImgWay = compatDsString(prefs, PreferKey.clickImgWay, '2');
    s.optimizeRender = compatDsBoolean(prefs, PreferKey.optimizeRender, false);
    s.disableReturnKey = compatDsBoolean(prefs, PreferKey.disableReturnKey, false);
    s.expandTextMenu = compatDsBoolean(prefs, PreferKey.expandTextMenu, false);
    s.showSelectMenuIcon = compatDsBoolean(prefs, PreferKey.showSelectMenuIcon, true);
    s.textSelectMenuConfig = compatDsString(prefs, PreferKey.textSelectMenuConfig, '');
    s.lastMarkingStyle = compatDsString(prefs, PreferKey.lastMarkingStyle, '');
    s.showReadTitleAddition = compatDsBoolean(prefs, PreferKey.showReadTitleAddition, true);
    s.autoReadSpeed = compatDsInt(prefs, PreferKey.autoReadSpeed, 10);
    s.systemTypefaces = compatDsInt(prefs, PreferKey.systemTypefaces, 0);
    s.paragraphBubblePackage = compatDsString(prefs, PreferKey.paragraphBubblePackage, 'builtin_default');
    s.forceSoftwareParagraphBubble = compatDsBoolean(prefs, PreferKey.forceSoftwareParagraphBubble, false);
    s.preDownloadNum = compatDsInt(prefs, PreferKey.preDownloadNum, 10);
    s.preDownloadNumPrev = compatDsInt(prefs, PreferKey.preDownloadNumPrev, 0);
    s.prevKeys = compatDsString(prefs, PreferKey.prevKeys, '');
    s.nextKeys = compatDsString(prefs, PreferKey.nextKeys, '');
    s.tocUiUseReplace = compatDsBoolean(prefs, PreferKey.tocUiUseReplace, false);
    s.tocCountWords = compatDsBoolean(prefs, PreferKey.tocCountWords, true);
    s.readUrlInBrowser = compatDsBoolean(prefs, PreferKey.readUrlOpenInBrowser, false);
    const readStyleSelectValue: number = compatDsInt(prefs, PreferKey.readStyleSelect, 0);
    s.readStyleSelect = readStyleSelectValue;
    const comicStyleSelectValue: number = compatDsInt(prefs, PreferKey.comicStyleSelect, readStyleSelectValue);
    s.comicStyleSelect = comicStyleSelectValue;
    s.shareLayout = compatDsBoolean(prefs, PreferKey.shareLayout, false);
    s.readBarStyleFollowPage = compatDsBoolean(prefs, PreferKey.readBarStyleFollowPage, false);
    s.readBarStyle = compatDsInt(prefs, PreferKey.readBarStyle, 1);
    s.clickActionTL = compatDsInt(prefs, PreferKey.clickActionTL, 2);
    s.clickActionTC = compatDsInt(prefs, PreferKey.clickActionTC, 2);
    s.clickActionTR = compatDsInt(prefs, PreferKey.clickActionTR, 1);
    s.clickActionML = compatDsInt(prefs, PreferKey.clickActionML, 2);
    s.clickActionMC = compatDsInt(prefs, PreferKey.clickActionMC, 0);
    s.clickActionMR = compatDsInt(prefs, PreferKey.clickActionMR, 1);
    s.clickActionBL = compatDsInt(prefs, PreferKey.clickActionBL, 2);
    s.clickActionBC = compatDsInt(prefs, PreferKey.clickActionBC, 1);
    s.clickActionBR = compatDsInt(prefs, PreferKey.clickActionBR, 1);
    s.fontFolder = compatDsString(prefs, PreferKey.fontFolder, '');
    s.readMenuBgColor = compatDsInt(prefs, PreferKey.readMenuBgColor, 0);
    s.readMenuAccentColor = compatDsInt(prefs, PreferKey.readMenuAccentColor, 0);
    s.readMenuContainerColor = compatDsInt(prefs, PreferKey.readMenuContainerColor, 0);
    s.readMenuBgColorNight = compatDsInt(prefs, PreferKey.readMenuBgColorNight, 0);
    s.readMenuAccentColorNight = compatDsInt(prefs, PreferKey.readMenuAccentColorNight, 0);
    s.readMenuContainerColorNight = compatDsInt(prefs, PreferKey.readMenuContainerColorNight, 0);
    s.readMenuTextColor = compatDsInt(prefs, PreferKey.readMenuTextColor, 0);
    s.readMenuTextColorNight = compatDsInt(prefs, PreferKey.readMenuTextColorNight, 0);
    s.readMenuColorMode = compatDsInt(prefs, PreferKey.readMenuColorMode, 1);
    s.readMenuIconShowText = compatDsBoolean(prefs, PreferKey.readMenuIconShowText, false);
    s.readMenuIconStyle = compatDsInt(prefs, PreferKey.readMenuIconStyle, 0);
    s.titleBarIconStyle = compatDsInt(prefs, PreferKey.titleBarIconStyle, 0);
    s.readMenuIconItemsPerRow = compatDsInt(prefs, PreferKey.readMenuIconItemsPerRow, 5);
    s.readMenuIconRowCount = compatDsInt(prefs, PreferKey.readMenuIconRowCount, 1);
    s.readMenuBottomCornerRadius = compatDsInt(prefs, PreferKey.readMenuBottomCornerRadius, 32);
    s.readMenuFloatingBottomBar = compatDsBoolean(prefs, PreferKey.readMenuFloatingBottomBar, true);
    s.readMenuTopBarBlurMode = compatDsInt(prefs, PreferKey.readMenuTopBarBlurMode, 0);
    s.readMenuBottomBarBlurMode = compatDsInt(prefs, PreferKey.readMenuBottomBarBlurMode, 0);
    s.readMenuTopBarLiquidGlassButtons = compatDsBoolean(prefs, PreferKey.readMenuTopBarLiquidGlassButtons, false);
    s.readMenuTopBarMergeButtons = compatDsBoolean(prefs, PreferKey.readMenuTopBarMergeButtons, false);
    s.readMenuTopBarTitleCapsule = compatDsBoolean(prefs, PreferKey.readMenuTopBarTitleCapsule, false);
    s.readMenuBottomBarLiquidGlassButtons = compatDsBoolean(prefs, PreferKey.readMenuBottomBarLiquidGlassButtons, false);
    s.readMenuFloatingIconLiquidGlass = compatDsBoolean(prefs, PreferKey.readMenuFloatingIconLiquidGlass, false);
    s.readMenuTopBarBlurStyle = compatDsInt(prefs, PreferKey.readMenuTopBarBlurStyle, 0);
    s.readMenuBottomBarBlurStyle = compatDsInt(prefs, PreferKey.readMenuBottomBarBlurStyle, 0);
    s.readMenuBlurRadius = compatDsInt(prefs, PreferKey.readMenuBlurRadius, 24);
    s.readMenuBlurAlpha = compatDsInt(prefs, PreferKey.readMenuBlurAlpha, 85);
    s.readMenuBlurColor = compatDsInt(prefs, PreferKey.readMenuBlurColor, 0);
    s.readMenuBlurColorNight = compatDsInt(prefs, PreferKey.readMenuBlurColorNight, 0);
    s.readMenuPaletteStyle = compatDsString(prefs, PreferKey.readMenuPaletteStyle, '');
    s.readMenuLensRadius = compatDsFloat(prefs, PreferKey.readMenuLensRadius, 24);
    s.readMenuBorderWidth = compatDsInt(prefs, PreferKey.readMenuBorderWidth, 1);
    s.readMenuBorderColor = compatDsInt(prefs, PreferKey.readMenuBorderColor, 0);
    s.readMenuBorderColorNight = compatDsInt(prefs, PreferKey.readMenuBorderColorNight, 0);
    s.readMenuCustomIcons = compatDsString(prefs, PreferKey.readMenuCustomIcons, '');
    s.titleBarCustomIcons = compatDsString(prefs, PreferKey.titleBarCustomIcons, '');
    s.titleBarIconPosition = compatDsInt(prefs, PreferKey.titleBarIconPosition, 3);
    s.showTitleBarIcons = compatDsBoolean(prefs, PreferKey.showTitleBarIcons, false);
    s.chineseConverterType = compatDsInt(prefs, PreferKey.chineseConverterType, 0);
    s.showMenuIcon = compatDsBoolean(prefs, PreferKey.showMenuIcon, false);
    s.titleBarCompact = compatDsBoolean(prefs, PreferKey.titleBarCompact, false);
    s.moreActionsConfig = compatDsString(prefs, PreferKey.moreActionsConfig, '');
    const rawHeightPercent: number = compatDsInt(prefs, PreferKey.paragraphCommentHeightPercent, 0);
    s.paragraphCommentHeightPercent = PARAGRAPH_COMMENT_HEIGHT_OPTIONS.indexOf(rawHeightPercent) >= 0
      ? rawHeightPercent
      : 0;
    return s;
  }

  /**
   * 上游 toGatewayPrefMap()：字段 -> 持久化键。
   * 上游表里没有的字段这里同样没有（update 时不会被写入），缺口见 README。
   */
  toPrefMap(): Map<string, ConfigValue> {
    const values: Map<string, ConfigValue> = new Map<string, ConfigValue>();
    values.set(PreferKey.screenOrientation, this.screenOrientation);
    values.set(PreferKey.keepLight, this.keepLight);
    values.set(PreferKey.hideStatusBar, this.hideStatusBar);
    values.set(PreferKey.hideNavigationBar, this.hideNavigationBar);
    values.set(PreferKey.paddingDisplayCutouts, this.paddingDisplayCutouts);
    values.set(PreferKey.titleBarMode, this.titleBarMode);
    values.set(PreferKey.menuAlpha, this.menuAlpha);
    values.set(PreferKey.readBodyToLh, this.readBodyToLh);
    values.set(PreferKey.defaultSourceChangeAll, this.defaultSourceChangeAll);
    values.set(PreferKey.textFullJustify, this.textFullJustify);
    values.set(PreferKey.textBottomJustify, this.textBottomJustify);
    values.set(PreferKey.adaptSpecialStyle, this.adaptSpecialStyle);
    values.set(PreferKey.useZhLayout, this.useZhLayout);
    values.set(PreferKey.themeGridColumns, this.themeGridColumns);
    values.set(PreferKey.readBrightnessMode, this.showBrightnessView);
    values.set(PreferKey.readBrightnessControlPosition, this.brightnessVwPos);
    values.set(PreferKey.brightness, this.readBrightness);
    values.set(PreferKey.brightnessAuto, this.brightnessAuto);
    values.set(PreferKey.useUnderline, this.useUnderline);
    values.set(PreferKey.readSliderMode, this.readSliderMode);
    values.set(PreferKey.doublePageHorizontal, this.doubleHorizontalPage);
    values.set(PreferKey.progressBarBehavior, this.progressBarBehavior);
    values.set(PreferKey.mouseWheelPage, this.mouseWheelPage);
    values.set(PreferKey.volumeKeyPage, this.volumeKeyPage);
    values.set(PreferKey.volumeKeyPageOnPlay, this.volumeKeyPageOnPlay);
    values.set(PreferKey.keyPageOnLongPress, this.keyPageOnLongPress);
    values.set(PreferKey.swipeToAddBookmark, this.swipeToAddBookmark);
    values.set(PreferKey.bookmarkBadgeImage, this.bookmarkBadgeImage);
    values.set(PreferKey.bookmarkBadgeSize, this.bookmarkBadgeSize);
    values.set(PreferKey.pageTouchSlop, this.pageTouchSlop);
    values.set(PreferKey.sliderVibrator, this.sliderVibrator);
    values.set(PreferKey.useNewTocSheet, this.useNewTocSheet);
    values.set(PreferKey.maxLengthWithNoToc, this.maxLengthWithNoToc);
    values.set(PreferKey.selectVibrator, this.selectVibrator);
    values.set(PreferKey.autoChangeSource, this.autoChangeSource);
    values.set(PreferKey.autoSuggestDayNight, this.autoSuggestDayNight);
    values.set(PreferKey.readingAnchorEnabled, this.readingAnchorEnabled);
    values.set(PreferKey.readAloudDetachReminderEnabled, this.readAloudDetachReminderEnabled);
    values.set(PreferKey.selectText, this.selectText);
    values.set(PreferKey.noAnimScrollPage, this.noAnimScrollPage);
    values.set(PreferKey.clickImgWay, this.clickImgWay);
    values.set(PreferKey.optimizeRender, this.optimizeRender);
    values.set(PreferKey.disableReturnKey, this.disableReturnKey);
    values.set(PreferKey.expandTextMenu, this.expandTextMenu);
    values.set(PreferKey.showSelectMenuIcon, this.showSelectMenuIcon);
    values.set(PreferKey.textSelectMenuConfig, this.textSelectMenuConfig);
    values.set(PreferKey.lastMarkingStyle, this.lastMarkingStyle);
    values.set(PreferKey.showReadTitleAddition, this.showReadTitleAddition);
    values.set(PreferKey.autoReadSpeed, this.autoReadSpeed);
    values.set(PreferKey.systemTypefaces, this.systemTypefaces);
    values.set(PreferKey.paragraphBubblePackage, this.paragraphBubblePackage);
    values.set(PreferKey.forceSoftwareParagraphBubble, this.forceSoftwareParagraphBubble);
    values.set(PreferKey.paragraphCommentHeightPercent, this.paragraphCommentHeightPercent);
    values.set(PreferKey.preDownloadNum, this.preDownloadNum);
    values.set(PreferKey.preDownloadNumPrev, this.preDownloadNumPrev);
    values.set(PreferKey.prevKeys, this.prevKeys);
    values.set(PreferKey.nextKeys, this.nextKeys);
    values.set(PreferKey.tocUiUseReplace, this.tocUiUseReplace);
    values.set(PreferKey.tocCountWords, this.tocCountWords);
    values.set(PreferKey.readUrlOpenInBrowser, this.readUrlInBrowser);
    values.set(PreferKey.readStyleSelect, this.readStyleSelect);
    values.set(PreferKey.comicStyleSelect, this.comicStyleSelect);
    values.set(PreferKey.shareLayout, this.shareLayout);
    values.set(PreferKey.readBarStyleFollowPage, this.readBarStyleFollowPage);
    values.set(PreferKey.readBarStyle, this.readBarStyle);
    values.set(PreferKey.clickActionTL, this.clickActionTL);
    values.set(PreferKey.clickActionTC, this.clickActionTC);
    values.set(PreferKey.clickActionTR, this.clickActionTR);
    values.set(PreferKey.clickActionML, this.clickActionML);
    values.set(PreferKey.clickActionMC, this.clickActionMC);
    values.set(PreferKey.clickActionMR, this.clickActionMR);
    values.set(PreferKey.clickActionBL, this.clickActionBL);
    values.set(PreferKey.clickActionBC, this.clickActionBC);
    values.set(PreferKey.clickActionBR, this.clickActionBR);
    values.set(PreferKey.fontFolder, this.fontFolder);
    values.set(PreferKey.readMenuBgColor, this.readMenuBgColor);
    values.set(PreferKey.readMenuAccentColor, this.readMenuAccentColor);
    values.set(PreferKey.readMenuContainerColor, this.readMenuContainerColor);
    values.set(PreferKey.readMenuBgColorNight, this.readMenuBgColorNight);
    values.set(PreferKey.readMenuAccentColorNight, this.readMenuAccentColorNight);
    values.set(PreferKey.readMenuContainerColorNight, this.readMenuContainerColorNight);
    values.set(PreferKey.readMenuTextColor, this.readMenuTextColor);
    values.set(PreferKey.readMenuTextColorNight, this.readMenuTextColorNight);
    values.set(PreferKey.readMenuColorMode, this.readMenuColorMode);
    values.set(PreferKey.readMenuIconShowText, this.readMenuIconShowText);
    values.set(PreferKey.readMenuIconStyle, this.readMenuIconStyle);
    values.set(PreferKey.titleBarIconStyle, this.titleBarIconStyle);
    values.set(PreferKey.readMenuIconItemsPerRow, this.readMenuIconItemsPerRow);
    values.set(PreferKey.readMenuIconRowCount, this.readMenuIconRowCount);
    values.set(PreferKey.readMenuBottomCornerRadius, this.readMenuBottomCornerRadius);
    values.set(PreferKey.readMenuFloatingBottomBar, this.readMenuFloatingBottomBar);
    values.set(PreferKey.readMenuTopBarBlurMode, this.readMenuTopBarBlurMode);
    values.set(PreferKey.readMenuBottomBarBlurMode, this.readMenuBottomBarBlurMode);
    values.set(PreferKey.readMenuTopBarLiquidGlassButtons, this.readMenuTopBarLiquidGlassButtons);
    values.set(PreferKey.readMenuTopBarMergeButtons, this.readMenuTopBarMergeButtons);
    values.set(PreferKey.readMenuTopBarTitleCapsule, this.readMenuTopBarTitleCapsule);
    values.set(PreferKey.readMenuBottomBarLiquidGlassButtons, this.readMenuBottomBarLiquidGlassButtons);
    values.set(PreferKey.readMenuFloatingIconLiquidGlass, this.readMenuFloatingIconLiquidGlass);
    values.set(PreferKey.readMenuTopBarBlurStyle, this.readMenuTopBarBlurStyle);
    values.set(PreferKey.readMenuBottomBarBlurStyle, this.readMenuBottomBarBlurStyle);
    values.set(PreferKey.readMenuBlurRadius, this.readMenuBlurRadius);
    values.set(PreferKey.readMenuBlurAlpha, this.readMenuBlurAlpha);
    values.set(PreferKey.readMenuBlurColor, this.readMenuBlurColor);
    values.set(PreferKey.readMenuBlurColorNight, this.readMenuBlurColorNight);
    values.set(PreferKey.readMenuPaletteStyle, this.readMenuPaletteStyle);
    values.set(PreferKey.readMenuLensRadius, this.readMenuLensRadius);
    values.set(PreferKey.readMenuBorderWidth, this.readMenuBorderWidth);
    values.set(PreferKey.readMenuBorderColor, this.readMenuBorderColor);
    values.set(PreferKey.readMenuBorderColorNight, this.readMenuBorderColorNight);
    values.set(PreferKey.readMenuCustomIcons, this.readMenuCustomIcons);
    values.set(PreferKey.titleBarCustomIcons, this.titleBarCustomIcons);
    values.set(PreferKey.titleBarIconPosition, this.titleBarIconPosition);
    values.set(PreferKey.showTitleBarIcons, this.showTitleBarIcons);
    values.set(PreferKey.chineseConverterType, this.chineseConverterType);
    values.set(PreferKey.showMenuIcon, this.showMenuIcon);
    values.set(PreferKey.titleBarCompact, this.titleBarCompact);
    values.set(PreferKey.moreActionsConfig, this.moreActionsConfig);
    return values;
  }

  /** 上游 data class copy()：逐字段赋值（集合 / 对象引用共享，与上游浅拷贝一致）。 */
  clone(): ReadSettings {
    const copy: ReadSettings = new ReadSettings();
    copy.screenOrientation = this.screenOrientation;
    copy.keepLight = this.keepLight;
    copy.hideStatusBar = this.hideStatusBar;
    copy.hideNavigationBar = this.hideNavigationBar;
    copy.paddingDisplayCutouts = this.paddingDisplayCutouts;
    copy.titleBarMode = this.titleBarMode;
    copy.menuAlpha = this.menuAlpha;
    copy.readBodyToLh = this.readBodyToLh;
    copy.defaultSourceChangeAll = this.defaultSourceChangeAll;
    copy.textFullJustify = this.textFullJustify;
    copy.textBottomJustify = this.textBottomJustify;
    copy.adaptSpecialStyle = this.adaptSpecialStyle;
    copy.useZhLayout = this.useZhLayout;
    copy.showBrightnessView = this.showBrightnessView;
    copy.brightnessVwPos = this.brightnessVwPos;
    copy.readBrightness = this.readBrightness;
    copy.brightnessAuto = this.brightnessAuto;
    copy.useUnderline = this.useUnderline;
    copy.readSliderMode = this.readSliderMode;
    copy.doubleHorizontalPage = this.doubleHorizontalPage;
    copy.progressBarBehavior = this.progressBarBehavior;
    copy.mouseWheelPage = this.mouseWheelPage;
    copy.volumeKeyPage = this.volumeKeyPage;
    copy.volumeKeyPageOnPlay = this.volumeKeyPageOnPlay;
    copy.keyPageOnLongPress = this.keyPageOnLongPress;
    copy.swipeToAddBookmark = this.swipeToAddBookmark;
    copy.bookmarkBadgeImage = this.bookmarkBadgeImage;
    copy.bookmarkBadgeSize = this.bookmarkBadgeSize;
    copy.pageTouchSlop = this.pageTouchSlop;
    copy.sliderVibrator = this.sliderVibrator;
    copy.useNewTocSheet = this.useNewTocSheet;
    copy.maxLengthWithNoToc = this.maxLengthWithNoToc;
    copy.themeGridColumns = this.themeGridColumns;
    copy.selectVibrator = this.selectVibrator;
    copy.autoChangeSource = this.autoChangeSource;
    copy.autoSuggestDayNight = this.autoSuggestDayNight;
    copy.readingAnchorEnabled = this.readingAnchorEnabled;
    copy.readAloudDetachReminderEnabled = this.readAloudDetachReminderEnabled;
    copy.selectText = this.selectText;
    copy.noAnimScrollPage = this.noAnimScrollPage;
    copy.clickImgWay = this.clickImgWay;
    copy.optimizeRender = this.optimizeRender;
    copy.disableReturnKey = this.disableReturnKey;
    copy.expandTextMenu = this.expandTextMenu;
    copy.showSelectMenuIcon = this.showSelectMenuIcon;
    copy.textSelectMenuConfig = this.textSelectMenuConfig;
    copy.lastMarkingStyle = this.lastMarkingStyle;
    copy.showReadTitleAddition = this.showReadTitleAddition;
    copy.autoReadSpeed = this.autoReadSpeed;
    copy.systemTypefaces = this.systemTypefaces;
    copy.paragraphBubblePackage = this.paragraphBubblePackage;
    copy.forceSoftwareParagraphBubble = this.forceSoftwareParagraphBubble;
    copy.preDownloadNum = this.preDownloadNum;
    copy.preDownloadNumPrev = this.preDownloadNumPrev;
    copy.prevKeys = this.prevKeys;
    copy.nextKeys = this.nextKeys;
    copy.tocUiUseReplace = this.tocUiUseReplace;
    copy.tocCountWords = this.tocCountWords;
    copy.readUrlInBrowser = this.readUrlInBrowser;
    copy.readStyleSelect = this.readStyleSelect;
    copy.comicStyleSelect = this.comicStyleSelect;
    copy.shareLayout = this.shareLayout;
    copy.readBarStyleFollowPage = this.readBarStyleFollowPage;
    copy.readBarStyle = this.readBarStyle;
    copy.clickActionTL = this.clickActionTL;
    copy.clickActionTC = this.clickActionTC;
    copy.clickActionTR = this.clickActionTR;
    copy.clickActionML = this.clickActionML;
    copy.clickActionMC = this.clickActionMC;
    copy.clickActionMR = this.clickActionMR;
    copy.clickActionBL = this.clickActionBL;
    copy.clickActionBC = this.clickActionBC;
    copy.clickActionBR = this.clickActionBR;
    copy.fontFolder = this.fontFolder;
    copy.readMenuBgColor = this.readMenuBgColor;
    copy.readMenuAccentColor = this.readMenuAccentColor;
    copy.readMenuContainerColor = this.readMenuContainerColor;
    copy.readMenuBgColorNight = this.readMenuBgColorNight;
    copy.readMenuAccentColorNight = this.readMenuAccentColorNight;
    copy.readMenuContainerColorNight = this.readMenuContainerColorNight;
    copy.readMenuTextColor = this.readMenuTextColor;
    copy.readMenuTextColorNight = this.readMenuTextColorNight;
    copy.readMenuColorMode = this.readMenuColorMode;
    copy.readMenuIconShowText = this.readMenuIconShowText;
    copy.readMenuIconStyle = this.readMenuIconStyle;
    copy.titleBarIconStyle = this.titleBarIconStyle;
    copy.readMenuIconItemsPerRow = this.readMenuIconItemsPerRow;
    copy.readMenuIconRowCount = this.readMenuIconRowCount;
    copy.readMenuBottomCornerRadius = this.readMenuBottomCornerRadius;
    copy.readMenuFloatingBottomBar = this.readMenuFloatingBottomBar;
    copy.readMenuTopBarBlurMode = this.readMenuTopBarBlurMode;
    copy.readMenuBottomBarBlurMode = this.readMenuBottomBarBlurMode;
    copy.readMenuTopBarLiquidGlassButtons = this.readMenuTopBarLiquidGlassButtons;
    copy.readMenuTopBarMergeButtons = this.readMenuTopBarMergeButtons;
    copy.readMenuTopBarTitleCapsule = this.readMenuTopBarTitleCapsule;
    copy.readMenuBottomBarLiquidGlassButtons = this.readMenuBottomBarLiquidGlassButtons;
    copy.readMenuFloatingIconLiquidGlass = this.readMenuFloatingIconLiquidGlass;
    copy.readMenuTopBarBlurStyle = this.readMenuTopBarBlurStyle;
    copy.readMenuBottomBarBlurStyle = this.readMenuBottomBarBlurStyle;
    copy.readMenuBlurRadius = this.readMenuBlurRadius;
    copy.readMenuBlurAlpha = this.readMenuBlurAlpha;
    copy.readMenuBlurColor = this.readMenuBlurColor;
    copy.readMenuBlurColorNight = this.readMenuBlurColorNight;
    copy.readMenuPaletteStyle = this.readMenuPaletteStyle;
    copy.readMenuLensRadius = this.readMenuLensRadius;
    copy.readMenuBorderWidth = this.readMenuBorderWidth;
    copy.readMenuBorderColor = this.readMenuBorderColor;
    copy.readMenuBorderColorNight = this.readMenuBorderColorNight;
    copy.readMenuCustomIcons = this.readMenuCustomIcons;
    copy.titleBarCustomIcons = this.titleBarCustomIcons;
    copy.titleBarIconPosition = this.titleBarIconPosition;
    copy.showTitleBarIcons = this.showTitleBarIcons;
    copy.chineseConverterType = this.chineseConverterType;
    copy.showMenuIcon = this.showMenuIcon;
    copy.titleBarCompact = this.titleBarCompact;
    copy.moreActionsConfig = this.moreActionsConfig;
    copy.paragraphCommentHeightPercent = this.paragraphCommentHeightPercent;
    return copy;
  }
}
