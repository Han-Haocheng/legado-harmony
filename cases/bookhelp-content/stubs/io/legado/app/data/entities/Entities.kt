package io.legado.app.data.entities

import io.legado.app.constant.BookType
import io.legado.app.utils.MD5Utils
import java.nio.charset.Charset

/** [case-glue] 边界替身：Book（上游 Book.kt；只保留 BookHelp 内容/图片缓存批用到的字段与两个目录名方法）。 */
class Book(
    var bookUrl: String = "",
    var name: String = "",
    var author: String = "",
    var origin: String = BookType.localTag,
    var originName: String = "",
    var type: Int = BookType.text,
    var charset: String? = null,
) {
    private var folderName: String? = null

    fun getFolderName(): String {
        folderName?.let { return it }
        folderName = getFolderNameNoCache()
        return folderName!!
    }

    fun getFolderNameNoCache(): String {
        return name.replace(Regex("[\\\\/:*?\"<>|.]"), "").let {
            it.substring(0, minOf(9, it.length)) + MD5Utils.md5Encode16(bookUrl)
        }
    }

    fun fileCharset(): Charset = if (charset.isNullOrEmpty()) Charsets.UTF_8 else Charset.forName(charset)
}

/** [case-glue] 边界替身：BookChapter（上游 BookChapter.kt:46-171；getFileName 逐字同实现）。 */
class BookChapter(
    var url: String = "",
    var title: String = "",
    var isVolume: Boolean = false,
    var baseUrl: String = "",
    var bookUrl: String = "",
    var index: Int = 0,
    var wordCount: String? = null,
    var start: Long? = null,
    var end: Long? = null,
) {
    private var titleMD5: String? = null

    fun getFileName(suffix: String = "nb"): String {
        if (titleMD5 == null) titleMD5 = MD5Utils.md5Encode16(title)
        return String.format("%05d-%s.%s", index, titleMD5, suffix)
    }
}

class BookSource(
    var bookSourceUrl: String = "",
    var bookSourceName: String = "",
    var jsLib: String? = null,
)
