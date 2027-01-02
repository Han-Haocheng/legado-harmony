package io.legado.app.utils

import android.content.Context
import android.net.Uri
import android.util.Size
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookSource
import java.io.File
import java.io.InputStream
import java.net.URL
import java.nio.file.Files
import java.security.MessageDigest
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.util.Locale

/** [case-glue] 边界替身：FileUtils 的路径/目录面（上游 utils/FileUtils.kt:53-65/101-122 逐字同实现）。 */
object FileUtils {
    fun createFolderIfNotExist(root: File, vararg subDirs: String): File {
        val filePath = getPath(root, *subDirs)
        return createFolderIfNotExist(filePath)
    }

    fun createFolderIfNotExist(filePath: String): File {
        val file = File(filePath)
        if (!file.exists()) file.mkdirs()
        return file
    }

    fun getPath(rootPath: String, vararg subDirFiles: String): String {
        val path = StringBuilder(rootPath)
        subDirFiles.forEach {
            if (it.isNotEmpty()) {
                if (!path.endsWith(File.separator)) path.append(File.separator)
                path.append(it)
            }
        }
        return path.toString()
    }

    fun getPath(root: File, vararg subDirFiles: String): String {
        val path = StringBuilder(root.absolutePath)
        subDirFiles.forEach {
            if (it.isNotEmpty()) path.append(File.separator).append(it)
        }
        return path.toString()
    }
}

/** [case-glue] 边界替身：File.getFile(vararg subDirFiles)（上游 utils/FileExtensions.kt:9-12）。 */
fun File.getFile(vararg subDirFiles: String): File = File(FileUtils.getPath(this, *subDirFiles))

/** [case-glue] 边界替身：String.isContentScheme / Uri.isContentScheme。 */
fun Uri.isContentScheme(): Boolean = scheme == "content"

/** [case-glue] 边界替身：DocumentFile/Uri path（BookHelp.getLocalUri 返回 Uri(path/scheme)）。 */
fun Uri.pathOrEmpty(): String = path ?: ""

/** [case-glue] 边界替身：Context.externalFiles（上游 utils/ContextExtensions.kt:398-399）。 */
val Context.externalFiles: File
    get() = this.getExternalFilesDir(null) ?: this.filesDir

/** [case-glue] 边界替身：Context.isWifiConnect（上游 utils/ContextExtensions.kt；harness 控制开关）。 */
var stubWifiConnect: Boolean = false
val Context.isWifiConnect: Boolean get() = stubWifiConnect

/** [case-glue] 边界替身：postEvent（上游 utils/EventBusExtensions.kt；记录事件）。 */
object EventLog {
    val events = ArrayList<String>()
}
fun postEvent(event: String, data: Any?) {
    EventLog.events.add(event + ":" + when (data) {
        is Pair<*, *> -> (data.first as? Book)?.bookUrl + "#" + (data.second as? io.legado.app.data.entities.BookChapter)?.index
        else -> data.toString()
    })
}

/** [case-glue] 边界替身：NetworkUtils.getAbsoluteURL(String?, String)（上游 utils/NetworkUtils.kt:166-195 逐字同实现）。 */
object NetworkUtils {
    fun getAbsoluteURL(baseURL: String?, relativePath: String): String {
        if (baseURL.isNullOrEmpty()) return relativePath.trim()
        var absoluteUrl: URL? = null
        try {
            absoluteUrl = URL(baseURL.substringBefore(","))
        } catch (_: Exception) {
        }
        return getAbsoluteURL(absoluteUrl, relativePath)
    }

    fun getAbsoluteURL(baseURL: URL?, relativePath: String): String {
        val relativePathTrim = relativePath.trim()
        if (baseURL == null) return relativePathTrim
        if (relativePathTrim.isAbsUrl()) return relativePathTrim
        if (relativePathTrim.isDataUrl()) return relativePathTrim
        if (relativePathTrim.startsWith("javascript")) return ""
        var relativeUrl = relativePathTrim
        try {
            val parseUrl = URL(baseURL, relativePath)
            relativeUrl = parseUrl.toString()
            return relativeUrl
        } catch (_: Exception) {
        }
        return relativeUrl
    }

    private fun String.isAbsUrl(): Boolean =
        startsWith("http://", true) || startsWith("https://", true)

    private fun String.isDataUrl(): Boolean = Regex("^data:.*?;base64,(.*)").matches(this)
}

/** [case-glue] 边界替身：MD5Utils（MessageDigest MD5 小写 hex；md5Encode16 = substring(8,24)）。 */
object MD5Utils {
    fun md5Encode(str: String?): String {
        val digest = MessageDigest.getInstance("MD5").digest((str ?: "").toByteArray(Charsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }
    fun md5Encode16(str: String): String = md5Encode(str).substring(8, 24)
}

/** [case-glue] 边界替身：StringUtils.wordCountFormat(Int)（上游 utils/StringUtils.kt:263-274）。 */
object StringUtils {
    private val formatter = DecimalFormat("#.#", DecimalFormatSymbols(Locale.ROOT))
    fun wordCountFormat(words: Int): String {
        var wordsS = ""
        if (words > 0) {
            if (words > 10000) {
                wordsS = formatter.format(words.toFloat() / 10000.0) + "万字"
            } else {
                wordsS = words.toString() + "字"
            }
        }
        return wordsS
    }
}

/** [case-glue] 边界替身：SvgUtils.getSize（只覆盖 width/height/viewBox 判据，与产品 BookHelp.svgSize 同口径）。 */
object SvgUtils {
    fun getSize(input: InputStream): Size? {
        val text = try {
            input.readBytes().toString(Charsets.UTF_8)
        } catch (_: Exception) {
            return null
        }
        val lower = text.lowercase()
        val start = lower.indexOf("<svg")
        if (start < 0) return null
        val end = text.indexOf('>', start)
        if (end < 0) return null
        val tag = text.substring(start, end + 1)
        var width = svgLength(parseSvgAttr(tag, "width"))
        var height = svgLength(parseSvgAttr(tag, "height"))
        val viewBox = parseSvgAttr(tag, "viewBox")
        if (viewBox != null) {
            val parts = viewBox.trim().split(Regex("[\\s,]+"))
            if (parts.size == 4) {
                val vbWidth = parts[2].toDoubleOrNull() ?: 0.0
                val vbHeight = parts[3].toDoubleOrNull() ?: 0.0
                if (width <= 0 && vbWidth > 0) width = vbWidth.toInt()
                if (height <= 0 && vbHeight > 0) height = vbHeight.toInt()
            }
        }
        return if (width > 0 && height > 0) Size(width, height) else null
    }

    private fun parseSvgAttr(tag: String, name: String): String? {
        val re = Regex("\\b" + name + "\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')")
        val m = re.find(tag) ?: return null
        return m.groupValues[1].ifEmpty { m.groupValues[2] }
    }

    private fun svgLength(value: String?): Int {
        if (value == null) return 0
        val m = Regex("^\\s*([0-9]+(?:\\.[0-9]+)?)").find(value) ?: return 0
        val n = m.groupValues[1].toDoubleOrNull() ?: return 0
        if (n <= 0) return 0
        return n.toInt()
    }
}

/** [case-glue] 边界替身：ImageUtils（skipDecode / decode 由 harness 夹具控制；runScriptWithContext 直通调用）。 */
object ImageUtils {
    var skipDecodeProvider: (BookSource?, Boolean) -> Boolean = { _, _ -> false }
    var decodeProvider: (String, ByteArray, Boolean, BookSource?, Book?) -> ByteArray? =
        { _, bytes, _, _, _ -> bytes }

    fun skipDecode(bookSource: BookSource?, isCover: Boolean): Boolean = skipDecodeProvider(bookSource, isCover)

    fun decode(src: String, bytes: ByteArray, isCover: Boolean, bookSource: BookSource?, book: Book): ByteArray? =
        decodeProvider(src, bytes, isCover, bookSource, book)
}
