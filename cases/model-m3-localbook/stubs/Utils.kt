package io.legado.app.utils

import android.graphics.Bitmap
import android.net.Uri
import android.util.Size
import io.legado.app.constant.AppLog
import java.io.ByteArrayInputStream
import java.io.File
import java.io.InputStream

/** [case-glue] 上游 FileUtils.createFileIfNotExist / writeBytes 的真实落盘替身（写 /tmp 夹具目录）。 */
object FileUtils {
    val failWrites = HashSet<String>()
    val writeCalls = ArrayList<String>()

    fun createFileIfNotExist(filePath: String): File {
        val f = File(filePath)
        f.parentFile?.mkdirs()
        f.createNewFile()
        return f
    }

    fun writeBytes(filepath: String, data: ByteArray): Boolean {
        writeCalls.add(filepath)
        if (failWrites.contains(filepath)) return false
        val f = File(filepath)
        f.parentFile?.mkdirs()
        f.writeBytes(data)
        return true
    }
}

/** [case-glue] 边界替身：BitmapUtils.toInputStream 返回确定性字节（"PAGE|<w>x<h>|<erasedColor>"）。 */
object BitmapUtils {
    val decodeResults = HashMap<String, Bitmap?>()
    val decodeCalls = ArrayList<String>()

    fun toInputStream(bitmap: Bitmap): InputStream {
        val html = "PAGE|" + bitmap.width + "x" + bitmap.height + "|" + bitmap.erasedColor
        return ByteArrayInputStream(html.toByteArray())
    }

    fun decodeBitmap(path: String, width: Int, height: Int?): Bitmap? {
        decodeCalls.add(path + "|" + width + "|" + (height ?: -1))
        return decodeResults[path]
    }
}

/** [case-glue] 边界替身：SvgUtils.getSize / createBitmap 走注册表。 */
object SvgUtils {
    val sizes = HashMap<String, Size?>()
    val bitmaps = HashMap<String, Bitmap?>()
    val createCalls = ArrayList<String>()

    fun getSize(path: String): Size? = sizes[path]

    fun createBitmap(path: String, width: Int, height: Int?): Bitmap? {
        createCalls.add(path + "|" + width + "|" + (height ?: -1))
        return bitmaps[path]
    }
}

/** [case-glue] 边界替身：DebugLog（UmdFile 构造日志）。 */
object DebugLog {
    fun d(tag: String, msg: String) { }
}

/** [case-glue] 边界替身：SystemUtils.screenWidthPx（上游 resources.displayMetrics.widthPixels）。 */
object SystemUtils {
    var screenWidthPx: Int = 300
}

/** [case-glue] 边界替身：HtmlFormatter.format（MobiFile upBookInfo 简介；两侧同口径=原样返回）。 */
object HtmlFormatter {
    fun format(html: String?): String = html ?: ""
}

/** [case-glue] 上游 Throwable.printOnDebug()：只在 debug 日志里记一行。 */
fun Throwable.printOnDebug() {
    AppLog.put("debug:" + this.javaClass.simpleName + ":" + this.message)
}

/** [case-glue] 上游 StringExtensions/ UriExtensions 的 isContentScheme。 */
fun Uri.isContentScheme(): Boolean = this.scheme == "content"
fun String?.isContentScheme(): Boolean = this?.startsWith("content://") == true

/** [case-glue] 上游 toDiagnose toastOnUi(message: Int)：记一次 toast。 */
object ToastLog {
    val toasts = ArrayList<Int>()
}
fun android.content.Context.toastOnUi(message: Int, duration: Int = 0) {
    ToastLog.toasts.add(message)
}
