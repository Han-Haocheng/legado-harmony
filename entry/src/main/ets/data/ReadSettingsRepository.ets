import { SettingsRepository } from './SettingsRepository';

/**
 * 阅读设置仓储·写路径。上游：app/src/main/java/io/legado/app/data/repository/ReadSettingsRepository.kt
 * （97 个 setter 逐条对齐；键是上游 PreferKey 常量的真实字符串值，由 case 的 golden 钉住）。
 *
 * 覆盖：97 个 setXxx（含 setPageKeys 的批量写、setClickAction 的动态键、setStyleSelect 的分流、
 *       16 个 value.coerceIn(min,max) 夹取）。
 * 未覆盖（由 read-settings-repository-defaults 单独覆盖）：currentSettings / settings / preferences /
 *       update(atomicUpdate) 读路径与 90 字段默认值映射。
 *
 * 等价证据：case "read-settings-repository-writes"（5 场景 / 98 项，fidelity 100%）。
 */

/** 上游 Kotlin 的 value.coerceIn(min, max) 等价物 */
function clamp(value: number, min: number, max: number): number {
  return Math.min(Math.max(value, min), max);
}

export class ReadSettingsRepository {
  private readonly settingsRepository: SettingsRepository;

  constructor(settingsRepository: SettingsRepository) {
    this.settingsRepository = settingsRepository;
  }

  async setScreenOrientation(value: string): Promise<void> {
    await this.settingsRepository.putString("screenOrientation", value);
  }

  async setKeepLight(value: string): Promise<void> {
    await this.settingsRepository.putString("keep_light", value);
  }

  async setHideStatusBar(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("hideStatusBar", value);
  }

  async setHideNavigationBar(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("hideNavigationBar", value);
  }

  async setPaddingDisplayCutouts(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("paddingDisplayCutouts", value);
  }

  async setTitleBarMode(value: string): Promise<void> {
    await this.settingsRepository.putString("titleBarMode", value);
  }

  async setMenuAlpha(value: number): Promise<void> {
    await this.settingsRepository.putInt("menuAlpha", value);
  }

  async setReadBodyToLh(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readBodyToLh", value);
  }

  async setDefaultSourceChangeAll(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("defaultSourceChangeAll", value);
  }

  async setTextFullJustify(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("textFullJustify", value);
  }

  async setTextBottomJustify(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("textBottomJustify", value);
  }

  async setAdaptSpecialStyle(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("adaptSpecialStyle", value);
  }

  async setUseZhLayout(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("useZhLayout", value);
  }

  async setShowBrightnessView(value: string): Promise<void> {
    await this.settingsRepository.putString("readBrightnessMode", value);
  }

  async setBrightnessVwPos(value: string): Promise<void> {
    await this.settingsRepository.putString("readBrightnessControlPosition", value);
  }

  async setReadBrightness(value: number): Promise<void> {
    await this.settingsRepository.putInt("brightness", value);
  }

  async setBrightnessAuto(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("brightnessAuto", value);
  }

  async setUseUnderline(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("useUnderline", value);
  }

  async setReadSliderMode(value: string): Promise<void> {
    await this.settingsRepository.putString("read_slider_mode", value);
  }

  async setDoubleHorizontalPage(value: string): Promise<void> {
    await this.settingsRepository.putString("doubleHorizontalPage", value);
  }

  async setProgressBarBehavior(value: string): Promise<void> {
    await this.settingsRepository.putString("progressBarBehavior", value);
  }

  async setMouseWheelPage(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("mouseWheelPage", value);
  }

  async setVolumeKeyPage(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("volumeKeyPage", value);
  }

  async setVolumeKeyPageOnPlay(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("volumeKeyPageOnPlay", value);
  }

  async setKeyPageOnLongPress(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("keyPageOnLongPress", value);
  }

  async setPageTouchSlop(value: number): Promise<void> {
    await this.settingsRepository.putInt("pageTouchSlop", value);
  }

  async setSliderVibrator(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("sliderVibrator", value);
  }

  async setUseNewTocSheet(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("useNewTocSheet", value);
  }

  async setMaxLengthWithNoToc(value: number): Promise<void> {
    await this.settingsRepository.putInt("maxLengthWithNoToc", value);
  }

  async setSelectVibrator(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("selectVibrator", value);
  }

  async setAutoChangeSource(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("autoChangeSource", value);
  }

  async setAutoSuggestDayNight(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("autoSuggestDayNight", value);
  }

  async setReadingAnchorEnabled(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readingAnchorEnabled", value);
  }

  async setReadAloudDetachReminderEnabled(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readAloudDetachReminderEnabled", value);
  }

  async setSelectText(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("selectText", value);
  }

  async setNoAnimScrollPage(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("noAnimScrollPage", value);
  }

  async setClickImgWay(value: string): Promise<void> {
    await this.settingsRepository.putString("clickImgWay", value);
  }

  async setOptimizeRender(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("optimizeRender", value);
  }

  async setDisableReturnKey(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("disableReturnKey", value);
  }

  async setExpandTextMenu(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("expandTextMenu", value);
  }

  async setShowSelectMenuIcon(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("showSelectMenuIcon", value);
  }

  async setShowReadTitleAddition(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("showReadTitleAddition", value);
  }

  async setAutoReadSpeed(value: number): Promise<void> {
    await this.settingsRepository.putInt("autoReadSpeed", value);
  }

  async setSystemTypefaces(value: number): Promise<void> {
    await this.settingsRepository.putInt("system_typefaces", value);
  }

  async setPreDownloadNum(value: number): Promise<void> {
    await this.settingsRepository.putInt("preDownloadNum", value);
  }

  async setTocUiUseReplace(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("tocUiUseReplace", value);
  }

  async setTocCountWords(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("tocCountWords", value);
  }

  async setReadStyleSelect(value: number): Promise<void> {
    await this.settingsRepository.putInt("readStyleSelect", value);
  }

  async setComicStyleSelect(value: number): Promise<void> {
    await this.settingsRepository.putInt("comicStyleSelect", value);
  }

  async setShareLayout(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("shareLayout", value);
  }

  async setReadBarStyleFollowPage(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readBarStyleFollowPage", value);
  }

  async setReadBarStyle(value: number): Promise<void> {
    await this.settingsRepository.putInt("readBarStyle", clamp(value, 0, 2));
  }

  async setFontFolder(value: string): Promise<void> {
    await this.settingsRepository.putString("fontFolder", value);
  }

  async setReadMenuBgColor(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBgColor", value);
  }

  async setReadMenuAccentColor(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuAccentColor", value);
  }

  async setReadMenuContainerColor(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuContainerColor", value);
  }

  async setReadMenuBgColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBgColorNight", value);
  }

  async setReadMenuAccentColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuAccentColorNight", value);
  }

  async setReadMenuContainerColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuContainerColorNight", value);
  }

  async setReadMenuTextColor(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuTextColor", value);
  }

  async setReadMenuTextColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuTextColorNight", value);
  }

  async setReadMenuColorMode(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuColorMode", clamp(value, 0, 1));
  }

  async setReadMenuIconShowText(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readMenuIconShowText", value);
  }

  async setReadMenuIconStyle(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuIconStyle", clamp(value, 0, 2));
  }

  async setTitleBarIconStyle(value: number): Promise<void> {
    await this.settingsRepository.putInt("titleBarIconStyle", clamp(value, 0, 2));
  }

  async setReadMenuIconItemsPerRow(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuIconItemsPerRow", clamp(value, 2, 8));
  }

  async setReadMenuIconRowCount(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuIconRowCount", clamp(value, 1, 2));
  }

  async setReadMenuBottomCornerRadius(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBottomCornerRadius", clamp(value, 0, 32));
  }

  async setReadMenuFloatingBottomBar(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readMenuFloatingBottomBar", value);
  }

  async setReadMenuTopBarBlurMode(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuTopBarBlurMode", clamp(value, 0, 2));
  }

  async setReadMenuBottomBarBlurMode(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBottomBarBlurMode", clamp(value, 0, 2));
  }

  async setReadMenuTopBarLiquidGlassButtons(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readMenuTopBarLiquidGlassButtons", value);
  }

  async setReadMenuTopBarMergeButtons(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readMenuTopBarMergeButtons", value);
  }

  async setReadMenuTopBarTitleCapsule(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readMenuTopBarTitleCapsule", value);
  }

  async setReadMenuBottomBarLiquidGlassButtons(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readMenuBottomBarLiquidGlassButtons", value);
  }

  async setReadMenuFloatingIconLiquidGlass(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("readMenuFloatingIconLiquidGlass", value);
  }

  async setReadMenuTopBarBlurStyle(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuTopBarBlurStyle", clamp(value, 0, 1));
  }

  async setReadMenuBottomBarBlurStyle(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBottomBarBlurStyle", clamp(value, 0, 1));
  }

  async setReadMenuBlurRadius(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBlurRadius", clamp(value, 0, 32));
  }

  async setReadMenuBlurAlpha(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBlurAlpha", clamp(value, 0, 100));
  }

  async setReadMenuBlurColor(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBlurColor", value);
  }

  async setReadMenuBlurColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBlurColorNight", value);
  }

  async setReadMenuPaletteStyle(value: string): Promise<void> {
    await this.settingsRepository.putString("readMenuPaletteStyle", value);
  }

  async setReadMenuLensRadius(value: number): Promise<void> {
    await this.settingsRepository.putFloat("readMenuLensRadius", clamp(value, 0, 48));
  }

  async setReadMenuBorderWidth(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBorderWidth", clamp(value, 0, 4));
  }

  async setReadMenuBorderColor(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBorderColor", value);
  }

  async setReadMenuBorderColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt("readMenuBorderColorNight", value);
  }

  async setReadMenuCustomIcons(value: string): Promise<void> {
    await this.settingsRepository.putString("readMenuCustomIcons", value);
  }

  async setTitleBarCustomIcons(value: string): Promise<void> {
    await this.settingsRepository.putString("titleBarCustomIcons", value);
  }

  async setTitleBarIconPosition(value: number): Promise<void> {
    await this.settingsRepository.putInt("titleBarIconPosition", clamp(value, 0, 3));
  }

  async setShowTitleBarIcons(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("showTitleBarIcons", value);
  }

  async setShowMenuIcon(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("showMenuIcon", value);
  }

  async setTitleBarCompact(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean("titleBarCompact", value);
  }

  async setChineseConverterType(value: number): Promise<void> {
    await this.settingsRepository.putInt("chineseConverterType", value);
  }

  async setPageKeys(prevKeys: string, nextKeys: string): Promise<void> {
    const values: Map<string, string> = new Map<string, string>();
    values.set("prevKeyCodes", prevKeys);
    values.set("nextKeyCodes", nextKeys);
    await this.settingsRepository.putStrings(values);
  }

  async setClickAction(key: string, value: number): Promise<void> {
    await this.settingsRepository.putInt(key, value);
  }

  async setStyleSelect(isComic: boolean, value: number): Promise<void> {
    if (isComic) {
      await this.setComicStyleSelect(value);
    } else {
      await this.setReadStyleSelect(value);
    }
  }
}
