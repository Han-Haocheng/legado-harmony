package io.legado.app.help.config

import android.graphics.Bitmap
import android.graphics.Typeface
import io.legado.app.domain.gateway.AppShellSettings
import io.legado.app.domain.gateway.AppShellSettingsGateway
import io.legado.app.domain.gateway.ThemeSettings
import io.legado.app.domain.gateway.ThemeSettingsGateway
import io.legado.app.model.ReadSessionState
import io.legado.app.utils.SvgUtils
import org.koin.core.context.GlobalContext
import splitties.init.appCtx
import java.io.File
import java.nio.file.Files

/**
 * 闭包内 harness：驱动 ReadStyleResolver（模式/背景/路径/绘制）与 PackageSvgResourceResolver
 * （SVG 图像/字体解析）跑确定性场景。临时目录承载文件；gateway/ReadSessionState 为内存替身。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private var root: File = File(".")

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

    private fun rel(p: String?): String {
        if (p == null) return "null"
        val prefix = root.path + File.separator
        return if (p.startsWith(prefix)) p.substring(prefix.length) else p
    }

    private fun bm(b: Bitmap?): String {
        if (b == null) return "null"
        return b.desc + "/" + b.width + "x" + b.height
    }

    private fun drawableDesc(bg: ReadBookConfig.Config, w: Int, h: Int, night: Boolean? = null): String {
        val d = if (night == null) ReadStyleResolver.currentBackgroundDrawable(bg, w, h)
            else ReadStyleResolver.currentBackgroundDrawable(bg, w, h, night)
        return d.toString()
    }

    private fun bgStr(bg: ReadBookConfig.Config): String {
        return bg.bgType.toString() + ":" + bg.bgStr + "|" + bg.bgTypeNight + ":" + bg.bgStrNight + "|" + bg.bgTypeEInk + ":" + bg.bgStrEInk
    }

    private class ShellGateway(override val currentSettings: AppShellSettings) : AppShellSettingsGateway
    private class ThemeGateway(override val currentSettings: ThemeSettings) : ThemeSettingsGateway

    @JvmStatic
    fun main(args: Array<String>) {
        root = Files.createTempDirectory("arkts-style-").toFile()
        appCtx.filesDirOverride = root
        appCtx.externalFilesOverride = root
        appCtx.configuration.night = false

        val shell = AppShellSettings("1")
        val theme = ThemeSettings(null, null, 0, 0, "0")
        val koin = GlobalContext.get().map
        koin[AppShellSettingsGateway::class.java] = ShellGateway(shell)
        koin[ThemeSettingsGateway::class.java] = ThemeGateway(theme)

        // s1: 模式与夜间判定
        ReadSessionState.isDarkThemeOverride = null
        shell.themeMode = "1"; appCtx.configuration.night = false; theme.appTheme = "0"
        rec("s1_theme_mode", "day=" + ReadStyleResolver.currentMode() + "/" + ReadStyleResolver.isNightTheme())
        shell.themeMode = "2"; appCtx.configuration.night = false
        rec("s1_theme_mode", "night=" + ReadStyleResolver.currentMode() + "/" + ReadStyleResolver.isNightTheme())
        shell.themeMode = "0"; appCtx.configuration.night = false
        rec("s1_theme_mode", "followLight=" + ReadStyleResolver.currentMode() + "/" + ReadStyleResolver.isNightTheme())
        appCtx.configuration.night = true
        rec("s1_theme_mode", "followDark=" + ReadStyleResolver.currentMode() + "/" + ReadStyleResolver.isNightTheme())
        shell.themeMode = "2"; theme.appTheme = "4"
        rec("s1_theme_mode", "eink=" + ReadStyleResolver.currentMode() + "/" + ReadStyleResolver.isNightTheme())
        shell.themeMode = "1"
        rec("s1_theme_mode", "einkDay=" + ReadStyleResolver.currentMode() + "/" + ReadStyleResolver.isNightTheme())
        theme.appTheme = "0"
        ReadSessionState.isDarkThemeOverride = true
        rec("s1_theme_mode", "overrideTrue=" + ReadStyleResolver.currentMode() + "/" + ReadStyleResolver.isNightTheme())
        shell.themeMode = "2"; ReadSessionState.isDarkThemeOverride = false
        rec("s1_theme_mode", "overrideFalse=" + ReadStyleResolver.currentMode() + "/" + ReadStyleResolver.isNightTheme())
        ReadSessionState.isDarkThemeOverride = null
        shell.themeMode = "1"
        rec("s1_theme_mode", "argNight=" + ReadStyleResolver.currentMode(true) + "/" + ReadStyleResolver.currentMode(false))
        rec("s1_theme_mode", "resolve=" + resolveReadStyleMode(true, true) + "/" + resolveReadStyleMode(false, true) + "/" + resolveReadStyleMode(false, false) + "/" + resolveReadStyleMode(true, false))

        // s2: currentBackground
        val bg = ReadBookConfig.Config(0, "#FFFFFF", 0, "#000000", 0, "#EEEEEE")
        shell.themeMode = "1"
        val d1 = ReadStyleResolver.currentBackground(bg)
        rec("s2_current_background", "day=" + d1.type + ":" + d1.value)
        shell.themeMode = "2"
        val d2 = ReadStyleResolver.currentBackground(bg)
        rec("s2_current_background", "night=" + d2.type + ":" + d2.value)
        theme.appTheme = "4"
        val d3 = ReadStyleResolver.currentBackground(bg)
        rec("s2_current_background", "eink=" + d3.type + ":" + d3.value)
        theme.appTheme = "0"
        shell.themeMode = "1"
        val d4 = ReadStyleResolver.currentBackground(bg, true)
        rec("s2_current_background", "argNight=" + d4.type + ":" + d4.value)
        shell.themeMode = "2"
        val d5 = ReadStyleResolver.currentBackground(bg, false)
        rec("s2_current_background", "argDay=" + d5.type + ":" + d5.value)

        // s3: backgroundPath
        val absFile = File(root, "abs.png").also { it.writeText("img:abs") }
        val pathCfg = ReadBookConfig.Config(0, "#FFFFFF", 2, "pic.png", 2, absFile.absolutePath)
        rec("s3_background_path", "idx0=" + rel(ReadStyleResolver.backgroundPath(pathCfg, 0)))
        rec("s3_background_path", "idx1=" + rel(ReadStyleResolver.backgroundPath(pathCfg, 1)))
        rec("s3_background_path", "idx2=" + rel(ReadStyleResolver.backgroundPath(pathCfg, 2)))
        rec("s3_background_path", "typeNot2=" + rel(ReadStyleResolver.backgroundPath(1, "x.png")))
        rec("s3_background_path", "bgType2Bare=" + rel(ReadStyleResolver.backgroundPath(2, "bare.png")))
        rec("s3_background_path", "bgType2Abs=" + rel(ReadStyleResolver.backgroundPath(2, absFile.absolutePath)))
        rec("s3_background_path", "bgType2RelMissing=" + rel(ReadStyleResolver.backgroundPath(2, "files/none.png")))

        // s4: currentBackgroundDrawable
        val colorCfg = ReadBookConfig.Config(0, "#AABBCC", 0, "#000000", 0, "#EEEEEE")
        shell.themeMode = "1"
        rec("s4_background_drawable", "color=" + drawableDesc(colorCfg, 100, 200))
        val assetCfg = ReadBookConfig.Config(1, "a.png", 0, "#000000", 0, "#EEEEEE")
        rec("s4_background_drawable", "asset=" + drawableDesc(assetCfg, 100, 200))
        val assetMissingCfg = ReadBookConfig.Config(1, "missing.png", 0, "#000000", 0, "#EEEEEE")
        rec("s4_background_drawable", "assetMissing=" + drawableDesc(assetMissingCfg, 100, 200))
        File(root, "bg").mkdirs()
        File(root, "bg/pic.png").writeText("img:photo")
        val imageCfg = ReadBookConfig.Config(2, "pic.png", 0, "#000000", 0, "#EEEEEE")
        rec("s4_background_drawable", "image=" + drawableDesc(imageCfg, 100, 200))
        rec("s4_background_drawable", "zeroSize=" + drawableDesc(imageCfg, 0, 200))
        val badColorCfg = ReadBookConfig.Config(0, "#zzz", 0, "#000000", 0, "#EEEEEE")
        rec("s4_background_drawable", "badColor=" + drawableDesc(badColorCfg, 100, 200))
        val badImageCfg = ReadBookConfig.Config(2, "/nonexistent/x.png", 0, "#000000", 0, "#EEEEEE")
        rec("s4_background_drawable", "missingImage=" + drawableDesc(badImageCfg, 100, 200))
        val nightCfg = ReadBookConfig.Config(1, "a.png", 1, "b.png", 0, "#EEEEEE")
        rec("s4_background_drawable", "argNight=" + drawableDesc(nightCfg, 100, 200, true))

        // s5: withCurrentBackground
        val base = ReadBookConfig.Config(0, "#FFFFFF", 0, "#000000", 0, "#EEEEEE")
        shell.themeMode = "1"; theme.appTheme = "0"
        rec("s5_with_current_background", "day=" + bgStr(ReadStyleResolver.withCurrentBackground(base, 2, "day.png")))
        shell.themeMode = "2"
        rec("s5_with_current_background", "night=" + bgStr(ReadStyleResolver.withCurrentBackground(base, 1, "night.png")))
        theme.appTheme = "4"
        rec("s5_with_current_background", "eink=" + bgStr(ReadStyleResolver.withCurrentBackground(base, 2, "eink.png")))
        theme.appTheme = "0"

        // PackageSvgResourceResolver 场景
        File(root, "assets").mkdirs()
        File(root, "images").mkdirs()
        File(root, "assets/logo.svg").writeText("svg:logo")
        File(root, "images/pic.png").writeText("raster:100x50:pic")
        File(root, "assets/font.ttf").writeText("font:MyFont")
        File(root, "assets/badfont.ttf").writeText("bad")
        File(root, "assets/badimg.png").writeText("broken")
        val resources = listOf(
            PackageResource("logo", "assets/logo.svg", "image"),
            PackageResource("pic", "images/pic.png", "image"),
            PackageResource("font", "assets/font.ttf", "font"),
            PackageResource("badfont", "assets/badfont.ttf", "font"),
            PackageResource("badimg", "assets/badimg.png", "image")
        )
        val resolver = PackageSvgResourceResolver(root, resources, 10, 10) { Typeface("Pref", 0) }

        // s6: isFormatSupported
        rec("s6_svg_format", "png=" + resolver.isFormatSupported("image/png") + "|upper=" + resolver.isFormatSupported("IMAGE/SVG+XML") + "|text=" + resolver.isFormatSupported("text/plain") + "|empty=" + resolver.isFormatSupported(""))

        // s7: resolveImage
        rec("s7_svg_resolve_image", "svg=" + bm(resolver.resolveImage("assets/logo.svg")))
        rec("s7_svg_resolve_image", "alias=" + bm(resolver.resolveImage("asset://logo")))
        rec("s7_svg_resolve_image", "raster=" + bm(resolver.resolveImage("images/pic.png")))
        rec("s7_svg_resolve_image", "missing=" + bm(resolver.resolveImage("images/missing.png")))
        rec("s7_svg_resolve_image", "traversal=" + bm(resolver.resolveImage("../etc")))
        rec("s7_svg_resolve_image", "empty=" + bm(resolver.resolveImage("")))
        rec("s7_svg_resolve_image", "wrongType=" + bm(resolver.resolveImage("assets/font.ttf")))
        rec("s7_svg_resolve_image", "badImg=" + bm(resolver.resolveImage("assets/badimg.png")))
        val smallResolver = PackageSvgResourceResolver(root, resources, 0, 0)
        rec("s7_svg_resolve_image", "zeroSvg=" + bm(smallResolver.resolveImage("assets/logo.svg")))
        rec("s7_svg_resolve_image", "zeroRaster=" + bm(smallResolver.resolveImage("images/pic.png")))
        val nullRootResolver = PackageSvgResourceResolver(null, resources, 10, 10)
        rec("s7_svg_resolve_image", "nullRoot=" + bm(nullRootResolver.resolveImage("assets/logo.svg")))

        // s8: 递归守卫
        val guardResolver = PackageSvgResourceResolver(root, resources, 10, 10)
        var inner: Bitmap? = null
        SvgUtils.onCreate = { inner = guardResolver.resolveImage("assets/logo.svg") }
        val outer = guardResolver.resolveImage("assets/logo.svg")
        SvgUtils.onCreate = null
        rec("s8_svg_recursion_guard", "outer=" + bm(outer) + "|inner=" + bm(inner))
        rec("s8_svg_recursion_guard", "after=" + bm(guardResolver.resolveImage("assets/logo.svg")))

        // s9: resolveFont
        val fontResolver = PackageSvgResourceResolver(root, resources, 10, 10) { Typeface("Pref", 0) }
        rec("s9_svg_resolve_font", "pkg=" + fontResolver.resolveFont("assets/font.ttf", 400, ""))
        rec("s9_svg_resolve_font", "pkgBoldItalic=" + fontResolver.resolveFont("assets/font.ttf", 700, "italic"))
        rec("s9_svg_resolve_font", "badBoldItalic=" + fontResolver.resolveFont("assets/badfont.ttf", 700, "italic"))
        rec("s9_svg_resolve_font", "badBold=" + fontResolver.resolveFont("assets/badfont.ttf", 600, ""))
        rec("s9_svg_resolve_font", "badOblique=" + fontResolver.resolveFont("none.ttf", 500, "oblique"))
        rec("s9_svg_resolve_font", "badNormal=" + fontResolver.resolveFont("none.ttf", 500, ""))
        rec("s9_svg_resolve_font", "badUnder=" + fontResolver.resolveFont("none.ttf", 500, "ITALIC-underline"))
        val throwResolver = PackageSvgResourceResolver(root, resources, 10, 10) { throw RuntimeException("no fallback") }
        rec("s9_svg_resolve_font", "blankName=" + throwResolver.resolveFont("   ", 700, "ITALIC"))
        rec("s9_svg_resolve_font", "customName=" + throwResolver.resolveFont("Custom", 400, ""))
        rec("s9_svg_resolve_font", "nullRootFont=" + nullRootResolver.resolveFont("assets/font.ttf", 400, ""))

        print(render())
    }
}