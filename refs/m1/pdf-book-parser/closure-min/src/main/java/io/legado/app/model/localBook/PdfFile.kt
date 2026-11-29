package io.legado.app.model.localBook

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.stub.pdf.PageSource
import kotlin.math.ceil

// 本文件由 cases/pdf-book-parser/prepare.mjs 生成，请勿手改。
// 上游 io/legado/app/model/localBook/PdfFile.kt 的 4 个行区间逐字节照抄（prepare 断言过块 sha256）；
// 类壳与 [case-glue] 为手写胶水，不计入转写面，见 cases/pdf-book-parser/README.md「转写面（重要）」。
class PdfFile(var book: Book, private val pdfRenderer: PageSource?) {
    companion object {
        private var pFile: PdfFile? = null

        /**
         * pdf分页尺寸
         */
        const val PAGE_SIZE = 10
    }

    private fun getContent(chapter: BookChapter): String? =
        if (pdfRenderer == null) {
            null
        } else {
            pdfRenderer?.let { renderer ->

                buildString {
                    val start = chapter.index * PAGE_SIZE
                    val end = ((chapter.index + 1) * PAGE_SIZE).coerceAtMost(renderer.pageCount)
                    (start until end).forEach {
                        append("<img src=").append('"').append(it).append('"').append(" >")
                            .append('\n')
                    }

                }

            }
        }

    private fun getChapterList(): ArrayList<BookChapter> {
        val chapterList = ArrayList<BookChapter>()

        pdfRenderer?.let { renderer ->
            if (renderer.pageCount > 0) {
                val chapterCount = ceil((renderer.pageCount.toDouble() / PAGE_SIZE)).toInt()
                (0 until chapterCount).forEach {
                    val chapter = BookChapter()
                    chapter.index = it
                    chapter.bookUrl = book.bookUrl
                    chapter.title = "分段_${it}"
                    chapter.url = "pdf_${it}"
                    chapterList.add(chapter)
                }
            }
        }
        return chapterList
    }

    private fun upBookInfo() {
        if (pdfRenderer == null) {
            pFile = null
            book.intro = "书籍导入异常"
        } else {
            upBookCover()
            if (book.name.isEmpty()) {
                book.name = book.originName.replace(".pdf", "")
            }
        }

    }

    // ---------- 以下为 [case-glue]：case 胶水，不是上游代码 ----------
    var coverCalls: Int = 0

    // [case-glue] 边界替身：上游 upBookCover()（PdfFile.kt:193-211）走 Bitmap / BitmapUtils / 封面渲染，不在转写面内。
    @Suppress("UNUSED_PARAMETER")
    private fun upBookCover(fastCheck: Boolean = false) {
        coverCalls += 1
    }

    // [case-glue] 导出入口：上游这几个方法都是 private，产品里由 public 重载调用；harness 需要直接触达。
    fun exportChapterList(): ArrayList<BookChapter> = getChapterList()

    fun exportContent(chapter: BookChapter): String? = getContent(chapter)

    fun exportUpBookInfo(): Int {
        upBookInfo()
        return coverCalls
    }
}
