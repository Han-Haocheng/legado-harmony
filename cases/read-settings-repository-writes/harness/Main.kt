package io.legado.app.data.repository

import kotlin.coroutines.Continuation
import kotlin.coroutines.EmptyCoroutineContext
import kotlin.coroutines.startCoroutine

/**
 * golden harness for ReadSettingsRepository 的「写路径」方法族（97 个 setter / 98 项）。
 *
 * 观察面：每个 setter 对 SettingsRepository 的最终写入（方法名 + 真实 PreferKey 常量值 + 入参）。
 * AppConfigStore / datastore / ReadSettings / SettingsRepository 都是边界 stub（见 manual-extractions.json），
 * 因此本 case 只钉「setter -> 偏好键 -> 值」的绑定，不覆盖读路径与持久化（见 README 未覆盖清单）。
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
            if (code == 0x22) {
                out.append(BQ).append(Q)
            } else if (code == 0x5C) {
                out.append(BQ).append(BQ)
            } else if (code < 0x20) {
                out.append(BQ).append('u').append("%04x".format(code))
            } else {
                out.append(c)
            }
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

    private fun <T> runBlocking(block: suspend () -> T): T {
        var value: Any? = null
        var failure: Throwable? = null
        var done = false
        block.startCoroutine(
            Continuation(EmptyCoroutineContext) { result ->
                done = true
                if (result.isSuccess) value = result.getOrNull() else failure = result.exceptionOrNull()
            },
        )
        if (!done) throw IllegalStateException("suspended unexpectedly")
        val thrown = failure
        if (thrown != null) throw thrown
        @Suppress("UNCHECKED_CAST")
        return value as T
    }

    private class FakeSettings : SettingsRepository {
        val log = mutableListOf<String>()

        override suspend fun putString(key: String, value: String) {
            log.add("putString(" + key + "=" + value + ")")
        }

        override suspend fun putStrings(values: Map<String, String>) {
            log.add("putStrings(" + values.entries.joinToString(",") { it.key + "=" + it.value } + ")")
        }

        override suspend fun putInt(key: String, value: Int) {
            log.add("putInt(" + key + "=" + value + ")")
        }

        override suspend fun putBoolean(key: String, value: Boolean) {
            log.add("putBoolean(" + key + "=" + value + ")")
        }

        override suspend fun putFloat(key: String, value: Float) {
            log.add("putFloat(" + key + "=" + value + ")")
        }
    }

    private fun one(scenario: String, block: suspend (ReadSettingsRepository) -> Unit) {
        val store = FakeSettings()
        val repo = ReadSettingsRepository(store)
        runBlocking { block(repo) }
        rec(scenario, store.log.joinToString(";"))
    }

    @JvmStatic
    fun main(args: Array<String>) {
        one("01 String 型 setter 键值绑定") { repo -> repo.setScreenOrientation("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setKeepLight("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setTitleBarMode("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setShowBrightnessView("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setBrightnessVwPos("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setReadSliderMode("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setDoubleHorizontalPage("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setProgressBarBehavior("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setClickImgWay("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setFontFolder("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setReadMenuPaletteStyle("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setReadMenuCustomIcons("v") }
        one("01 String 型 setter 键值绑定") { repo -> repo.setTitleBarCustomIcons("v") }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setMenuAlpha(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadBrightness(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setPageTouchSlop(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setMaxLengthWithNoToc(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setAutoReadSpeed(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setSystemTypefaces(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setPreDownloadNum(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadStyleSelect(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setComicStyleSelect(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadBarStyle(3) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBgColor(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuAccentColor(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuContainerColor(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBgColorNight(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuAccentColorNight(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuContainerColorNight(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuTextColor(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuTextColorNight(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuColorMode(2) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuIconStyle(3) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setTitleBarIconStyle(3) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuIconItemsPerRow(9) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuIconRowCount(3) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBottomCornerRadius(33) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuTopBarBlurMode(3) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBottomBarBlurMode(3) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuTopBarBlurStyle(2) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBottomBarBlurStyle(2) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBlurRadius(33) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBlurAlpha(101) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBlurColor(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBlurColorNight(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBorderWidth(5) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBorderColor(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setReadMenuBorderColorNight(1) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setTitleBarIconPosition(4) }
        one("02 Int 型 setter 键值绑定") { repo -> repo.setChineseConverterType(1) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setHideStatusBar(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setHideNavigationBar(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setPaddingDisplayCutouts(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadBodyToLh(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setDefaultSourceChangeAll(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setTextFullJustify(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setTextBottomJustify(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setAdaptSpecialStyle(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setUseZhLayout(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setBrightnessAuto(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setUseUnderline(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setMouseWheelPage(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setVolumeKeyPage(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setVolumeKeyPageOnPlay(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setKeyPageOnLongPress(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setSliderVibrator(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setUseNewTocSheet(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setSelectVibrator(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setAutoChangeSource(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setAutoSuggestDayNight(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadingAnchorEnabled(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadAloudDetachReminderEnabled(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setSelectText(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setNoAnimScrollPage(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setOptimizeRender(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setDisableReturnKey(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setExpandTextMenu(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setShowSelectMenuIcon(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setShowReadTitleAddition(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setTocUiUseReplace(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setTocCountWords(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setShareLayout(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadBarStyleFollowPage(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadMenuIconShowText(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadMenuFloatingBottomBar(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadMenuTopBarLiquidGlassButtons(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadMenuTopBarMergeButtons(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadMenuTopBarTitleCapsule(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadMenuBottomBarLiquidGlassButtons(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setReadMenuFloatingIconLiquidGlass(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setShowTitleBarIcons(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setShowMenuIcon(true) }
        one("03 Boolean 型 setter 键值绑定") { repo -> repo.setTitleBarCompact(true) }
        one("04 Float 型 setter 键值绑定") { repo -> repo.setReadMenuLensRadius(49f) }
        one("05 复合写入口") { repo -> repo.setPageKeys("p", "n") }
        one("05 复合写入口") { repo -> repo.setClickAction("k", 1) }
        one("05 复合写入口") { repo -> repo.setStyleSelect(false, 3) }
        one("05 复合写入口") { repo -> repo.setStyleSelect(true, 3) }
        print(render())
    }
}
