package androidx.compose.ui.graphics

/**
 * 边界替身：androidx.compose.ui.graphics.Color + Color.hsl + toArgb。
 * 公式按 AOSP androidx Color.kt（Color.hsl → hslToRgbComponent，sRGB 打包 (x*255f+0.5f).toInt()）
 * 与 Color.toArgb() 逐运算复现；Float 运算用 Kotlin Float（IEEE-754 float32）保持与产品 Math.fround 位级一致。
 */
class Color(val argb: Int) {
    companion object {
        fun hsl(hue: Float, saturation: Float, lightness: Float, alpha: Float = 1f): Color {
            val red = hslToRgbComponent(0, hue, saturation, lightness)
            val green = hslToRgbComponent(8, hue, saturation, lightness)
            val blue = hslToRgbComponent(4, hue, saturation, lightness)
            val a = (alpha.coerceIn(0f, 1f) * 255.0f + 0.5f).toInt()
            val r = (red.coerceIn(0f, 1f) * 255.0f + 0.5f).toInt()
            val g = (green.coerceIn(0f, 1f) * 255.0f + 0.5f).toInt()
            val b = (blue.coerceIn(0f, 1f) * 255.0f + 0.5f).toInt()
            return Color((a shl 24) or (r shl 16) or (g shl 8) or b)
        }

        private fun hslToRgbComponent(n: Int, h: Float, s: Float, l: Float): Float {
            val k = (n.toFloat() + h / 30f) % 12f
            val a = s * minOf(l, 1f - l)
            return l - a * maxOf(-1f, minOf(k - 3f, 9f - k, 1f))
        }
    }
}

fun Color.toArgb(): Int = argb
