package io.legado.app.feature.reader.core.cast

import com.google.gson.annotations.SerializedName

/**
 * CastCapsuleStyle 的 JVM golden harness（数据面 1:1：16 个场景行 / 8 个场景）。
 *
 * 只覆盖 **CastCapsuleStyle 本类**可脱离 Android 运行的行为：12 字段默认值、@SerializedName 声明序、
 * isDefault、backgroundColor/backgroundImage 的日夜回退、safe、copy。
 * 不覆盖（列在 README「证据边界」）：CastCapsuleStyleStore 的 prefs/signature/resolved —— 上游那边依赖
 * appCtx/SharedPreferences/GSON 运行期 jar，本工具 kotlinc 与运行期 classpath 都不含外部 jar；
 * 那部分由产品侧 runner 断言（run.mjs）取证，不进 golden。
 */
object Main {
    private val scenarios: LinkedHashMap<String, MutableList<String>> = LinkedHashMap()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when (c) {
                '"' -> b.append('\\').append('"')
                '\\' -> b.append('\\').append('\\')
                '\n' -> b.append('\\').append('n')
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

    private fun fieldsOf(style: CastCapsuleStyle): String =
        "cornerRadius=" + style.cornerRadius + "|bgColor=" + style.bgColor + "|bgColorNight=" + style.bgColorNight +
            "|bgImage=" + style.bgImage + "|bgImageNight=" + style.bgImageNight + "|avatarRadius=" + style.avatarRadius +
            "|avatarScale=" + style.avatarScale + "|avatarDx=" + style.avatarDx + "|avatarDy=" + style.avatarDy +
            "|showAvatar=" + style.showAvatar + "|showName=" + style.showName + "|showPool=" + style.showPool

    @JvmStatic
    fun main(args: Array<String>) {
        val d = CastCapsuleStyle()

        // s1 12 个字段的默认值（声明序）
        rec("s1_defaults", fieldsOf(d))

        // s2 @SerializedName 声明序 = 写盘 JSON 的键序（GSON 按字段声明序输出）
        val annotated = CastCapsuleStyle::class.java.declaredFields
            .filter { it.isAnnotationPresent(SerializedName::class.java) }
        rec(
            "s2_keyOrder",
            annotated.joinToString(",") { f -> f.name + "=" + f.getAnnotation(SerializedName::class.java).value },
        )

        // s3 isDefault：默认实例 / Default 常量都是 true，且 Default 是同一实例
        rec(
            "s3_isDefault",
            "fresh=" + d.isDefault() + "|constant=" + CastCapsuleStyle.Default.isDefault() +
                "|sameInstance=" + (CastCapsuleStyle.Default === CastCapsuleStyle.Default),
        )

        // s4 逐字段改动后 isDefault 必须为 false（12 行，声明序）
        val variants = listOf(
            d.copy(cornerRadius = d.cornerRadius + 1),
            d.copy(bgColor = d.bgColor + 1),
            d.copy(bgColorNight = d.bgColorNight + 1),
            d.copy(bgImage = "x"),
            d.copy(bgImageNight = "x"),
            d.copy(avatarRadius = d.avatarRadius + 1),
            d.copy(avatarScale = d.avatarScale + 1),
            d.copy(avatarDx = d.avatarDx + 1),
            d.copy(avatarDy = d.avatarDy + 1),
            d.copy(showAvatar = !d.showAvatar),
            d.copy(showName = !d.showName),
            d.copy(showPool = !d.showPool),
        )
        rec("s4_fieldWiseNotDefault", variants.joinToString(",") { it.isDefault().toString() })

        // s5 backgroundColor：日间取 bgColor；夜间有值取 bgColorNight，0 回落 bgColor
        val c1 = CastCapsuleStyle(bgColor = 5, bgColorNight = 0)
        val c2 = CastCapsuleStyle(bgColor = 5, bgColorNight = 9)
        val c3 = CastCapsuleStyle(bgColor = 0, bgColorNight = 9)
        val c4 = CastCapsuleStyle(bgColor = 0, bgColorNight = 0)
        rec(
            "s5_bgColor",
            "day=" + c1.backgroundColor(false) + "|nightFallback=" + c1.backgroundColor(true) +
                "|night=" + c2.backgroundColor(true) + "|nightOnly=" + c3.backgroundColor(true) +
                "|bothZero=" + c4.backgroundColor(true),
        )

        // s6 backgroundImage：夜间空串回落日间图
        val i1 = CastCapsuleStyle(bgImage = "d", bgImageNight = "")
        val i2 = CastCapsuleStyle(bgImage = "d", bgImageNight = "n")
        val i3 = CastCapsuleStyle(bgImage = "", bgImageNight = "n")
        val i4 = CastCapsuleStyle(bgImage = "", bgImageNight = "")
        rec(
            "s6_bgImage",
            "day=" + i1.backgroundImage(false) + "|nightFallback=" + i1.backgroundImage(true) +
                "|night=" + i2.backgroundImage(true) + "|nightOnly=" + i3.backgroundImage(true) +
                "|bothEmpty=" + i4.backgroundImage(true),
        )

        // s7 safe：null 回 Default（同一实例），非空原样返回
        val kept = CastCapsuleStyle(cornerRadius = 1)
        rec(
            "s7_safe",
            "nullDefault=" + (CastCapsuleStyle.safe(null) === CastCapsuleStyle.Default) +
                "|keeps=" + (CastCapsuleStyle.safe(kept) === kept),
        )

        // s8 copy()：字段值逐个照抄
        val src = d.copy(bgColor = 7, showName = false)
        rec("s8_copy", fieldsOf(src.copy()))

        println(render())
    }
}
