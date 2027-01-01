package android.graphics

import java.io.File

/** 边界替身：android.graphics.Typeface（family + style；createFromFile 读 font: 前缀文件） */
class Typeface(val name: String, val style: Int = NORMAL) {
    companion object {
        const val NORMAL: Int = 0
        const val BOLD: Int = 1
        const val ITALIC: Int = 2
        const val BOLD_ITALIC: Int = 3

        fun createFromFile(file: File): Typeface? {
            if (!file.exists()) return null
            val text = file.readText().trim()
            if (!text.startsWith("font:")) return null
            return Typeface(text.substring(5), NORMAL)
        }

        fun create(preferred: Typeface, style: Int): Typeface = Typeface(preferred.name, style)

        fun create(name: String, style: Int): Typeface = Typeface(name, style)
    }

    override fun toString(): String = name + "#" + style
}