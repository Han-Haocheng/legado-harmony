package io.legado.app

import io.legado.app.base.LegacyUiConfigurationPolicy
import io.legado.app.base.hasPlatformNightModeChanged
import io.legado.app.constant.ReadTipType
import io.legado.app.constant.SourceType
import io.legado.app.constant.Theme
import io.legado.app.exception.ConcurrentException
import io.legado.app.exception.EmptyFileException
import io.legado.app.exception.InvalidBooksDirException
import io.legado.app.exception.NoStackTraceException

// cases/misc-m2-logic-roots/harness/Main.kt —— 其余逻辑根批 M-2（#727）：A 档 8 件。
// 直接引用 pin commit 的 8 个上游 Kotlin 真身（ReadTipType / SourceType / Theme / LegacyUiConfiguration /
// ConcurrentException / EmptyFileException / InvalidBooksDirException / NoStackTraceException），
// 与产品 src/scenarios.ts 逐场景同构。
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when (c) {
                '"' -> b.append("\\\"")
                '\\' -> b.append("\\\\")
                '\n' -> b.append("\\n")
                else -> if (c.code < 0x20) b.append("\\u%04x".format(c.code)) else b.append(c)
            }
        }
        return b.toString()
    }

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append("{\"text\":\"").append(esc(row)).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    private fun describe(s: String, tag: String, e: NoStackTraceException) {
        rec(s, tag + ".message=" + e.message)
        rec(s, tag + ".simpleName=" + e.javaClass.simpleName)
        rec(s, tag + ".isNSE=" + (e is NoStackTraceException))
        rec(s, tag + ".isException=" + (e is Exception))
        rec(s, tag + ".stackSize=" + e.stackTrace.size)
        rec(s, tag + ".causeNull=" + (e.cause == null))
        rec(s, tag + ".fillSame=" + (e.fillInStackTrace() === e))
        rec(s, tag + ".stackAfterFill=" + e.stackTrace.size)
    }

    @JvmStatic
    fun main(args: Array<String>) {
        run {
            val s = "s01_read_tip_type"
            rec(s, "tipNone=" + ReadTipType.tipNone)
            rec(s, "tipChapterTitle=" + ReadTipType.tipChapterTitle)
            rec(s, "tipTime=" + ReadTipType.tipTime)
            rec(s, "tipBattery=" + ReadTipType.tipBattery)
            rec(s, "tipPage=" + ReadTipType.tipPage)
            rec(s, "tipTotalProgress=" + ReadTipType.tipTotalProgress)
            rec(s, "tipPageAndTotal=" + ReadTipType.tipPageAndTotal)
            rec(s, "tipBookName=" + ReadTipType.tipBookName)
            rec(s, "tipTimeBattery=" + ReadTipType.tipTimeBattery)
            rec(s, "tipTimeBatteryPercentage=" + ReadTipType.tipTimeBatteryPercentage)
            rec(s, "tipBatteryPercentage=" + ReadTipType.tipBatteryPercentage)
            rec(s, "tipTotalProgress1=" + ReadTipType.tipTotalProgress1)
            rec(s, "tipChapterTitleArrow=" + ReadTipType.tipChapterTitleArrow)
            rec(s, "tipBatteryInside=" + ReadTipType.tipBatteryInside)
            rec(s, "tipBatteryIcon=" + ReadTipType.tipBatteryIcon)
            rec(s, "tipBatteryClassic=" + ReadTipType.tipBatteryClassic)
            rec(s, "tipTimeBatteryClassic=" + ReadTipType.tipTimeBatteryClassic)
            rec(s, "tipChapterTitleArrowClassic=" + ReadTipType.tipChapterTitleArrowClassic)
            rec(s, "tipCustom=" + ReadTipType.tipCustom)
            rec(s, "tipWholeBookPage=" + ReadTipType.tipWholeBookPage)
            rec(s, "tipWholeBookPageAndProgress=" + ReadTipType.tipWholeBookPageAndProgress)
        }
        run {
            val s = "s02_source_type"
            rec(s, "book=" + SourceType.book)
            rec(s, "rss=" + SourceType.rss)
        }
        run {
            val s = "s03_theme"
            rec(s, "values=" + Theme.values().joinToString(","))
            rec(s, "ordinals=" + Theme.values().joinToString(",") { it.ordinal.toString() })
            rec(s, "name.Dark=" + Theme.Dark.name)
            rec(s, "name.Light=" + Theme.Light.name)
            rec(s, "name.Auto=" + Theme.Auto.name)
            rec(s, "valueOf.Dark.ordinal=" + Theme.valueOf("Dark").ordinal)
            rec(s, "valueOf.Light.ordinal=" + Theme.valueOf("Light").ordinal)
            rec(s, "valueOf.Auto.ordinal=" + Theme.valueOf("Auto").ordinal)
        }
        run {
            val s = "s04_legacy_ui_policy"
            rec(s, "values=" + LegacyUiConfigurationPolicy.values().joinToString(","))
            rec(s, "ordinals=" + LegacyUiConfigurationPolicy.values().joinToString(",") { it.ordinal.toString() })
            rec(s, "name.HotApply=" + LegacyUiConfigurationPolicy.HotApply.name)
            rec(s, "name.RebindViewTree=" + LegacyUiConfigurationPolicy.RebindViewTree.name)
            rec(s, "name.ControlledRecreate=" + LegacyUiConfigurationPolicy.ControlledRecreate.name)
            rec(s, "name.ApplyOnNextOpen=" + LegacyUiConfigurationPolicy.ApplyOnNextOpen.name)
        }
        run {
            val s = "s05_has_platform_night_mode_changed"
            val modes = listOf("0", "1", "2", "")
            val prevs: List<Int?> = listOf(null, 0, 0x10, 0x20, 0x30, 0x01, 0x11, 0x21, 0x31, 0x40, 0x50)
            val news = listOf(0, 0x10, 0x20, 0x30, 0x01, 0x11, 0x21, 0x31, 0x40, 0x50)
            for (m in modes) {
                for (p in prevs) {
                    for (n in news) {
                        rec(s, "m=" + m + "|p=" + (p?.toString() ?: "null") + "|n=" + n + "|changed=" + hasPlatformNightModeChanged(m, p, n))
                    }
                }
            }
        }
        run {
            val s = "s06_exceptions"
            describe(s, "nse", NoStackTraceException("boom"))
            describe(s, "empty", EmptyFileException("Unexpected empty File"))
            describe(s, "invaliddir", InvalidBooksDirException("bad dir"))
            val conc = ConcurrentException("wait 100", 100)
            describe(s, "conc", conc)
            rec(s, "conc.waitTime=" + conc.waitTime)
            val conc0 = ConcurrentException("wait 0", 0)
            rec(s, "conc0.message=" + conc0.message)
            rec(s, "conc0.waitTime=" + conc0.waitTime)
            val concNeg = ConcurrentException("wait -5", -5)
            rec(s, "concNeg.message=" + concNeg.message)
            rec(s, "concNeg.waitTime=" + concNeg.waitTime)
        }
        println(render())
    }
}
