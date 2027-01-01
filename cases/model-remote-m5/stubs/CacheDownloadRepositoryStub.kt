package io.legado.app.model.cache

import io.legado.app.data.entities.Book
import io.legado.app.data.entities.BookChapter
import io.legado.app.data.entities.BookSource
import io.legado.app.help.coroutine.Coroutine
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.sync.Semaphore
import kotlin.coroutines.CoroutineContext

/** 测试用计划：成功值 / 失败异常 / 挂起（由 harness 手动 complete/fail） */
sealed class FakePlan<out T> {
    data class Success<T>(val value: T) : FakePlan<T>()
    data class Failure<T>(val error: Throwable) : FakePlan<T>()
    object Pending : FakePlan<Nothing>()
}

object FakeRepoState {
    val chapters: MutableMap<String, BookChapter> = mutableMapOf()
    val hasImage: MutableSet<String> = mutableSetOf()
    val hasContent: MutableSet<String> = mutableSetOf()
    val calls: MutableList<String> = mutableListOf()
    val cacheContentPlans: MutableMap<Int, ArrayDeque<FakePlan<String>>> = mutableMapOf()
    val imageTaskPlans: MutableMap<Int, ArrayDeque<FakePlan<Unit>>> = mutableMapOf()
    val imageAwaitPlans: MutableMap<Int, ArrayDeque<FakePlan<Unit>>> = mutableMapOf()
    val downloadTaskPlans: MutableMap<Int, ArrayDeque<FakePlan<String>>> = mutableMapOf()
    val downloadAwaitPlans: MutableMap<Int, ArrayDeque<FakePlan<String>>> = mutableMapOf()
    val pendingImageTasks: MutableMap<Int, Coroutine<Unit>> = mutableMapOf()
    val pendingContentTasks: MutableMap<Int, Coroutine<String>> = mutableMapOf()
    val pendingDownloadTasks: MutableMap<Int, Coroutine<String>> = mutableMapOf()

    fun key(bookUrl: String, index: Int): String = bookUrl + "#" + index

    fun reset() {
        chapters.clear(); hasImage.clear(); hasContent.clear(); calls.clear()
        cacheContentPlans.clear(); imageTaskPlans.clear(); imageAwaitPlans.clear()
        downloadTaskPlans.clear(); downloadAwaitPlans.clear()
        pendingImageTasks.clear(); pendingContentTasks.clear(); pendingDownloadTasks.clear()
    }

    fun <T> enqueue(map: MutableMap<Int, ArrayDeque<FakePlan<T>>>, index: Int, plan: FakePlan<T>) {
        map.getOrPut(index) { ArrayDeque() }.addLast(plan)
    }

    fun <T> pop(map: MutableMap<Int, ArrayDeque<FakePlan<T>>>, index: Int, default: FakePlan<T>): FakePlan<T> {
        val queue = map[index]
        if (queue == null || queue.isEmpty()) return default
        return queue.removeFirst()
    }
}

class CacheDownloadRepository {
    fun getChapter(bookUrl: String, index: Int): BookChapter? {
        FakeRepoState.calls.add("getChapter:" + index)
        return FakeRepoState.chapters[FakeRepoState.key(bookUrl, index)]
    }

    fun hasImageContent(book: Book, chapter: BookChapter, explicitDownload: Boolean = false): Boolean {
        FakeRepoState.calls.add("hasImageContent:" + chapter.index + ":" + explicitDownload)
        return FakeRepoState.hasImage.contains(FakeRepoState.key(book.bookUrl, chapter.index))
    }

    fun hasContent(book: Book, chapter: BookChapter): Boolean {
        FakeRepoState.calls.add("hasContent:" + chapter.index)
        return FakeRepoState.hasContent.contains(FakeRepoState.key(book.bookUrl, chapter.index))
    }

    fun saveCachedImagesTask(
        scope: CoroutineScope,
        context: CoroutineContext,
        bookSource: BookSource,
        book: Book,
        chapter: BookChapter,
        start: CoroutineStart = CoroutineStart.LAZY,
        onProgress: (suspend (Int, Int) -> Unit)? = null,
        explicitDownload: Boolean = false,
    ): Coroutine<Unit> {
        FakeRepoState.calls.add("saveCachedImagesTask:" + chapter.index + ":" + explicitDownload)
        val plan = FakeRepoState.pop(FakeRepoState.imageTaskPlans, chapter.index, FakePlan.Success(Unit))
        return when (plan) {
            is FakePlan.Success -> Coroutine<Unit>({ Unit })
            is FakePlan.Failure -> Coroutine<Unit>({ throw plan.error })
            is FakePlan.Pending -> {
                val task = Coroutine<Unit>(null)
                FakeRepoState.pendingImageTasks[chapter.index] = task
                task
            }
        }
    }

    suspend fun saveCachedImagesAwait(
        bookSource: BookSource,
        book: Book,
        chapter: BookChapter,
        onProgress: (suspend (Int, Int) -> Unit)? = null,
        explicitDownload: Boolean = false,
    ) {
        FakeRepoState.calls.add("saveCachedImagesAwait:" + chapter.index + ":" + explicitDownload)
        val plan = FakeRepoState.pop(FakeRepoState.imageAwaitPlans, chapter.index, FakePlan.Success(Unit))
        when (plan) {
            is FakePlan.Success -> Unit
            is FakePlan.Failure -> throw plan.error
            is FakePlan.Pending -> Unit
        }
    }

    fun downloadContentTask(
        scope: CoroutineScope,
        bookSource: BookSource,
        book: Book,
        chapter: BookChapter,
        context: CoroutineContext,
        start: CoroutineStart = CoroutineStart.LAZY,
        executeContext: CoroutineContext = context,
        semaphore: Semaphore? = null,
    ): Coroutine<String> {
        FakeRepoState.calls.add("downloadContentTask:" + chapter.index + ":" + (semaphore != null))
        val plan = FakeRepoState.pop(FakeRepoState.downloadTaskPlans, chapter.index, FakePlan.Success(""))
        return when (plan) {
            is FakePlan.Success -> Coroutine<String>({ plan.value })
            is FakePlan.Failure -> Coroutine<String>({ throw plan.error })
            is FakePlan.Pending -> {
                val task = Coroutine<String>(null)
                FakeRepoState.pendingDownloadTasks[chapter.index] = task
                task
            }
        }
    }

    fun cacheContentTask(
        scope: CoroutineScope,
        bookSource: BookSource,
        book: Book,
        chapter: BookChapter,
        context: CoroutineContext,
        start: CoroutineStart = CoroutineStart.LAZY,
        executeContext: CoroutineContext = context,
    ): Coroutine<String> {
        FakeRepoState.calls.add("cacheContentTask:" + chapter.index)
        val plan = FakeRepoState.pop(FakeRepoState.cacheContentPlans, chapter.index, FakePlan.Success(""))
        return when (plan) {
            is FakePlan.Success -> Coroutine<String>({ plan.value })
            is FakePlan.Failure -> Coroutine<String>({ throw plan.error })
            is FakePlan.Pending -> {
                val task = Coroutine<String>(null)
                FakeRepoState.pendingContentTasks[chapter.index] = task
                task
            }
        }
    }

    suspend fun downloadContentAwait(
        bookSource: BookSource,
        book: Book,
        chapter: BookChapter,
    ): String {
        FakeRepoState.calls.add("downloadContentAwait:" + chapter.index)
        val plan = FakeRepoState.pop(FakeRepoState.downloadAwaitPlans, chapter.index, FakePlan.Success(""))
        return when (plan) {
            is FakePlan.Success -> plan.value
            is FakePlan.Failure -> throw plan.error
            is FakePlan.Pending -> ""
        }
    }
}
