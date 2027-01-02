package io.legado.app.help.book

import io.legado.app.data.AppDatabase
import io.legado.app.data.AppDbHolder
import io.legado.app.data.BookChapterDao
import io.legado.app.data.BookDao
import io.legado.app.data.BookSourceDao
import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookSource
import io.legado.app.data.repository.BookRepository
import io.legado.app.data.repository.VideoContentRepository
import kotlinx.coroutines.LaunchQueue
import org.koin.core.context.GlobalContext

/**
 * 闭包内 harness：驱动 VideoBookPreloader（object 单例）跑确定性场景。
 * 依赖替身：appDb DAO / VideoContentRepository / BookRepository / Koin GlobalContext；
 * kotlinx.coroutines 的 launch 替身入队由 LaunchQueue.drain() 同步执行（与上游后台协程一一投影）。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()
    private val log = mutableListOf<String>()

    private fun rec(scenario: String, s: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(s)
    }

    private fun esc(s: String): String {
        val b = StringBuilder()
        for (c in s) {
            when (c) {
                '"' -> b.append("\\\"")
                '\\' -> b.append("\\\\")
                '\n' -> b.append("\\n")
                else -> if (c.code < 0x20) b.append("\\u%04x".format(c.code)) else b.append(c)
            }
        }
        return b.toString()
    }

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            rows.forEachIndexed { i, row ->
                if (i > 0) sb.append(',')
                sb.append("{\"text\":\"").append(esc(row)).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    private class FakeBookDao : BookDao {
        var books: Map<String, Book> = emptyMap()
        var throwsOnGet: Boolean = false
        var getCalls: Int = 0
        override suspend fun getBook(bookUrl: String): Book? {
            getCalls++
            log.add("getBook")
            if (throwsOnGet) throw IllegalStateException("getBook fail")
            return books[bookUrl]
        }
    }

    private class FakeChapterDao : BookChapterDao {
        var chapters: Map<String, List<BookChapter>> = emptyMap()
        var getCalls: Int = 0
        override suspend fun getChapterList(bookUrl: String): List<BookChapter> {
            getCalls++
            log.add("getChapterList")
            return chapters[bookUrl] ?: emptyList()
        }
    }

    private class FakeSourceDao : BookSourceDao {
        var sources: Map<String, BookSource> = emptyMap()
        var getCalls: Int = 0
        override suspend fun getBookSource(key: String): BookSource? {
            getCalls++
            log.add("getBookSource")
            return sources[key]
        }
    }

    private class FakeVideoRepo : VideoContentRepository() {
        var loadInfoCalls: Int = 0
        var loadChaptersCalls: Int = 0
        var infoHook: (BookSource, Book) -> Unit = { _, _ -> }
        var chapterResults: () -> List<BookChapter> = { emptyList() }
        var chaptersThrows: Boolean = false
        override suspend fun loadBookInfo(source: BookSource, book: Book) {
            loadInfoCalls++
            log.add("loadBookInfo")
            infoHook(source, book)
        }
        override suspend fun loadChapters(source: BookSource, book: Book): List<BookChapter> {
            loadChaptersCalls++
            log.add("loadChapters")
            if (chaptersThrows) throw IllegalStateException("loadChapters fail")
            return chapterResults()
        }
    }

    private class FakeBookRepo : BookRepository() {
        var replaceCalls: Int = 0
        var lastOldBookUrl: String = "<none>"
        var lastChapterCount: Int = -1
        var lastIndices: List<Int> = emptyList()
        var lastBookUrl: String = "<none>"
        override suspend fun replaceChaptersAndUpdateBook(book: Book, chapters: List<BookChapter>, oldBookUrl: String) {
            replaceCalls++
            lastOldBookUrl = oldBookUrl
            lastBookUrl = book.bookUrl
            lastChapterCount = chapters.size
            lastIndices = chapters.map { it.index }
            log.add("replaceChaptersAndUpdateBook")
        }
    }

    private fun videoBook(bookUrl: String, tocUrl: String, origin: String): Book {
        val b = Book()
        b.bookUrl = bookUrl
        b.tocUrl = tocUrl
        b.origin = origin
        b.type = 4
        return b
    }

    private fun chapter(title: String, index: Int = 0): BookChapter {
        val c = BookChapter()
        c.title = title
        c.index = index
        return c
    }

    @JvmStatic
    fun main(args: Array<String>) {
        val bookDao = FakeBookDao()
        val chapterDao = FakeChapterDao()
        val sourceDao = FakeSourceDao()
        val db = AppDatabase()
        db.bookDao = bookDao
        db.bookChapterDao = chapterDao
        db.bookSourceDao = sourceDao
        AppDbHolder.current = db
        val videoRepo = FakeVideoRepo()
        val bookRepo = FakeBookRepo()
        GlobalContext.get().register(VideoContentRepository::class.java, videoRepo)
        GlobalContext.get().register(BookRepository::class.java, bookRepo)
        val source = BookSource().also { it.bookSourceUrl = "s1" }

        fun reset() {
            log.clear()
            bookDao.getCalls = 0
            bookDao.throwsOnGet = false
            chapterDao.getCalls = 0
            sourceDao.getCalls = 0
            videoRepo.loadInfoCalls = 0
            videoRepo.loadChaptersCalls = 0
            videoRepo.infoHook = { _, _ -> }
            videoRepo.chapterResults = { emptyList() }
            videoRepo.chaptersThrows = false
            bookRepo.replaceCalls = 0
            bookRepo.lastOldBookUrl = "<none>"
            bookRepo.lastChapterCount = -1
            bookRepo.lastIndices = emptyList()
            bookRepo.lastBookUrl = "<none>"
            val left = LaunchQueue.size()
            if (left > 1) LaunchQueue.drain()
            if (left == 1) LaunchQueue.drain()
        }

        // s1 非视频书直接返回
        reset()
        bookDao.books = mapOf("t1" to Book().also { it.bookUrl = "t1"; it.type = 8; it.origin = "s1" })
        chapterDao.chapters = mapOf("t1" to listOf(chapter("existing")))
        sourceDao.sources = mapOf("s1" to source)
        VideoBookPreloader.preload("t1")
        LaunchQueue.drain()
        rec("s1_not_video", "calls=" + log.joinToString(","))
        rec("s1_not_video", "replace=" + bookRepo.replaceCalls)

        // s2 书不存在
        reset()
        bookDao.books = emptyMap()
        VideoBookPreloader.preload("none")
        LaunchQueue.drain()
        rec("s2_book_missing", "calls=" + log.joinToString(","))
        rec("s2_book_missing", "replace=" + bookRepo.replaceCalls)

        // s3 已有目录不重复拉取
        reset()
        bookDao.books = mapOf("v3" to videoBook("v3", "", "s1"))
        chapterDao.chapters = mapOf("v3" to listOf(chapter("existing")))
        sourceDao.sources = mapOf("s1" to source)
        VideoBookPreloader.preload("v3")
        LaunchQueue.drain()
        rec("s3_existing_chapters", "calls=" + log.joinToString(","))
        rec("s3_existing_chapters", "replace=" + bookRepo.replaceCalls)

        // s4 书源不存在
        reset()
        bookDao.books = mapOf("v4" to videoBook("v4", "", "missing-src"))
        sourceDao.sources = emptyMap()
        VideoBookPreloader.preload("v4")
        LaunchQueue.drain()
        rec("s4_source_missing", "calls=" + log.joinToString(","))
        rec("s4_source_missing", "replace=" + bookRepo.replaceCalls)

        // s5 tocUrl 为空：先 loadBookInfo 再 loadChapters；index 逐项改写；oldBookUrl 取 loadBookInfo 之前
        reset()
        val v5 = videoBook("v5", "", "s1")
        bookDao.books = mapOf("v5" to v5)
        sourceDao.sources = mapOf("s1" to source)
        videoRepo.infoHook = { _, _ -> }
        videoRepo.chapterResults = { listOf(chapter("c1", 9), chapter("c2", 9), chapter("c3", 9)) }
        VideoBookPreloader.preload("v5")
        LaunchQueue.drain()
        rec("s5_preload_flow", "calls=" + log.joinToString(","))
        rec("s5_preload_flow", "info=" + videoRepo.loadInfoCalls + "|chapters=" + videoRepo.loadChaptersCalls)
        rec("s5_preload_flow", "replace=" + bookRepo.replaceCalls + "|old=" + bookRepo.lastOldBookUrl + "|book=" + bookRepo.lastBookUrl)
        rec("s5_preload_flow", "indices=" + bookRepo.lastIndices.joinToString(","))

        // s6 tocUrl 已存在：跳过 loadBookInfo
        reset()
        bookDao.books = mapOf("v6" to videoBook("v6", "https://toc", "s1"))
        sourceDao.sources = mapOf("s1" to source)
        videoRepo.chapterResults = { listOf(chapter("c1"), chapter("c2")) }
        VideoBookPreloader.preload("v6")
        LaunchQueue.drain()
        rec("s6_toc_present", "calls=" + log.joinToString(","))
        rec("s6_toc_present", "info=" + videoRepo.loadInfoCalls + "|chapters=" + videoRepo.loadChaptersCalls)
        rec("s6_toc_present", "indices=" + bookRepo.lastIndices.joinToString(","))

        // s7 loadChapters 返回空：不落库
        reset()
        bookDao.books = mapOf("v7" to videoBook("v7", "https://toc", "s1"))
        sourceDao.sources = mapOf("s1" to source)
        videoRepo.chapterResults = { emptyList() }
        VideoBookPreloader.preload("v7")
        LaunchQueue.drain()
        rec("s7_empty_chapters", "calls=" + log.joinToString(","))
        rec("s7_empty_chapters", "replace=" + bookRepo.replaceCalls)

        // s8 幂等：同一本书预取完成前重复调用只跑一次；完成后可再次预取
        reset()
        bookDao.books = mapOf("v8" to videoBook("v8", "https://toc", "s1"))
        sourceDao.sources = mapOf("s1" to source)
        videoRepo.chapterResults = { listOf(chapter("c1")) }
        VideoBookPreloader.preload("v8")
        VideoBookPreloader.preload("v8")
        LaunchQueue.drain()
        rec("s8_dedup", "getBookCalls=" + bookDao.getCalls)
        rec("s8_dedup", "replaceAfterDup=" + bookRepo.replaceCalls)
        VideoBookPreloader.preload("v8")
        LaunchQueue.drain()
        rec("s8_dedup", "getBookAfterSecond=" + bookDao.getCalls + "|replaceAfterSecond=" + bookRepo.replaceCalls)

        // s9 getBook 抛错：吞掉、不落库、runningKeys 清掉后可重试
        reset()
        bookDao.books = mapOf("v9" to videoBook("v9", "https://toc", "s1"))
        bookDao.throwsOnGet = true
        var escaped = ""
        try {
            VideoBookPreloader.preload("v9")
            LaunchQueue.drain()
        } catch (e: Throwable) {
            escaped = e.message ?: e.javaClass.simpleName
        }
        rec("s9_failure_swallowed", "escaped=" + escaped)
        rec("s9_failure_swallowed", "getBookCalls=" + bookDao.getCalls + "|replace=" + bookRepo.replaceCalls)
        bookDao.throwsOnGet = false
        sourceDao.sources = mapOf("s1" to source)
        videoRepo.chapterResults = { listOf(chapter("c1")) }
        VideoBookPreloader.preload("v9")
        LaunchQueue.drain()
        rec("s9_failure_swallowed", "retryGetBookCalls=" + bookDao.getCalls + "|retryReplace=" + bookRepo.replaceCalls)

        // s10 loadChapters 抛错：吞掉、不落库、可重试
        reset()
        bookDao.books = mapOf("v10" to videoBook("v10", "https://toc", "s1"))
        sourceDao.sources = mapOf("s1" to source)
        videoRepo.chaptersThrows = true
        try {
            VideoBookPreloader.preload("v10")
            LaunchQueue.drain()
        } catch (e: Throwable) {
            escaped = e.message ?: e.javaClass.simpleName
        }
        rec("s10_load_failure", "escaped=" + escaped)
        rec("s10_load_failure", "calls=" + log.joinToString(","))
        rec("s10_load_failure", "replace=" + bookRepo.replaceCalls)
        videoRepo.chaptersThrows = false
        videoRepo.chapterResults = { listOf(chapter("c1")) }
        VideoBookPreloader.preload("v10")
        LaunchQueue.drain()
        rec("s10_load_failure", "retryReplace=" + bookRepo.replaceCalls)

        // s11 loadBookInfo 改写 bookUrl：oldBookUrl 仍是改写前值；replace 携带改写后 book.bookUrl
        reset()
        val v11 = videoBook("oldUrl", "", "s1")
        bookDao.books = mapOf("oldUrl" to v11)
        sourceDao.sources = mapOf("s1" to source)
        videoRepo.infoHook = { _, book -> book.bookUrl = "newUrl"; book.tocUrl = "https://newtoc" }
        videoRepo.chapterResults = { listOf(chapter("c1")) }
        VideoBookPreloader.preload("oldUrl")
        LaunchQueue.drain()
        rec("s11_old_book_url", "old=" + bookRepo.lastOldBookUrl + "|book=" + bookRepo.lastBookUrl)

        println(render())
    }
}
