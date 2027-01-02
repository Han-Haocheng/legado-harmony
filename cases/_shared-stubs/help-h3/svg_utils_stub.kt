package io.legado.app.utils

import android.graphics.Bitmap
import java.io.InputStream

/** 边界替身：上游 utils/SvgUtils.kt 的 createBitmap(input, width, height)；onCreate hook 供递归守卫场景 */
object SvgUtils {
    var onCreate: (() -> Unit)? = null

    fun createBitmap(input: InputStream, width: Int, height: Int): Bitmap? {
        val text = input.readBytes().toString(Charsets.UTF_8).trim()
        onCreate?.invoke()
        if (!text.startsWith("svg:")) return null
        return Bitmap("svg:" + text + ":" + width + "x" + height, width, height)
    }
}