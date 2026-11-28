package io.legado.app.data.repository

import androidx.datastore.preferences.core.Preferences
import io.legado.app.constant.PreferKey
import io.legado.app.domain.model.settings.ReadSettings

/**
 * golden harness for read-settings-repository-defaults-b：
 *   01 toGatewayPrefMap 的 117 项键映射；02 该映射回灌 Preferences 的往返一致；
 *   03 showBrightnessView 遗留键回退；04 brightnessVwPos 的 when(legacy) 三档；05 依赖默认与常量默认。
 * ReadSettings.kt / PreferKey.kt / ReadSettingsRepository.kt 都是真文件。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val Q: Char = 0x22.toChar()
    private val BQ: Char = 0x5C.toChar()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            if (code == 0x22) { out.append(BQ).append(Q) }
            else if (code == 0x5C) { out.append(BQ).append(BQ) }
            else if (code < 0x20) { out.append(BQ).append('u').append("%04x".format(code)) }
            else { out.append(c) }
        }
        return out.toString()
    }

    private fun quote(s: String): String = Q + s + Q

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append('{').append(quote("scenario")).append(':').append(quote(esc(name)))
            sb.append(',').append(quote("pages")).append(':').append('[')
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append('{').append(quote("text")).append(':').append(quote(esc(row))).append('}')
            }
            sb.append(']').append('}')
        }
        sb.append(']')
        return sb.toString()
    }

    @JvmStatic
    fun main(args: Array<String>) {
        val repo = ReadSettingsRepository(NoopSettings())
        val prefs = Preferences(emptyMap())
        val defaults = repo.run { prefs.toReadSettings() }

        val map = defaults.toGatewayPrefMap()
        for ((k, v) in map) {
            rec("01 toGatewayPrefMap 全量键映射", k + "=" + v)
        }

        val stored = LinkedHashMap<String, Any?>()
        for ((k, v) in map) {
            if (v != null) stored[k] = v
        }
        val back = repo.run { Preferences(stored).toReadSettings() }
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "screenOrientation=" + back.screenOrientation)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "keepLight=" + back.keepLight)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "hideStatusBar=" + back.hideStatusBar)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "hideNavigationBar=" + back.hideNavigationBar)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "paddingDisplayCutouts=" + back.paddingDisplayCutouts)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "titleBarMode=" + back.titleBarMode)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "menuAlpha=" + back.menuAlpha)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readBodyToLh=" + back.readBodyToLh)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "defaultSourceChangeAll=" + back.defaultSourceChangeAll)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "textFullJustify=" + back.textFullJustify)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "textBottomJustify=" + back.textBottomJustify)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "adaptSpecialStyle=" + back.adaptSpecialStyle)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "useZhLayout=" + back.useZhLayout)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "showBrightnessView=" + back.showBrightnessView)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "brightnessVwPos=" + back.brightnessVwPos)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readBrightness=" + back.readBrightness)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "brightnessAuto=" + back.brightnessAuto)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "useUnderline=" + back.useUnderline)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readSliderMode=" + back.readSliderMode)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "doubleHorizontalPage=" + back.doubleHorizontalPage)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "progressBarBehavior=" + back.progressBarBehavior)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "mouseWheelPage=" + back.mouseWheelPage)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "volumeKeyPage=" + back.volumeKeyPage)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "volumeKeyPageOnPlay=" + back.volumeKeyPageOnPlay)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "keyPageOnLongPress=" + back.keyPageOnLongPress)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "swipeToAddBookmark=" + back.swipeToAddBookmark)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "bookmarkBadgeImage=" + back.bookmarkBadgeImage)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "bookmarkBadgeSize=" + back.bookmarkBadgeSize)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "pageTouchSlop=" + back.pageTouchSlop)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "sliderVibrator=" + back.sliderVibrator)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "useNewTocSheet=" + back.useNewTocSheet)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "maxLengthWithNoToc=" + back.maxLengthWithNoToc)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "themeGridColumns=" + back.themeGridColumns)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "selectVibrator=" + back.selectVibrator)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "autoChangeSource=" + back.autoChangeSource)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "autoSuggestDayNight=" + back.autoSuggestDayNight)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readingAnchorEnabled=" + back.readingAnchorEnabled)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readAloudDetachReminderEnabled=" + back.readAloudDetachReminderEnabled)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "selectText=" + back.selectText)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "noAnimScrollPage=" + back.noAnimScrollPage)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickImgWay=" + back.clickImgWay)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "optimizeRender=" + back.optimizeRender)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "disableReturnKey=" + back.disableReturnKey)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "expandTextMenu=" + back.expandTextMenu)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "showSelectMenuIcon=" + back.showSelectMenuIcon)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "textSelectMenuConfig=" + back.textSelectMenuConfig)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "lastMarkingStyle=" + back.lastMarkingStyle)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "showReadTitleAddition=" + back.showReadTitleAddition)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "autoReadSpeed=" + back.autoReadSpeed)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "systemTypefaces=" + back.systemTypefaces)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "paragraphBubblePackage=" + back.paragraphBubblePackage)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "forceSoftwareParagraphBubble=" + back.forceSoftwareParagraphBubble)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "preDownloadNum=" + back.preDownloadNum)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "preDownloadNumPrev=" + back.preDownloadNumPrev)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "prevKeys=" + back.prevKeys)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "nextKeys=" + back.nextKeys)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "tocUiUseReplace=" + back.tocUiUseReplace)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "tocCountWords=" + back.tocCountWords)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readUrlInBrowser=" + back.readUrlInBrowser)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readStyleSelect=" + back.readStyleSelect)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "comicStyleSelect=" + back.comicStyleSelect)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "shareLayout=" + back.shareLayout)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readBarStyleFollowPage=" + back.readBarStyleFollowPage)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readBarStyle=" + back.readBarStyle)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionTL=" + back.clickActionTL)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionTC=" + back.clickActionTC)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionTR=" + back.clickActionTR)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionML=" + back.clickActionML)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionMC=" + back.clickActionMC)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionMR=" + back.clickActionMR)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionBL=" + back.clickActionBL)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionBC=" + back.clickActionBC)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "clickActionBR=" + back.clickActionBR)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "fontFolder=" + back.fontFolder)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBgColor=" + back.readMenuBgColor)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuAccentColor=" + back.readMenuAccentColor)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuContainerColor=" + back.readMenuContainerColor)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBgColorNight=" + back.readMenuBgColorNight)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuAccentColorNight=" + back.readMenuAccentColorNight)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuContainerColorNight=" + back.readMenuContainerColorNight)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTextColor=" + back.readMenuTextColor)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTextColorNight=" + back.readMenuTextColorNight)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuColorMode=" + back.readMenuColorMode)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuIconShowText=" + back.readMenuIconShowText)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuIconStyle=" + back.readMenuIconStyle)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "titleBarIconStyle=" + back.titleBarIconStyle)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuIconItemsPerRow=" + back.readMenuIconItemsPerRow)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuIconRowCount=" + back.readMenuIconRowCount)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBottomCornerRadius=" + back.readMenuBottomCornerRadius)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuFloatingBottomBar=" + back.readMenuFloatingBottomBar)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTopBarBlurMode=" + back.readMenuTopBarBlurMode)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBottomBarBlurMode=" + back.readMenuBottomBarBlurMode)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTopBarLiquidGlassButtons=" + back.readMenuTopBarLiquidGlassButtons)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTopBarMergeButtons=" + back.readMenuTopBarMergeButtons)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTopBarTitleCapsule=" + back.readMenuTopBarTitleCapsule)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBottomBarLiquidGlassButtons=" + back.readMenuBottomBarLiquidGlassButtons)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuFloatingIconLiquidGlass=" + back.readMenuFloatingIconLiquidGlass)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuTopBarBlurStyle=" + back.readMenuTopBarBlurStyle)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBottomBarBlurStyle=" + back.readMenuBottomBarBlurStyle)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBlurRadius=" + back.readMenuBlurRadius)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBlurAlpha=" + back.readMenuBlurAlpha)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBlurColor=" + back.readMenuBlurColor)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBlurColorNight=" + back.readMenuBlurColorNight)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuPaletteStyle=" + back.readMenuPaletteStyle)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuLensRadius=" + back.readMenuLensRadius)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBorderWidth=" + back.readMenuBorderWidth)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBorderColor=" + back.readMenuBorderColor)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuBorderColorNight=" + back.readMenuBorderColorNight)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "readMenuCustomIcons=" + back.readMenuCustomIcons)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "titleBarCustomIcons=" + back.titleBarCustomIcons)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "titleBarIconPosition=" + back.titleBarIconPosition)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "showTitleBarIcons=" + back.showTitleBarIcons)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "chineseConverterType=" + back.chineseConverterType)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "showMenuIcon=" + back.showMenuIcon)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "titleBarCompact=" + back.titleBarCompact)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "moreActionsConfig=" + back.moreActionsConfig)
        rec("02 往返：toGatewayPrefMap -> Preferences -> toReadSettings", "paragraphCommentHeightPercent=" + back.paragraphCommentHeightPercent)

        rec("03 showBrightnessView 遗留回退", "legacyOnly=" + repo.run { Preferences(mapOf(PreferKey.showBrightnessView to "2")).toReadSettings().showBrightnessView })
        rec("03 showBrightnessView 遗留回退", "newKeyWins=" + repo.run { Preferences(mapOf(PreferKey.readBrightnessMode to "1", PreferKey.showBrightnessView to "2")).toReadSettings().showBrightnessView })
        rec("03 showBrightnessView 遗留回退", "empty=" + repo.run { Preferences(emptyMap()).toReadSettings().showBrightnessView })

        rec("04 brightnessVwPos 遗留回退", "legacyString=" + repo.run { Preferences(mapOf(PreferKey.brightnessVwPos to "0")).toReadSettings().brightnessVwPos })
        rec("04 brightnessVwPos 遗留回退", "legacyTrue=" + repo.run { Preferences(mapOf(PreferKey.brightnessVwPos to true)).toReadSettings().brightnessVwPos })
        rec("04 brightnessVwPos 遗留回退", "legacyFalse=" + repo.run { Preferences(mapOf(PreferKey.brightnessVwPos to false)).toReadSettings().brightnessVwPos })
        rec("04 brightnessVwPos 遗留回退", "empty=" + repo.run { Preferences(emptyMap()).toReadSettings().brightnessVwPos })
        rec("04 brightnessVwPos 遗留回退", "newKeyWins=" + repo.run { Preferences(mapOf(PreferKey.readBrightnessControlPosition to "0", PreferKey.brightnessVwPos to "1")).toReadSettings().brightnessVwPos })

        rec("05 依赖默认", "comicFromRead=" + repo.run { Preferences(mapOf(PreferKey.readStyleSelect to 2)).toReadSettings().comicStyleSelect })
        rec("05 依赖默认", "blurStyleDefault=" + repo.run { Preferences(emptyMap()).toReadSettings().readMenuTopBarBlurStyle })

        print(render())
    }
}

private class NoopSettings : SettingsRepository {
    override suspend fun putString(key: String, value: String) = Unit
    override suspend fun putStrings(values: Map<String, String>) = Unit
    override suspend fun putInt(key: String, value: Int) = Unit
    override suspend fun putBoolean(key: String, value: Boolean) = Unit
    override suspend fun putFloat(key: String, value: Float) = Unit
}
