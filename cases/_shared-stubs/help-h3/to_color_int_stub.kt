package androidx.core.graphics

/** 边界替身：androidx.core.graphics.toColorInt（Android Color.parseColor 的 #RGB/#ARGB/#RRGGBB/#AARRGGBB 分支） */
fun String.toColorInt(): Int {
    val v = this.trim()
    require(v.startsWith("#")) { "Unknown color: $this" }
    val d = v.substring(1)
    require(d.length == 3 || d.length == 4 || d.length == 6 || d.length == 8) { "Unknown color: $this" }
    require(d.all { it in "0123456789abcdefABCDEF" }) { "Unknown color: $this" }
    val full = when (d.length) {
        3 -> "ff" + d.map { "$it$it" }.joinToString("")
        4 -> d.map { "$it$it" }.joinToString("")
        6 -> "ff$d"
        else -> d
    }
    return full.toLong(16).toInt()
}