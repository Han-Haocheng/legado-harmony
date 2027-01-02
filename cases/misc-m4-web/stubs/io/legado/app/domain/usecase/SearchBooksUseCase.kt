package io.legado.app.domain.usecase

import io.legado.app.data.entities.SearchBook
import io.legado.app.domain.model.BookSearchScope
import io.legado.app.domain.model.MatchMode
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf

/** 边界替身：SearchBooksUseCase 的请求/事件模型与可编排 execute（上游真身 398 行走真实书源搜索，不属本卡闭包）。 */
class BookSearchRequest(
    val keyword: String,
    val page: Int,
    val scope: BookSearchScope,
    val matchMode: MatchMode,
    val concurrency: Int,
    val types: Set<Int>? = null,
)

class BookSearchControl {
    fun pause() {}
    fun resume() {
        totalResumes++
    }

    companion object {
        var totalResumes: Int = 0
    }
}

sealed class SearchRunEvent {
    data object Started : SearchRunEvent()
    data class Progress(
        val upsertBooks: List<SearchBook>,
        val removedBookUrls: List<String>,
        val resultCount: Int,
        val processedSources: Int,
        val totalSources: Int,
    ) : SearchRunEvent()
    data class Finished(val isEmpty: Boolean, val hasMore: Boolean) : SearchRunEvent()
}

class SearchBooksUseCase {
    var script: ((BookSearchRequest) -> List<SearchRunEvent>)? = null
    var throwMessage: String? = null
    val requests: MutableList<String> = mutableListOf()

    fun execute(request: BookSearchRequest, control: BookSearchControl): Flow<SearchRunEvent> {
        requests.add("execute:key=" + request.keyword + ",page=" + request.page + ",scope=" + request.scope.raw
            + ",matchMode=" + request.matchMode.value + ",concurrency=" + request.concurrency)
        val message = throwMessage
        if (message != null) throw RuntimeException(message)
        val events = script?.invoke(request) ?: emptyList()
        return flowOf(*events.toTypedArray())
    }
}
