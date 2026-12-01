import { ReadSettingsGateway } from '../../domain/gateway/ReadSettingsGateway';
import { ReadSettings } from '../../help/config/settings/ReadSettings';
import { AppConfigStore } from '../../help/config/AppConfigStore';
import { ConfigPrefs, ConfigValue } from '../../help/config/ConfigPrefs';
import { PreferKey } from '../../constant/PreferKey';
import { SettingsRepository } from '../SettingsRepository';

/**
 * 阅读设置仓储。上游：`app/src/main/java/io/legado/app/data/repository/ReadSettingsRepository.kt`（759 行）。
 *
 * 1:1 面：97 个 setXxx（95 个按键直写 + setPageKeys 双键批量 + setStyleSelect 转发）+
 * currentSettings / settings / preferences / update 五个面，方法名、参数顺序与上游一致。
 *
 * 形态差异（平台/接口口径）：
 *  1. 上游 preferencesFlow: StateFlow<Preferences> + Flow 映射 → 本端 Promise 快照
 *     （currentSettings()/settings() 各取一次生效快照，网关签名如此）；
 *  2. 上游 typealias ReadPreferences = ReadSettings → 本端 export type ReadPreferences = ReadSettings；
 *  3. 上游 update 走 AppConfigStore.atomicUpdate → 本端 updateAndAwait（同一次读改写 + 只写有变化的键）；
 *  4. 写入统一走注入的 settingsRepository（与上游一致）；100+ 个键的默认值由
 *     ReadSettings.read()/toPrefMap() 承载，本文件不重复维护。
 */
export type ReadPreferences = ReadSettings;

export class ReadSettingsRepository implements ReadSettingsGateway {
  private readonly settingsRepository: SettingsRepository;

  constructor(settingsRepository: SettingsRepository) {
    this.settingsRepository = settingsRepository;
  }

  /** 上游 override val currentSettings: ReadSettings */
  async currentSettings(): Promise<ReadSettings> {
    return ReadSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override val settings: Flow<ReadSettings>（本端一次性快照） */
  async settings(): Promise<ReadSettings> {
    return ReadSettings.read(AppConfigStore.preferences);
  }

  /** 上游 val preferences: Flow<ReadPreferences>（等价于 settings） */
  async preferences(): Promise<ReadPreferences> {
    return ReadSettings.read(AppConfigStore.preferences);
  }

  /** 上游 override suspend fun update(transform) */
  async update(transform: (value: ReadSettings) => ReadSettings): Promise<void> {
    await AppConfigStore.updateAndAwait<ReadSettings>(
      (prefs: ConfigPrefs): ReadSettings => ReadSettings.read(prefs),
      (value: ReadSettings): Map<string, ConfigValue> => value.toPrefMap(),
      transform
    );
  }

  /** Flow 订阅替代；返回退订函数 */
  subscribe(listener: (value: ReadSettings) => void): () => void {
    return AppConfigStore.subscribe(() => {
      listener(ReadSettings.read(AppConfigStore.preferences));
    });
  }
  /** 上游 suspend fun setScreenOrientation(value: String) */
  async setScreenOrientation(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.screenOrientation, value);
  }

  /** 上游 suspend fun setKeepLight(value: String) */
  async setKeepLight(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.keepLight, value);
  }

  /** 上游 suspend fun setHideStatusBar(value: Boolean) */
  async setHideStatusBar(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.hideStatusBar, value);
  }

  /** 上游 suspend fun setHideNavigationBar(value: Boolean) */
  async setHideNavigationBar(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.hideNavigationBar, value);
  }

  /** 上游 suspend fun setPaddingDisplayCutouts(value: Boolean) */
  async setPaddingDisplayCutouts(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.paddingDisplayCutouts, value);
  }

  /** 上游 suspend fun setTitleBarMode(value: String) */
  async setTitleBarMode(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.titleBarMode, value);
  }

  /** 上游 suspend fun setMenuAlpha(value: Int) */
  async setMenuAlpha(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.menuAlpha, value);
  }

  /** 上游 suspend fun setReadBodyToLh(value: Boolean) */
  async setReadBodyToLh(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readBodyToLh, value);
  }

  /** 上游 suspend fun setDefaultSourceChangeAll(value: Boolean) */
  async setDefaultSourceChangeAll(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.defaultSourceChangeAll, value);
  }

  /** 上游 suspend fun setTextFullJustify(value: Boolean) */
  async setTextFullJustify(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.textFullJustify, value);
  }

  /** 上游 suspend fun setTextBottomJustify(value: Boolean) */
  async setTextBottomJustify(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.textBottomJustify, value);
  }

  /** 上游 suspend fun setAdaptSpecialStyle(value: Boolean) */
  async setAdaptSpecialStyle(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.adaptSpecialStyle, value);
  }

  /** 上游 suspend fun setUseZhLayout(value: Boolean) */
  async setUseZhLayout(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.useZhLayout, value);
  }

  /** 上游 suspend fun setShowBrightnessView(value: String) */
  async setShowBrightnessView(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.readBrightnessMode, value);
  }

  /** 上游 suspend fun setBrightnessVwPos(value: String) */
  async setBrightnessVwPos(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.readBrightnessControlPosition, value);
  }

  /** 上游 suspend fun setReadBrightness(value: Int) */
  async setReadBrightness(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.brightness, value);
  }

  /** 上游 suspend fun setBrightnessAuto(value: Boolean) */
  async setBrightnessAuto(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.brightnessAuto, value);
  }

  /** 上游 suspend fun setUseUnderline(value: Boolean) */
  async setUseUnderline(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.useUnderline, value);
  }

  /** 上游 suspend fun setReadSliderMode(value: String) */
  async setReadSliderMode(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.readSliderMode, value);
  }

  /** 上游 suspend fun setDoubleHorizontalPage(value: String) */
  async setDoubleHorizontalPage(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.doublePageHorizontal, value);
  }

  /** 上游 suspend fun setProgressBarBehavior(value: String) */
  async setProgressBarBehavior(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.progressBarBehavior, value);
  }

  /** 上游 suspend fun setMouseWheelPage(value: Boolean) */
  async setMouseWheelPage(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.mouseWheelPage, value);
  }

  /** 上游 suspend fun setVolumeKeyPage(value: Boolean) */
  async setVolumeKeyPage(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.volumeKeyPage, value);
  }

  /** 上游 suspend fun setVolumeKeyPageOnPlay(value: Boolean) */
  async setVolumeKeyPageOnPlay(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.volumeKeyPageOnPlay, value);
  }

  /** 上游 suspend fun setKeyPageOnLongPress(value: Boolean) */
  async setKeyPageOnLongPress(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.keyPageOnLongPress, value);
  }

  /** 上游 suspend fun setPageTouchSlop(value: Int) */
  async setPageTouchSlop(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.pageTouchSlop, value);
  }

  /** 上游 suspend fun setSliderVibrator(value: Boolean) */
  async setSliderVibrator(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.sliderVibrator, value);
  }

  /** 上游 suspend fun setUseNewTocSheet(value: Boolean) */
  async setUseNewTocSheet(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.useNewTocSheet, value);
  }

  /** 上游 suspend fun setMaxLengthWithNoToc(value: Int) */
  async setMaxLengthWithNoToc(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.maxLengthWithNoToc, value);
  }

  /** 上游 suspend fun setSelectVibrator(value: Boolean) */
  async setSelectVibrator(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.selectVibrator, value);
  }

  /** 上游 suspend fun setAutoChangeSource(value: Boolean) */
  async setAutoChangeSource(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.autoChangeSource, value);
  }

  /** 上游 suspend fun setAutoSuggestDayNight(value: Boolean) */
  async setAutoSuggestDayNight(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.autoSuggestDayNight, value);
  }

  /** 上游 suspend fun setReadingAnchorEnabled(value: Boolean) */
  async setReadingAnchorEnabled(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readingAnchorEnabled, value);
  }

  /** 上游 suspend fun setReadAloudDetachReminderEnabled(value: Boolean) */
  async setReadAloudDetachReminderEnabled(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readAloudDetachReminderEnabled, value);
  }

  /** 上游 suspend fun setSelectText(value: Boolean) */
  async setSelectText(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.selectText, value);
  }

  /** 上游 suspend fun setNoAnimScrollPage(value: Boolean) */
  async setNoAnimScrollPage(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.noAnimScrollPage, value);
  }

  /** 上游 suspend fun setClickImgWay(value: String) */
  async setClickImgWay(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.clickImgWay, value);
  }

  /** 上游 suspend fun setOptimizeRender(value: Boolean) */
  async setOptimizeRender(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.optimizeRender, value);
  }

  /** 上游 suspend fun setDisableReturnKey(value: Boolean) */
  async setDisableReturnKey(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.disableReturnKey, value);
  }

  /** 上游 suspend fun setExpandTextMenu(value: Boolean) */
  async setExpandTextMenu(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.expandTextMenu, value);
  }

  /** 上游 suspend fun setShowSelectMenuIcon(value: Boolean) */
  async setShowSelectMenuIcon(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.showSelectMenuIcon, value);
  }

  /** 上游 suspend fun setShowReadTitleAddition(value: Boolean) */
  async setShowReadTitleAddition(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.showReadTitleAddition, value);
  }

  /** 上游 suspend fun setAutoReadSpeed(value: Int) */
  async setAutoReadSpeed(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.autoReadSpeed, value);
  }

  /** 上游 suspend fun setSystemTypefaces(value: Int) */
  async setSystemTypefaces(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.systemTypefaces, value);
  }

  /** 上游 suspend fun setPreDownloadNum(value: Int) */
  async setPreDownloadNum(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.preDownloadNum, value);
  }

  /** 上游 suspend fun setPageKeys(prevKeys, nextKeys)：两键整批一次落盘 */
  async setPageKeys(prevKeys: string, nextKeys: string): Promise<void> {
    const values: Map<string, string> = new Map<string, string>();
    values.set(PreferKey.prevKeys, prevKeys);
    values.set(PreferKey.nextKeys, nextKeys);
    await this.settingsRepository.putStrings(values);
  }

  /** 上游 suspend fun setTocUiUseReplace(value: Boolean) */
  async setTocUiUseReplace(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.tocUiUseReplace, value);
  }

  /** 上游 suspend fun setTocCountWords(value: Boolean) */
  async setTocCountWords(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.tocCountWords, value);
  }

  /** 上游 suspend fun setReadStyleSelect(value: Int) */
  async setReadStyleSelect(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readStyleSelect, value);
  }

  /** 上游 suspend fun setComicStyleSelect(value: Int) */
  async setComicStyleSelect(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.comicStyleSelect, value);
  }

  /** 上游 suspend fun setShareLayout(value: Boolean) */
  async setShareLayout(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.shareLayout, value);
  }

  /** 上游 suspend fun setReadBarStyleFollowPage(value: Boolean) */
  async setReadBarStyleFollowPage(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readBarStyleFollowPage, value);
  }

  /** 上游 suspend fun setReadBarStyle(value: Int) */
  async setReadBarStyle(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readBarStyle, ReadSettingsRepository.clamp(value, 0, 2));
  }

  /** 上游 suspend fun setClickAction(key: String, value: Int) */
  async setClickAction(key: string, value: number): Promise<void> {
    await this.settingsRepository.putInt(key, value);
  }

  /** 上游 suspend fun setFontFolder(value: String) */
  async setFontFolder(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.fontFolder, value);
  }

  /** 上游 suspend fun setReadMenuBgColor(value: Int) */
  async setReadMenuBgColor(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBgColor, value);
  }

  /** 上游 suspend fun setReadMenuAccentColor(value: Int) */
  async setReadMenuAccentColor(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuAccentColor, value);
  }

  /** 上游 suspend fun setReadMenuContainerColor(value: Int) */
  async setReadMenuContainerColor(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuContainerColor, value);
  }

  /** 上游 suspend fun setReadMenuBgColorNight(value: Int) */
  async setReadMenuBgColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBgColorNight, value);
  }

  /** 上游 suspend fun setReadMenuAccentColorNight(value: Int) */
  async setReadMenuAccentColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuAccentColorNight, value);
  }

  /** 上游 suspend fun setReadMenuContainerColorNight(value: Int) */
  async setReadMenuContainerColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuContainerColorNight, value);
  }

  /** 上游 suspend fun setReadMenuTextColor(value: Int) */
  async setReadMenuTextColor(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuTextColor, value);
  }

  /** 上游 suspend fun setReadMenuTextColorNight(value: Int) */
  async setReadMenuTextColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuTextColorNight, value);
  }

  /** 上游 suspend fun setReadMenuColorMode(value: Int) */
  async setReadMenuColorMode(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuColorMode, ReadSettingsRepository.clamp(value, 0, 1));
  }

  /** 上游 suspend fun setReadMenuIconShowText(value: Boolean) */
  async setReadMenuIconShowText(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readMenuIconShowText, value);
  }

  /** 上游 suspend fun setReadMenuIconStyle(value: Int) */
  async setReadMenuIconStyle(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuIconStyle, ReadSettingsRepository.clamp(value, 0, 2));
  }

  /** 上游 suspend fun setTitleBarIconStyle(value: Int) */
  async setTitleBarIconStyle(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.titleBarIconStyle, ReadSettingsRepository.clamp(value, 0, 2));
  }

  /** 上游 suspend fun setReadMenuIconItemsPerRow(value: Int) */
  async setReadMenuIconItemsPerRow(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuIconItemsPerRow, ReadSettingsRepository.clamp(value, 2, 8));
  }

  /** 上游 suspend fun setReadMenuIconRowCount(value: Int) */
  async setReadMenuIconRowCount(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuIconRowCount, ReadSettingsRepository.clamp(value, 1, 2));
  }

  /** 上游 suspend fun setReadMenuBottomCornerRadius(value: Int) */
  async setReadMenuBottomCornerRadius(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBottomCornerRadius, ReadSettingsRepository.clamp(value, 0, 32));
  }

  /** 上游 suspend fun setReadMenuFloatingBottomBar(value: Boolean) */
  async setReadMenuFloatingBottomBar(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readMenuFloatingBottomBar, value);
  }

  /** 上游 suspend fun setReadMenuTopBarBlurMode(value: Int) */
  async setReadMenuTopBarBlurMode(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuTopBarBlurMode, ReadSettingsRepository.clamp(value, 0, 2));
  }

  /** 上游 suspend fun setReadMenuBottomBarBlurMode(value: Int) */
  async setReadMenuBottomBarBlurMode(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBottomBarBlurMode, ReadSettingsRepository.clamp(value, 0, 2));
  }

  /** 上游 suspend fun setReadMenuTopBarLiquidGlassButtons(value: Boolean) */
  async setReadMenuTopBarLiquidGlassButtons(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readMenuTopBarLiquidGlassButtons, value);
  }

  /** 上游 suspend fun setReadMenuTopBarMergeButtons(value: Boolean) */
  async setReadMenuTopBarMergeButtons(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readMenuTopBarMergeButtons, value);
  }

  /** 上游 suspend fun setReadMenuTopBarTitleCapsule(value: Boolean) */
  async setReadMenuTopBarTitleCapsule(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readMenuTopBarTitleCapsule, value);
  }

  /** 上游 suspend fun setReadMenuBottomBarLiquidGlassButtons(value: Boolean) */
  async setReadMenuBottomBarLiquidGlassButtons(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readMenuBottomBarLiquidGlassButtons, value);
  }

  /** 上游 suspend fun setReadMenuFloatingIconLiquidGlass(value: Boolean) */
  async setReadMenuFloatingIconLiquidGlass(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.readMenuFloatingIconLiquidGlass, value);
  }

  /** 上游 suspend fun setReadMenuTopBarBlurStyle(value: Int) */
  async setReadMenuTopBarBlurStyle(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuTopBarBlurStyle, ReadSettingsRepository.clamp(value, 0, 1));
  }

  /** 上游 suspend fun setReadMenuBottomBarBlurStyle(value: Int) */
  async setReadMenuBottomBarBlurStyle(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBottomBarBlurStyle, ReadSettingsRepository.clamp(value, 0, 1));
  }

  /** 上游 suspend fun setReadMenuBlurRadius(value: Int) */
  async setReadMenuBlurRadius(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBlurRadius, ReadSettingsRepository.clamp(value, 0, 32));
  }

  /** 上游 suspend fun setReadMenuBlurAlpha(value: Int) */
  async setReadMenuBlurAlpha(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBlurAlpha, ReadSettingsRepository.clamp(value, 0, 100));
  }

  /** 上游 suspend fun setReadMenuBlurColor(value: Int) */
  async setReadMenuBlurColor(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBlurColor, value);
  }

  /** 上游 suspend fun setReadMenuBlurColorNight(value: Int) */
  async setReadMenuBlurColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBlurColorNight, value);
  }

  /** 上游 suspend fun setReadMenuPaletteStyle(value: String) */
  async setReadMenuPaletteStyle(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.readMenuPaletteStyle, value);
  }

  /** 上游 suspend fun setReadMenuLensRadius(value: Float) */
  async setReadMenuLensRadius(value: number): Promise<void> {
    await this.settingsRepository.putFloat(PreferKey.readMenuLensRadius, ReadSettingsRepository.clamp(value, 0, 48));
  }

  /** 上游 suspend fun setReadMenuBorderWidth(value: Int) */
  async setReadMenuBorderWidth(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBorderWidth, ReadSettingsRepository.clamp(value, 0, 4));
  }

  /** 上游 suspend fun setReadMenuBorderColor(value: Int) */
  async setReadMenuBorderColor(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBorderColor, value);
  }

  /** 上游 suspend fun setReadMenuBorderColorNight(value: Int) */
  async setReadMenuBorderColorNight(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.readMenuBorderColorNight, value);
  }

  /** 上游 suspend fun setReadMenuCustomIcons(value: String) */
  async setReadMenuCustomIcons(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.readMenuCustomIcons, value);
  }

  /** 上游 suspend fun setTitleBarCustomIcons(value: String) */
  async setTitleBarCustomIcons(value: string): Promise<void> {
    await this.settingsRepository.putString(PreferKey.titleBarCustomIcons, value);
  }

  /** 上游 suspend fun setTitleBarIconPosition(value: Int) */
  async setTitleBarIconPosition(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.titleBarIconPosition, ReadSettingsRepository.clamp(value, 0, 3));
  }

  /** 上游 suspend fun setShowTitleBarIcons(value: Boolean) */
  async setShowTitleBarIcons(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.showTitleBarIcons, value);
  }

  /** 上游 suspend fun setShowMenuIcon(value: Boolean) */
  async setShowMenuIcon(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.showMenuIcon, value);
  }

  /** 上游 suspend fun setTitleBarCompact(value: Boolean) */
  async setTitleBarCompact(value: boolean): Promise<void> {
    await this.settingsRepository.putBoolean(PreferKey.titleBarCompact, value);
  }

  /** 上游 suspend fun setChineseConverterType(value: Int) */
  async setChineseConverterType(value: number): Promise<void> {
    await this.settingsRepository.putInt(PreferKey.chineseConverterType, value);
  }

  /** 上游 suspend fun setStyleSelect(isComic, value)：转发到对应排版键 */
  async setStyleSelect(isComic: boolean, value: number): Promise<void> {
    if (isComic) {
      await this.setComicStyleSelect(value);
    } else {
      await this.setReadStyleSelect(value);
    }
  }
  /** 上游 coerceIn：越界钳到区间内 */
  private static clamp(value: number, min: number, max: number): number {
    if (value < min) return min;
    if (value > max) return max;
    return value;
  }

}
