package io.legado.app.model

import android.graphics.Bitmap
import android.util.Size

/** [case-glue] 边界替身：ParagraphBubbleRenderer（M-5 未落；ImageProvider 的 4 个静态调用）。 */
object ParagraphBubbleRenderer {
    val bubbleSrcs = HashSet<String>()
    val sizeBySrc = HashMap<String, Size>()
    val rendered = ArrayList<String>()
    var renderFail: Boolean = false
    fun isBubbleSrc(src: String): Boolean = bubbleSrcs.contains(src)
    fun getSize(src: String): Size = sizeBySrc[src] ?: Size(0, 0)
    fun cacheKey(src: String, width: Int, height: Int?): String = src + "#" + width + "x" + (height ?: 0)
    fun render(src: String, width: Int, height: Int?): Bitmap {
        rendered.add(src + "|" + width + "|" + (height ?: -1))
        if (renderFail) throw RuntimeException("bubble render failed")
        return Bitmap(7, 9)
    }
}
