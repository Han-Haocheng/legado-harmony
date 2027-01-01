package android.graphics.pdf

import android.graphics.Bitmap
import android.os.ParcelFileDescriptor

/** [case-glue] 边界替身：PdfRenderer（pageCount 走 ParcelFileDescriptor.pageCountByPath 注册表）。 */
class PdfRenderer(private val pfd: ParcelFileDescriptor) : java.io.Closeable {
    val pageCount: Int get() = ParcelFileDescriptor.pageCountByPath[pfd.path] ?: 0
    var closed: Boolean = false
    fun openPage(index: Int): Page {
        if (index < 0 || index >= pageCount) throw IllegalArgumentException("index=$index")
        return Page(index, this)
    }
    override fun close() { closed = true }

    class Page(val index: Int, private val renderer: PdfRenderer) : java.io.Closeable {
        val width: Int get() = 100
        val height: Int get() = 200
        fun render(bitmap: Bitmap, matrix: Any?, clip: Any?, renderMode: Int) {
            renderCalls.add(index.toString() + "|" + renderMode)
            bitmap.erasedColor = bitmap.erasedColor
        }
        override fun close() { }
        companion object {
            const val RENDER_MODE_FOR_DISPLAY: Int = 0
            val renderCalls = ArrayList<String>()
        }
    }
}
