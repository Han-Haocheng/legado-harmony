package androidx.core.graphics

/**
 * 边界替身：androidx.core.graphics.ColorUtils.colorToHSL（AOSP RGBToHSL 逐运算，float32）。
 * alpha 忽略；outHsl = [hue 0..360, saturation 0..1, lightness 0..1]。
 */
object ColorUtils {
    fun colorToHSL(color: Int, outHsl: FloatArray) {
        val ri = (color shr 16) and 0xFF
        val gi = (color shr 8) and 0xFF
        val bi = color and 0xFF
        val rf = ri / 255f
        val gf = gi / 255f
        val bf = bi / 255f

        val max = Math.max(rf, Math.max(gf, bf))
        val min = Math.min(rf, Math.min(gf, bf))
        val deltaMaxMin = max - min

        var h: Float
        var s: Float
        val l = (max + min) / 2f
        if (max == min) {
            h = 0f
            s = 0f
        } else {
            if (max == rf) {
                h = ((gf - bf) / deltaMaxMin) % 6f
            } else if (max == gf) {
                h = ((bf - rf) / deltaMaxMin) + 2f
            } else {
                h = ((rf - gf) / deltaMaxMin) + 4f
            }
            s = deltaMaxMin / (1f - Math.abs(2f * l - 1f))
        }
        h = (h * 60f) % 360f
        if (h < 0) {
            h += 360f
        }
        outHsl[0] = constrain(h, 0f, 360f)
        outHsl[1] = constrain(s, 0f, 1f)
        outHsl[2] = constrain(l, 0f, 1f)
    }

    private fun constrain(amount: Float, low: Float, high: Float): Float =
        if (amount < low) low else if (amount > high) high else amount
}
