package io.legado.app.data.repository

import io.legado.app.constant.PreferKey

/** 上游 ReadSettingsRepository.kt 的写路径子集（97 个 setter 逐行照抄）。 */
class ReadSettingsRepository(
    private val settingsRepository: SettingsRepository,
) {
    suspend fun setScreenOrientation(value: String) =
        settingsRepository.putString(PreferKey.screenOrientation, value)

    suspend fun setKeepLight(value: String) =
        settingsRepository.putString(PreferKey.keepLight, value)

    suspend fun setHideStatusBar(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.hideStatusBar, value)

    suspend fun setHideNavigationBar(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.hideNavigationBar, value)

    suspend fun setPaddingDisplayCutouts(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.paddingDisplayCutouts, value)

    suspend fun setTitleBarMode(value: String) =
        settingsRepository.putString(PreferKey.titleBarMode, value)

    suspend fun setMenuAlpha(value: Int) =
        settingsRepository.putInt(PreferKey.menuAlpha, value)

    suspend fun setReadBodyToLh(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readBodyToLh, value)

    suspend fun setDefaultSourceChangeAll(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.defaultSourceChangeAll, value)

    suspend fun setTextFullJustify(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.textFullJustify, value)

    suspend fun setTextBottomJustify(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.textBottomJustify, value)

    suspend fun setAdaptSpecialStyle(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.adaptSpecialStyle, value)

    suspend fun setUseZhLayout(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.useZhLayout, value)

    suspend fun setShowBrightnessView(value: String) =
        settingsRepository.putString(PreferKey.readBrightnessMode, value)

    suspend fun setBrightnessVwPos(value: String) =
        settingsRepository.putString(PreferKey.readBrightnessControlPosition, value)

    suspend fun setReadBrightness(value: Int) =
        settingsRepository.putInt(PreferKey.brightness, value)

    suspend fun setBrightnessAuto(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.brightnessAuto, value)

    suspend fun setUseUnderline(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.useUnderline, value)

    suspend fun setReadSliderMode(value: String) =
        settingsRepository.putString(PreferKey.readSliderMode, value)

    suspend fun setDoubleHorizontalPage(value: String) =
        settingsRepository.putString(PreferKey.doublePageHorizontal, value)

    suspend fun setProgressBarBehavior(value: String) =
        settingsRepository.putString(PreferKey.progressBarBehavior, value)

    suspend fun setMouseWheelPage(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.mouseWheelPage, value)

    suspend fun setVolumeKeyPage(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.volumeKeyPage, value)

    suspend fun setVolumeKeyPageOnPlay(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.volumeKeyPageOnPlay, value)

    suspend fun setKeyPageOnLongPress(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.keyPageOnLongPress, value)

    suspend fun setPageTouchSlop(value: Int) =
        settingsRepository.putInt(PreferKey.pageTouchSlop, value)

    suspend fun setSliderVibrator(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.sliderVibrator, value)

    suspend fun setUseNewTocSheet(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.useNewTocSheet, value)

    suspend fun setMaxLengthWithNoToc(value: Int) =
        settingsRepository.putInt(PreferKey.maxLengthWithNoToc, value)

    suspend fun setSelectVibrator(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.selectVibrator, value)

    suspend fun setAutoChangeSource(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.autoChangeSource, value)

    suspend fun setAutoSuggestDayNight(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.autoSuggestDayNight, value)

    suspend fun setReadingAnchorEnabled(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readingAnchorEnabled, value)

    suspend fun setReadAloudDetachReminderEnabled(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readAloudDetachReminderEnabled, value)

    suspend fun setSelectText(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.selectText, value)

    suspend fun setNoAnimScrollPage(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.noAnimScrollPage, value)

    suspend fun setClickImgWay(value: String) =
        settingsRepository.putString(PreferKey.clickImgWay, value)

    suspend fun setOptimizeRender(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.optimizeRender, value)

    suspend fun setDisableReturnKey(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.disableReturnKey, value)

    suspend fun setExpandTextMenu(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.expandTextMenu, value)

    suspend fun setShowSelectMenuIcon(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.showSelectMenuIcon, value)

    suspend fun setShowReadTitleAddition(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.showReadTitleAddition, value)

    suspend fun setAutoReadSpeed(value: Int) =
        settingsRepository.putInt(PreferKey.autoReadSpeed, value)

    suspend fun setSystemTypefaces(value: Int) =
        settingsRepository.putInt(PreferKey.systemTypefaces, value)

    suspend fun setPreDownloadNum(value: Int) =
        settingsRepository.putInt(PreferKey.preDownloadNum, value)

    suspend fun setPageKeys(prevKeys: String, nextKeys: String) {
        settingsRepository.putStrings(
            mapOf(
                PreferKey.prevKeys to prevKeys,
                PreferKey.nextKeys to nextKeys
            )
        )
    }

    suspend fun setTocUiUseReplace(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.tocUiUseReplace, value)

    suspend fun setTocCountWords(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.tocCountWords, value)

    suspend fun setReadStyleSelect(value: Int) =
        settingsRepository.putInt(PreferKey.readStyleSelect, value)

    suspend fun setComicStyleSelect(value: Int) =
        settingsRepository.putInt(PreferKey.comicStyleSelect, value)

    suspend fun setShareLayout(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.shareLayout, value)

    suspend fun setReadBarStyleFollowPage(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readBarStyleFollowPage, value)

    suspend fun setReadBarStyle(value: Int) =
        settingsRepository.putInt(PreferKey.readBarStyle, value.coerceIn(0, 2))

    suspend fun setClickAction(key: String, value: Int) =
        settingsRepository.putInt(key, value)

    suspend fun setFontFolder(value: String) =
        settingsRepository.putString(PreferKey.fontFolder, value)

    suspend fun setReadMenuBgColor(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBgColor, value)

    suspend fun setReadMenuAccentColor(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuAccentColor, value)

    suspend fun setReadMenuContainerColor(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuContainerColor, value)

    suspend fun setReadMenuBgColorNight(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBgColorNight, value)

    suspend fun setReadMenuAccentColorNight(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuAccentColorNight, value)

    suspend fun setReadMenuContainerColorNight(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuContainerColorNight, value)

    suspend fun setReadMenuTextColor(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuTextColor, value)

    suspend fun setReadMenuTextColorNight(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuTextColorNight, value)

    suspend fun setReadMenuColorMode(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuColorMode, value.coerceIn(0, 1))

    suspend fun setReadMenuIconShowText(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readMenuIconShowText, value)

    suspend fun setReadMenuIconStyle(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuIconStyle, value.coerceIn(0, 2))

    suspend fun setTitleBarIconStyle(value: Int) =
        settingsRepository.putInt(PreferKey.titleBarIconStyle, value.coerceIn(0, 2))

    suspend fun setReadMenuIconItemsPerRow(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuIconItemsPerRow, value.coerceIn(2, 8))

    suspend fun setReadMenuIconRowCount(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuIconRowCount, value.coerceIn(1, 2))

    suspend fun setReadMenuBottomCornerRadius(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBottomCornerRadius, value.coerceIn(0, 32))

    suspend fun setReadMenuFloatingBottomBar(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readMenuFloatingBottomBar, value)

    suspend fun setReadMenuTopBarBlurMode(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuTopBarBlurMode, value.coerceIn(0, 2))

    suspend fun setReadMenuBottomBarBlurMode(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBottomBarBlurMode, value.coerceIn(0, 2))

    suspend fun setReadMenuTopBarLiquidGlassButtons(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readMenuTopBarLiquidGlassButtons, value)

    suspend fun setReadMenuTopBarMergeButtons(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readMenuTopBarMergeButtons, value)

    suspend fun setReadMenuTopBarTitleCapsule(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readMenuTopBarTitleCapsule, value)

    suspend fun setReadMenuBottomBarLiquidGlassButtons(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readMenuBottomBarLiquidGlassButtons, value)

    suspend fun setReadMenuFloatingIconLiquidGlass(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.readMenuFloatingIconLiquidGlass, value)

    suspend fun setReadMenuTopBarBlurStyle(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuTopBarBlurStyle, value.coerceIn(0, 1))

    suspend fun setReadMenuBottomBarBlurStyle(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBottomBarBlurStyle, value.coerceIn(0, 1))

    suspend fun setReadMenuBlurRadius(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBlurRadius, value.coerceIn(0, 32))

    suspend fun setReadMenuBlurAlpha(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBlurAlpha, value.coerceIn(0, 100))

    suspend fun setReadMenuBlurColor(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBlurColor, value)

    suspend fun setReadMenuBlurColorNight(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBlurColorNight, value)

    suspend fun setReadMenuPaletteStyle(value: String) =
        settingsRepository.putString(PreferKey.readMenuPaletteStyle, value)

    suspend fun setReadMenuLensRadius(value: Float) =
        settingsRepository.putFloat(PreferKey.readMenuLensRadius, value.coerceIn(0f, 48f))

    suspend fun setReadMenuBorderWidth(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBorderWidth, value.coerceIn(0, 4))

    suspend fun setReadMenuBorderColor(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBorderColor, value)

    suspend fun setReadMenuBorderColorNight(value: Int) =
        settingsRepository.putInt(PreferKey.readMenuBorderColorNight, value)

    suspend fun setReadMenuCustomIcons(value: String) =
        settingsRepository.putString(PreferKey.readMenuCustomIcons, value)

    suspend fun setTitleBarCustomIcons(value: String) =
        settingsRepository.putString(PreferKey.titleBarCustomIcons, value)

    suspend fun setTitleBarIconPosition(value: Int) =
        settingsRepository.putInt(PreferKey.titleBarIconPosition, value.coerceIn(0, 3))

    suspend fun setShowTitleBarIcons(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.showTitleBarIcons, value)

    suspend fun setShowMenuIcon(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.showMenuIcon, value)

    suspend fun setTitleBarCompact(value: Boolean) =
        settingsRepository.putBoolean(PreferKey.titleBarCompact, value)

    suspend fun setChineseConverterType(value: Int) =
        settingsRepository.putInt(PreferKey.chineseConverterType, value)

    suspend fun setStyleSelect(isComic: Boolean, value: Int) {
        if (isComic) {
            setComicStyleSelect(value)
        } else {
            setReadStyleSelect(value)
        }
    }

}

/** 边界声明：真实 SettingsRepository 是上游同文件的 datastore / 迁移实现（平台面），
 *  本 case 只保留写入口，语义见 README「边界 stub」。 */
interface SettingsRepository {
    suspend fun putString(key: String, value: String)
    suspend fun putStrings(values: Map<String, String>)
    suspend fun putInt(key: String, value: Int)
    suspend fun putBoolean(key: String, value: Boolean)
    suspend fun putFloat(key: String, value: Float)
}
