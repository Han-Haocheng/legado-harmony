package io.legado.app.model.localBook

import io.legado.app.data.entities.Book
import io.legado.app.utils.isXml
import me.ag2s.epublib.domain.EpubBook
import org.jsoup.Jsoup

// 本文件由 cases/epub-book-info/prepare.mjs 生成，请勿手改。
// 上游 io/legado/app/model/localBook/EpubFile.kt 的 upBookInfo（266-292，27 行）逐字节照抄：
// prepare 断言过整文件 sha256、行数与块 sha256；类壳与 [case-glue] 为手写胶水，不计入转写面，
// 逐条见 cases/epub-book-info/README.md「转写面（重要）」。
class EpubFile(var book: Book) {
    companion object {
        // [case-glue] 上游 private var eFile: EpubFile? = null（:34）；upBookInfo 的 null 分支会把它置 null（:268）。
        var eFile: EpubFile? = null
    }

    // [case-glue] 上游 private var epubBook: EpubBook? 的 getter（:88-94）要读 ParcelFileDescriptor +
    // AndroidZipFile + EpubReader，属 EPUB 打开链路，不在本切片转写面内；这里开放可写，
    // 由 harness 注入「解析成功」与 null（解析失败）两种输入。
    var epubBook: EpubBook? = null

    // [case-glue] 上游 upBookCover(fastCheck)（:242-264）走 BitmapFactory / FileOutputStream / AppLog，
    // 属前端面（封面写文件），不在转写面内；只记调用次数，用来证明非 null 分支确实调了取封面。
    var coverCalls: Int = 0

    @Suppress("UNUSED_PARAMETER")
    private fun upBookCover(fastCheck: Boolean = false) {
        coverCalls += 1
    }

    private fun upBookInfo() {
        if (epubBook == null) {
            eFile = null
            book.intro = "书籍导入异常"
        } else {
            upBookCover()
            val metadata = epubBook!!.metadata
            book.name = metadata.firstTitle
            if (book.name.isEmpty()) {
                book.name = book.originName.replace(".epub", "")
            }

            if (metadata.authors.isNotEmpty()) {
                val author =
                    metadata.authors[0].toString().replace("^, |, $".toRegex(), "")
                book.author = author
            }
            if (metadata.descriptions.isNotEmpty()) {
                val desc = metadata.descriptions[0]
                book.intro = if (desc.isXml()) {
                    Jsoup.parse(metadata.descriptions[0]).text()
                } else {
                    desc
                }
            }
        }
    }

    // [case-glue] 上游 upBookInfo() 是 private（:266），产品里由 companion 的 public 重载（:73）调用；
    // harness 在别的包，需要这个导出入口。
    fun exportUpBookInfo(): Int {
        upBookInfo()
        return coverCalls
    }
}
