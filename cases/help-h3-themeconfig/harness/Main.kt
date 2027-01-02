package io.legado.app.help.config

import android.content.Context
import android.util.DisplayMetrics
import androidx.appcompat.app.AppCompatDelegate
import io.legado.app.constant.PreferKey
import io.legado.app.domain.gateway.AppShellSettings
import io.legado.app.domain.gateway.AppShellSettingsGateway
import io.legado.app.domain.gateway.ThemeSettings
import io.legado.app.domain.gateway.ThemeSettingsGateway
import io.legado.app.ui.book.read.ReadConfigUpdateBus
import io.legado.app.utils.externalFiles
import org.koin.core.context.GlobalContext
import splitties.init.appCtx
import java.io.File
import java.nio.file.Files

/**
 * 闭包内 harness：驱动 ThemeConfigStore 跑确定性场景。
 * 临时目录承载 filesDir/externalFiles（路径从不打印）；gateway/AppCompatDelegate/UpdateBus 为内存替身。
 */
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

    private class ShellGateway(override val currentSettings: AppShellSettings) : AppShellSettingsGateway
    private class ThemeGateway(override val currentSettings: ThemeSettings) : ThemeSettingsGateway

    @JvmStatic
    fun main(args: Array<String>) {
        val root = Files.createTempDirectory("arkts-theme-").toFile()
        appCtx.filesDirOverride = File(root, "files").also { it.mkdirs() }
        appCtx.externalFilesOverride = File(root, "external").also { it.mkdirs() }
        appCtx.configuration.night = false

        val shellSettings = AppShellSettings("1")
        val themeSettings = ThemeSettings(null, null, 0, 0)
        val koin = GlobalContext.get().map
        koin[AppShellSettingsGateway::class.java] = ShellGateway(shellSettings)
        koin[ThemeSettingsGateway::class.java] = ThemeGateway(themeSettings)

        // s1: isNightTheme / getTheme（"1" 浅 / "2" 深 / 其它随系统）
        shellSettings.themeMode = "1"; appCtx.configuration.night = false
        rec("s1_theme_mode", "mode1=" + ThemeConfigStore.isNightTheme + "/" + ThemeConfigStore.getTheme())
        shellSettings.themeMode = "2"; appCtx.configuration.night = false
        rec("s1_theme_mode", "mode2=" + ThemeConfigStore.isNightTheme + "/" + ThemeConfigStore.getTheme())
        shellSettings.themeMode = "0"; appCtx.configuration.night = false
        rec("s1_theme_mode", "mode0light=" + ThemeConfigStore.isNightTheme + "/" + ThemeConfigStore.getTheme())
        shellSettings.themeMode = "0"; appCtx.configuration.night = true
        rec("s1_theme_mode", "mode0dark=" + ThemeConfigStore.isNightTheme + "/" + ThemeConfigStore.getTheme())
        shellSettings.themeMode = "3"; appCtx.configuration.night = true
        rec("s1_theme_mode", "mode3dark=" + ThemeConfigStore.isNightTheme + "/" + ThemeConfigStore.getTheme())
        appCtx.configuration.night = false

        // s2: applyDayNight* / initNightMode
        ReadConfigUpdateBus.posted.clear()
        shellSettings.themeMode = "1"
        ThemeConfigStore.applyDayNight(appCtx)
        rec("s2_apply_day_night", "day=" + AppCompatDelegate.lastMode + "|posted=" + ReadConfigUpdateBus.posted.size + "|" + ReadConfigUpdateBus.posted.last().joinToString(",") { it.name })
        shellSettings.themeMode = "2"
        ThemeConfigStore.applyDayNightLive()
        rec("s2_apply_day_night", "live=" + AppCompatDelegate.lastMode + "|posted=" + ReadConfigUpdateBus.posted.size + "|" + ReadConfigUpdateBus.posted.last().joinToString(",") { it.name })
        shellSettings.themeMode = "0"
        ThemeConfigStore.applyDayNightInit(appCtx)
        rec("s2_apply_day_night", "init=" + AppCompatDelegate.lastMode + "|posted=" + ReadConfigUpdateBus.posted.size)
        shellSettings.themeMode = "9"
        ThemeConfigStore.applyDayNightLive()
        rec("s2_apply_day_night", "other=" + AppCompatDelegate.lastMode + "|posted=" + ReadConfigUpdateBus.posted.size)

        // s3: getDurConfig（白天/夜间 + 默认/偏好色 + 背景图字段）
        shellSettings.themeMode = "1"
        themeSettings.backgroundImageLight = null
        themeSettings.backgroundImageDark = null
        themeSettings.backgroundImageBlurring = 0
        themeSettings.backgroundImageDarkBlurring = 0
        val day = ThemeConfigStore.getDurConfig(appCtx)
        rec("s3_get_dur_config", "day=" + day.themeName + "|" + day.isNightTheme + "|" + day.primaryColor + "|" + day.accentColor + "|" + day.backgroundColor + "|" + day.bottomBackground + "|" + day.backgroundImgPath + "|" + day.backgroundImgBlur)
        appCtx.settings[PreferKey.cPrimary] = 0xFF112233.toInt()
        appCtx.settings[PreferKey.cAccent] = 0xFF445566.toInt()
        appCtx.settings[PreferKey.cBackground] = 0xFF778899.toInt()
        appCtx.settings[PreferKey.cBBackground] = 0xFFAABBCC.toInt()
        themeSettings.backgroundImageLight = "/imgs/light.png"
        themeSettings.backgroundImageBlurring = 2
        val day2 = ThemeConfigStore.getDurConfig(appCtx)
        rec("s3_get_dur_config", "dayPrefs=" + day2.primaryColor + "|" + day2.accentColor + "|" + day2.backgroundColor + "|" + day2.bottomBackground + "|" + day2.backgroundImgPath + "|" + day2.backgroundImgBlur)
        shellSettings.themeMode = "2"
        val night = ThemeConfigStore.getDurConfig(appCtx)
        rec("s3_get_dur_config", "night=" + night.themeName + "|" + night.isNightTheme + "|" + night.primaryColor + "|" + night.accentColor + "|" + night.backgroundColor + "|" + night.bottomBackground + "|" + night.backgroundImgPath + "|" + night.backgroundImgBlur)
        appCtx.settings[PreferKey.cNPrimary] = 0xFF102030.toInt()
        appCtx.settings[PreferKey.cNAccent] = 0xFF405060.toInt()
        appCtx.settings[PreferKey.cNBackground] = 0xFF708090.toInt()
        appCtx.settings[PreferKey.cNBBackground] = 0xFFA0B0C0.toInt()
        themeSettings.backgroundImageDark = "/imgs/dark.png"
        themeSettings.backgroundImageDarkBlurring = 3
        val night2 = ThemeConfigStore.getDurConfig(appCtx)
        rec("s3_get_dur_config", "nightPrefs=" + night2.primaryColor + "|" + night2.accentColor + "|" + night2.backgroundColor + "|" + night2.bottomBackground + "|" + night2.backgroundImgPath + "|" + night2.backgroundImgBlur)
        shellSettings.themeMode = "1"

        // s4: configList 默认 + save + addConfig（新/替换/非法）
        val defaults = ThemeConfigStore.configList
        rec("s4_config_list", "defaultCount=" + defaults.size + "|" + defaults.joinToString(",") { it.themeName })
        rec("s4_config_list", "pathEnds=" + ThemeConfigStore.configFilePath.endsWith("/themeConfig.json") + "|exists=" + File(ThemeConfigStore.configFilePath).exists())
        ThemeConfigStore.save()
        val saved1 = File(ThemeConfigStore.configFilePath).readText()
        rec("s4_config_list", "save1=" + saved1)
        val jsonNew = "\n {\"themeName\":\"测试主题\",\"isNightTheme\":true,\"primaryColor\":\"#112233\",\"accentColor\":\"#445566\",\"backgroundColor\":\"#778899\",\"bottomBackground\":\"#AABBCC\",\"backgroundImgPath\":\"/bg/x.png\",\"backgroundImgBlur\":4} \n"
        rec("s4_config_list", "addNew=" + ThemeConfigStore.addConfig(jsonNew) + "|size=" + ThemeConfigStore.configList.size)
        val saved2 = File(ThemeConfigStore.configFilePath).readText()
        rec("s4_config_list", "save2=" + saved2)
        val jsonReplace = "{\"themeName\":\"默认\",\"isNightTheme\":false,\"primaryColor\":\"#010203\",\"accentColor\":\"#040506\",\"backgroundColor\":\"#070809\",\"bottomBackground\":\"#0A0B0C\"}"
        rec("s4_config_list", "replace=" + ThemeConfigStore.addConfig(jsonReplace) + "|size=" + ThemeConfigStore.configList.size + "|firstPrimary=" + ThemeConfigStore.configList[0].primaryColor)
        val saved2b = File(ThemeConfigStore.configFilePath).readText()
        rec("s4_config_list", "replaceNoSave=" + (saved2b == saved2))
        rec("s4_config_list", "badColor=" + ThemeConfigStore.addConfig("{\"themeName\":\"坏\",\"primaryColor\":\"zzz\",\"accentColor\":\"#111111\",\"backgroundColor\":\"#111111\",\"bottomBackground\":\"#111111\"}") + "|size=" + ThemeConfigStore.configList.size)
        rec("s4_config_list", "badJson=" + ThemeConfigStore.addConfig("not-json") + "|size=" + ThemeConfigStore.configList.size)
        rec("s4_config_list", "jsonArray=" + ThemeConfigStore.addConfig("[1,2]") + "|size=" + ThemeConfigStore.configList.size)
        ThemeConfigStore.save()
        val saved3 = File(ThemeConfigStore.configFilePath).readText()
        rec("s4_config_list", "save3=" + saved3)

        // s5: upConfig（坏文件 no-op / 合法文件新增 / 同名替换不落盘）
        val cfgFile = File(ThemeConfigStore.configFilePath)
        cfgFile.writeText("{broken")
        val beforeSize = ThemeConfigStore.configList.size
        ThemeConfigStore.upConfig()
        rec("s5_up_config", "corruptNoop=" + (ThemeConfigStore.configList.size == beforeSize))
        cfgFile.writeText("[{\"themeName\":\"追加\",\"isNightTheme\":false,\"primaryColor\":\"#111111\",\"accentColor\":\"#222222\",\"backgroundColor\":\"#333333\",\"bottomBackground\":\"#444444\"}]")
        ThemeConfigStore.upConfig()
        rec("s5_up_config", "added=" + ThemeConfigStore.configList.size + "|last=" + ThemeConfigStore.configList.last().themeName)
        cfgFile.writeText("[{\"themeName\":\"追加\",\"isNightTheme\":true,\"primaryColor\":\"#555555\",\"accentColor\":\"#666666\",\"backgroundColor\":\"#777777\",\"bottomBackground\":\"#888888\"}]")
        val fileBeforeReplace = cfgFile.readText()
        ThemeConfigStore.upConfig()
        rec("s5_up_config", "replaced=" + ThemeConfigStore.configList.size + "|lastPrimary=" + ThemeConfigStore.configList.last().primaryColor + "|fileUnchanged=" + (cfgFile.readText() == fileBeforeReplace))

        // s6: getBgImage（Light/Dark + blur 0/非 0 + null/blank/缺失）
        shellSettings.themeMode = "1"
        val light = File(root, "external/bg-light.png").also { it.writeText("img:photo") }
        val metrics = DisplayMetrics().apply { widthPixels = 100; heightPixels = 200 }
        themeSettings.backgroundImageLight = light.absolutePath
        themeSettings.backgroundImageBlurring = 0
        rec("s6_get_bg_image", "light0=" + ThemeConfigStore.getBgImage(appCtx, metrics)?.desc)
        themeSettings.backgroundImageBlurring = 5
        rec("s6_get_bg_image", "lightBlur=" + ThemeConfigStore.getBgImage(appCtx, metrics)?.desc)
        themeSettings.backgroundImageLight = null
        rec("s6_get_bg_image", "lightNull=" + ThemeConfigStore.getBgImage(appCtx, metrics)?.desc)
        themeSettings.backgroundImageLight = "   "
        rec("s6_get_bg_image", "lightBlank=" + ThemeConfigStore.getBgImage(appCtx, metrics)?.desc)
        themeSettings.backgroundImageLight = File(root, "external/missing.png").absolutePath
        themeSettings.backgroundImageBlurring = 0
        rec("s6_get_bg_image", "missing0=" + ThemeConfigStore.getBgImage(appCtx, metrics)?.desc)
        themeSettings.backgroundImageBlurring = 5
        rec("s6_get_bg_image", "missingBlur=" + ThemeConfigStore.getBgImage(appCtx, metrics)?.desc)
        shellSettings.themeMode = "2"
        val dark = File(root, "external/bg-dark.png").also { it.writeText("img:night") }
        themeSettings.backgroundImageDark = dark.absolutePath
        themeSettings.backgroundImageDarkBlurring = 2
        rec("s6_get_bg_image", "dark=" + ThemeConfigStore.getBgImage(appCtx, metrics)?.desc)

        // s7: clearBg（两个目录按当前明暗保留对应文件）
        val bgDir = File(appCtx.externalFiles, PreferKey.bgImage).also { it.mkdirs() }
        val bgNDir = File(appCtx.externalFiles, PreferKey.bgImageN).also { it.mkdirs() }
        val keepLight = File(bgDir, "keep.png").also { it.writeText("img:keep") }
        val dropLight = File(bgDir, "drop.png").also { it.writeText("img:drop") }
        val keepDark = File(bgNDir, "keepN.png").also { it.writeText("img:keepN") }
        val dropDark = File(bgNDir, "dropN.png").also { it.writeText("img:dropN") }
        themeSettings.backgroundImageLight = keepLight.absolutePath
        themeSettings.backgroundImageDark = keepDark.absolutePath
        ThemeConfigStore.clearBg()
        rec("s7_clear_bg", "light=" + keepLight.exists() + "/" + dropLight.exists() + "|dark=" + keepDark.exists() + "/" + dropDark.exists())

        // s8: Config 模型 equals / hashCode / toMap
        val c1 = ThemeConfigStore.Config("Alpha", false, "#111111", "#222222", "#333333", "#444444", null, 0)
        val c2 = ThemeConfigStore.Config("Alpha", false, "#111111", "#222222", "#333333", "#444444", null, 0)
        val c3 = ThemeConfigStore.Config("Beta", false, "#111111", "#222222", "#333333", "#444444", null, 0)
        val c4 = ThemeConfigStore.Config("Alpha", false, "#111111", "#222222", "#333333", "#444444", "/bg/x.png", 2)
        rec("s8_config_model", "eq=" + c1.equals(c2) + "/" + c1.equals(c3) + "/" + c1.equals(c4) + "/" + c1.equals(null))
        rec("s8_config_model", "hash=" + c1.hashCode() + "/" + c2.hashCode() + "/" + c3.hashCode() + "/" + c4.hashCode())
        rec("s8_config_model", "map=" + c1.toMap().entries.joinToString(",") { it.key + "=" + it.value })
        rec("s8_config_model", "map4=" + c4.toMap().entries.joinToString(",") { it.key + "=" + it.value })

        print(render())
    }
}