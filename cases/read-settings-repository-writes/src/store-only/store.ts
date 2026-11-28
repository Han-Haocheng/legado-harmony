// ReadSettingsRepository 的 TS 转写主体（写路径方法族：97 个 setter）。
//
// 语义边界：适配对象 SettingsRepository 在 TS 侧是接口（上游实现类的 datastore / 迁移部分属平台面，
// 见 manual-extractions.json 的 SettingsRepository 桩）；suspend 方法在 TS 侧是同步方法；
// 键是上游 PreferKey 常量的真实字符串值。

export type KeyValue = {
  key: string;
  value: string;
};

export type SettingsRepository = {
  putString(key: string, value: string): void;
  putStrings(values: KeyValue[]): void;
  putInt(key: string, value: number): void;
  putBoolean(key: string, value: boolean): void;
  putFloat(key: string, value: number): void;
};

/** 上游 Kotlin 的 value.coerceIn(min, max) 等价物 */
function clamp(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}

export class ReadSettingsRepository {
  private readonly settingsRepository: SettingsRepository;

  constructor(settingsRepository: SettingsRepository) {
    this.settingsRepository = settingsRepository;
  }

  setScreenOrientation(value: string): void {
    this.settingsRepository.putString("screenOrientation", value);
  }

  setKeepLight(value: string): void {
    this.settingsRepository.putString("keep_light", value);
  }

  setTitleBarMode(value: string): void {
    this.settingsRepository.putString("titleBarMode", value);
  }

  setShowBrightnessView(value: string): void {
    this.settingsRepository.putString("readBrightnessMode", value);
  }

  setBrightnessVwPos(value: string): void {
    this.settingsRepository.putString("readBrightnessControlPosition", value);
  }

  setReadSliderMode(value: string): void {
    this.settingsRepository.putString("read_slider_mode", value);
  }

  setDoubleHorizontalPage(value: string): void {
    this.settingsRepository.putString("doubleHorizontalPage", value);
  }

  setProgressBarBehavior(value: string): void {
    this.settingsRepository.putString("progressBarBehavior", value);
  }

  setClickImgWay(value: string): void {
    this.settingsRepository.putString("clickImgWay", value);
  }

  setFontFolder(value: string): void {
    this.settingsRepository.putString("fontFolder", value);
  }

  setReadMenuPaletteStyle(value: string): void {
    this.settingsRepository.putString("readMenuPaletteStyle", value);
  }

  setReadMenuCustomIcons(value: string): void {
    this.settingsRepository.putString("readMenuCustomIcons", value);
  }

  setTitleBarCustomIcons(value: string): void {
    this.settingsRepository.putString("titleBarCustomIcons", value);
  }

  setMenuAlpha(value: number): void {
    this.settingsRepository.putInt("menuAlpha", value);
  }

  setReadBrightness(value: number): void {
    this.settingsRepository.putInt("brightness", value);
  }

  setPageTouchSlop(value: number): void {
    this.settingsRepository.putInt("pageTouchSlop", value);
  }

  setMaxLengthWithNoToc(value: number): void {
    this.settingsRepository.putInt("maxLengthWithNoToc", value);
  }

  setAutoReadSpeed(value: number): void {
    this.settingsRepository.putInt("autoReadSpeed", value);
  }

  setSystemTypefaces(value: number): void {
    this.settingsRepository.putInt("system_typefaces", value);
  }

  setPreDownloadNum(value: number): void {
    this.settingsRepository.putInt("preDownloadNum", value);
  }

  setReadStyleSelect(value: number): void {
    this.settingsRepository.putInt("readStyleSelect", value);
  }

  setComicStyleSelect(value: number): void {
    this.settingsRepository.putInt("comicStyleSelect", value);
  }

  setReadBarStyle(value: number): void {
    this.settingsRepository.putInt("readBarStyle", clamp(value, 0, 2));
  }

  setReadMenuBgColor(value: number): void {
    this.settingsRepository.putInt("readMenuBgColor", value);
  }

  setReadMenuAccentColor(value: number): void {
    this.settingsRepository.putInt("readMenuAccentColor", value);
  }

  setReadMenuContainerColor(value: number): void {
    this.settingsRepository.putInt("readMenuContainerColor", value);
  }

  setReadMenuBgColorNight(value: number): void {
    this.settingsRepository.putInt("readMenuBgColorNight", value);
  }

  setReadMenuAccentColorNight(value: number): void {
    this.settingsRepository.putInt("readMenuAccentColorNight", value);
  }

  setReadMenuContainerColorNight(value: number): void {
    this.settingsRepository.putInt("readMenuContainerColorNight", value);
  }

  setReadMenuTextColor(value: number): void {
    this.settingsRepository.putInt("readMenuTextColor", value);
  }

  setReadMenuTextColorNight(value: number): void {
    this.settingsRepository.putInt("readMenuTextColorNight", value);
  }

  setReadMenuColorMode(value: number): void {
    this.settingsRepository.putInt("readMenuColorMode", clamp(value, 0, 1));
  }

  setReadMenuIconStyle(value: number): void {
    this.settingsRepository.putInt("readMenuIconStyle", clamp(value, 0, 2));
  }

  setTitleBarIconStyle(value: number): void {
    this.settingsRepository.putInt("titleBarIconStyle", clamp(value, 0, 2));
  }

  setReadMenuIconItemsPerRow(value: number): void {
    this.settingsRepository.putInt("readMenuIconItemsPerRow", clamp(value, 2, 8));
  }

  setReadMenuIconRowCount(value: number): void {
    this.settingsRepository.putInt("readMenuIconRowCount", clamp(value, 1, 2));
  }

  setReadMenuBottomCornerRadius(value: number): void {
    this.settingsRepository.putInt("readMenuBottomCornerRadius", clamp(value, 0, 32));
  }

  setReadMenuTopBarBlurMode(value: number): void {
    this.settingsRepository.putInt("readMenuTopBarBlurMode", clamp(value, 0, 2));
  }

  setReadMenuBottomBarBlurMode(value: number): void {
    this.settingsRepository.putInt("readMenuBottomBarBlurMode", clamp(value, 0, 2));
  }

  setReadMenuTopBarBlurStyle(value: number): void {
    this.settingsRepository.putInt("readMenuTopBarBlurStyle", clamp(value, 0, 1));
  }

  setReadMenuBottomBarBlurStyle(value: number): void {
    this.settingsRepository.putInt("readMenuBottomBarBlurStyle", clamp(value, 0, 1));
  }

  setReadMenuBlurRadius(value: number): void {
    this.settingsRepository.putInt("readMenuBlurRadius", clamp(value, 0, 32));
  }

  setReadMenuBlurAlpha(value: number): void {
    this.settingsRepository.putInt("readMenuBlurAlpha", clamp(value, 0, 100));
  }

  setReadMenuBlurColor(value: number): void {
    this.settingsRepository.putInt("readMenuBlurColor", value);
  }

  setReadMenuBlurColorNight(value: number): void {
    this.settingsRepository.putInt("readMenuBlurColorNight", value);
  }

  setReadMenuBorderWidth(value: number): void {
    this.settingsRepository.putInt("readMenuBorderWidth", clamp(value, 0, 4));
  }

  setReadMenuBorderColor(value: number): void {
    this.settingsRepository.putInt("readMenuBorderColor", value);
  }

  setReadMenuBorderColorNight(value: number): void {
    this.settingsRepository.putInt("readMenuBorderColorNight", value);
  }

  setTitleBarIconPosition(value: number): void {
    this.settingsRepository.putInt("titleBarIconPosition", clamp(value, 0, 3));
  }

  setChineseConverterType(value: number): void {
    this.settingsRepository.putInt("chineseConverterType", value);
  }

  setHideStatusBar(value: boolean): void {
    this.settingsRepository.putBoolean("hideStatusBar", value);
  }

  setHideNavigationBar(value: boolean): void {
    this.settingsRepository.putBoolean("hideNavigationBar", value);
  }

  setPaddingDisplayCutouts(value: boolean): void {
    this.settingsRepository.putBoolean("paddingDisplayCutouts", value);
  }

  setReadBodyToLh(value: boolean): void {
    this.settingsRepository.putBoolean("readBodyToLh", value);
  }

  setDefaultSourceChangeAll(value: boolean): void {
    this.settingsRepository.putBoolean("defaultSourceChangeAll", value);
  }

  setTextFullJustify(value: boolean): void {
    this.settingsRepository.putBoolean("textFullJustify", value);
  }

  setTextBottomJustify(value: boolean): void {
    this.settingsRepository.putBoolean("textBottomJustify", value);
  }

  setAdaptSpecialStyle(value: boolean): void {
    this.settingsRepository.putBoolean("adaptSpecialStyle", value);
  }

  setUseZhLayout(value: boolean): void {
    this.settingsRepository.putBoolean("useZhLayout", value);
  }

  setBrightnessAuto(value: boolean): void {
    this.settingsRepository.putBoolean("brightnessAuto", value);
  }

  setUseUnderline(value: boolean): void {
    this.settingsRepository.putBoolean("useUnderline", value);
  }

  setMouseWheelPage(value: boolean): void {
    this.settingsRepository.putBoolean("mouseWheelPage", value);
  }

  setVolumeKeyPage(value: boolean): void {
    this.settingsRepository.putBoolean("volumeKeyPage", value);
  }

  setVolumeKeyPageOnPlay(value: boolean): void {
    this.settingsRepository.putBoolean("volumeKeyPageOnPlay", value);
  }

  setKeyPageOnLongPress(value: boolean): void {
    this.settingsRepository.putBoolean("keyPageOnLongPress", value);
  }

  setSliderVibrator(value: boolean): void {
    this.settingsRepository.putBoolean("sliderVibrator", value);
  }

  setUseNewTocSheet(value: boolean): void {
    this.settingsRepository.putBoolean("useNewTocSheet", value);
  }

  setSelectVibrator(value: boolean): void {
    this.settingsRepository.putBoolean("selectVibrator", value);
  }

  setAutoChangeSource(value: boolean): void {
    this.settingsRepository.putBoolean("autoChangeSource", value);
  }

  setAutoSuggestDayNight(value: boolean): void {
    this.settingsRepository.putBoolean("autoSuggestDayNight", value);
  }

  setReadingAnchorEnabled(value: boolean): void {
    this.settingsRepository.putBoolean("readingAnchorEnabled", value);
  }

  setReadAloudDetachReminderEnabled(value: boolean): void {
    this.settingsRepository.putBoolean("readAloudDetachReminderEnabled", value);
  }

  setSelectText(value: boolean): void {
    this.settingsRepository.putBoolean("selectText", value);
  }

  setNoAnimScrollPage(value: boolean): void {
    this.settingsRepository.putBoolean("noAnimScrollPage", value);
  }

  setOptimizeRender(value: boolean): void {
    this.settingsRepository.putBoolean("optimizeRender", value);
  }

  setDisableReturnKey(value: boolean): void {
    this.settingsRepository.putBoolean("disableReturnKey", value);
  }

  setExpandTextMenu(value: boolean): void {
    this.settingsRepository.putBoolean("expandTextMenu", value);
  }

  setShowSelectMenuIcon(value: boolean): void {
    this.settingsRepository.putBoolean("showSelectMenuIcon", value);
  }

  setShowReadTitleAddition(value: boolean): void {
    this.settingsRepository.putBoolean("showReadTitleAddition", value);
  }

  setTocUiUseReplace(value: boolean): void {
    this.settingsRepository.putBoolean("tocUiUseReplace", value);
  }

  setTocCountWords(value: boolean): void {
    this.settingsRepository.putBoolean("tocCountWords", value);
  }

  setShareLayout(value: boolean): void {
    this.settingsRepository.putBoolean("shareLayout", value);
  }

  setReadBarStyleFollowPage(value: boolean): void {
    this.settingsRepository.putBoolean("readBarStyleFollowPage", value);
  }

  setReadMenuIconShowText(value: boolean): void {
    this.settingsRepository.putBoolean("readMenuIconShowText", value);
  }

  setReadMenuFloatingBottomBar(value: boolean): void {
    this.settingsRepository.putBoolean("readMenuFloatingBottomBar", value);
  }

  setReadMenuTopBarLiquidGlassButtons(value: boolean): void {
    this.settingsRepository.putBoolean("readMenuTopBarLiquidGlassButtons", value);
  }

  setReadMenuTopBarMergeButtons(value: boolean): void {
    this.settingsRepository.putBoolean("readMenuTopBarMergeButtons", value);
  }

  setReadMenuTopBarTitleCapsule(value: boolean): void {
    this.settingsRepository.putBoolean("readMenuTopBarTitleCapsule", value);
  }

  setReadMenuBottomBarLiquidGlassButtons(value: boolean): void {
    this.settingsRepository.putBoolean("readMenuBottomBarLiquidGlassButtons", value);
  }

  setReadMenuFloatingIconLiquidGlass(value: boolean): void {
    this.settingsRepository.putBoolean("readMenuFloatingIconLiquidGlass", value);
  }

  setShowTitleBarIcons(value: boolean): void {
    this.settingsRepository.putBoolean("showTitleBarIcons", value);
  }

  setShowMenuIcon(value: boolean): void {
    this.settingsRepository.putBoolean("showMenuIcon", value);
  }

  setTitleBarCompact(value: boolean): void {
    this.settingsRepository.putBoolean("titleBarCompact", value);
  }

  setReadMenuLensRadius(value: number): void {
    this.settingsRepository.putFloat("readMenuLensRadius", clamp(value, 0, 48));
  }

  setPageKeys(prevKeys: string, nextKeys: string): void {
    this.settingsRepository.putStrings([
      { key: "prevKeyCodes", value: prevKeys },
      { key: "nextKeyCodes", value: nextKeys },
    ]);
  }

  setClickAction(key: string, value: number): void {
    this.settingsRepository.putInt(key, value);
  }

  setStyleSelect(isComic: boolean, value: number): void {
    if (isComic) {
      this.setComicStyleSelect(value);
    } else {
      this.setReadStyleSelect(value);
    }
  }

}
