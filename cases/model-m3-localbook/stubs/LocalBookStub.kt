package io.legado.app.model.localBook

import io.legado.app.data.entities.Book
import org.jsoup.nodes.Document
import org.jsoup.nodes.Element
import java.io.ByteArrayInputStream
import java.io.File
import java.io.FileNotFoundException
import java.io.InputStream
import java.security.MessageDigest

/** [case-glue] 边界替身：LocalBook 的 getBookInputStream / getCoverPath（上游 LocalBook.kt:92-121 / 233-243）。 */
object LocalBook {
    var coverDir: String = System.getProperty("java.io.tmpdir") + "/m3-localbook-covers"
    val streams = HashMap<String, InputStream?>()
    val readErrors = HashSet<String>()

    fun getBookInputStream(book: Book): InputStream {
        if (readErrors.contains(book.bookUrl)) throw FileNotFoundException(book.bookUrl + " 文件不存在")
        return streams[book.bookUrl] ?: ByteArrayInputStream(ByteArray(0))
    }

    fun getCoverPath(book: Book): String {
        val dir = File(coverDir)
        dir.mkdirs()
        return File(dir, md5Hex16(book.bookUrl) + ".jpg").absolutePath
    }

    fun md5Hex16(text: String): String {
        val digest = MessageDigest.getInstance("MD5").digest(text.toByteArray(Charsets.UTF_8))
        val hex = digest.joinToString("") { "%02x".format(it) }
        return hex.substring(8, 24)
    }
}

/** [case-glue] 边界替身：LocalBookSemanticHtml（plainText / sanitizeImage 与产品 .ets 同口径；inlineCss 空实现=presentation 缺口）。 */
object LocalBookSemanticHtml {
    private val allowedImgAttrs = setOf("src", "alt", "width", "height", "class", "style")

    fun plainText(html: String, decodeEntities: Boolean = true): String {
        var text = html.replace(Regex("<[^>]+>"), "")
        text = text.replace(Regex("\\s+"), " ").trim()
        if (decodeEntities) text = text.replace("&lt;", "<").replace("&gt;", ">")
            .replace("&amp;", "&").replace("&quot;", "\"").replace("&#39;", "'")
        return text
    }

    fun sanitizeImage(img: Element, preserveAppearance: Boolean) {
        if (!preserveAppearance) {
            if (img.attrs.size > 1) {
                val src = img.attr("src")
                img.attrs.clear()
                img.attrs["src"] = src
            }
            return
        }
        val kept = allowedImgAttrs.associateWith { img.attr(it) }.filterValues { it.isNotEmpty() }
        val src = img.attr("src")
        img.attrs.clear()
        if (src.isNotEmpty()) img.attrs["src"] = src
        kept.forEach { (k, v) -> if (k != "src") img.attrs[k] = v }
    }

    fun inlineDocumentCssSemantics(document: Document, maxRules: Int = 2000, loadStylesheet: (String) -> String? = { null }) {
        // presentation 缺口：本案不覆盖 CSS 内联（上游 442 行文件未移植的方法）
    }
}

/** [case-glue] 边界替身：EpubFile.getImage（ImageProvider 的 EPUB 分支；既有 EpubFile.ets 是目录算法切片）。 */
object EpubFile {
    val images = HashMap<String, ByteArray>()
    fun getImage(book: Book, src: String): InputStream? =
        images[book.bookUrl + "|" + src]?.let { ByteArrayInputStream(it) }
}
