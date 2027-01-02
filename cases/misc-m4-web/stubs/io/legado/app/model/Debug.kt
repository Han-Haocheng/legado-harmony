package io.legado.app.model

import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.RssSource
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.FlowCollector

/** 边界替身：Debug 的 Session/Event/EventKind + startDebug 两个重载（事件脚本由 harness 注入，同步 collect）。 */
object Debug {
    enum class EventKind {
        Message, SearchSource, InfoSource, TocSource, ContentSource, Error, Completed;

        val isSourcePayload: Boolean
            get() = this == SearchSource || this == InfoSource || this == TocSource || this == ContentSource

        val isTerminal: Boolean
            get() = this == Error || this == Completed
    }

    data class Event(val kind: EventKind, val message: String, val timestamp: Long = 0L, val elapsedMillis: Long = 0L)

    private class ScriptFlow(private val items: List<Event>) : Flow<Event> {
        override suspend fun collect(collector: FlowCollector<Event>) {
            for (e in items) collector.emit(e)
        }
    }

    class Session(val id: String, val sourceUrl: String, private val items: List<Event>) {
        val events: Flow<Event> = ScriptFlow(items)
        fun cancel() {
            cancellations.add(id)
        }
    }

    val cancellations: MutableList<String> = mutableListOf()
    val starts: MutableList<String> = mutableListOf()
    val bookScript: MutableMap<String, List<Event>> = LinkedHashMap()
    val rssScript: MutableMap<String, List<Event>> = LinkedHashMap()

    fun startDebug(scope: CoroutineScope, bookSource: BookSource, key: String): Session {
        val id = "book:" + bookSource.bookSourceUrl + "|" + key
        starts.add(id)
        return Session(id, bookSource.bookSourceUrl, bookScript[id] ?: emptyList())
    }

    fun startDebug(scope: CoroutineScope, rssSource: RssSource): Session {
        val id = "rss:" + rssSource.sourceUrl
        starts.add(id)
        return Session(id, rssSource.sourceUrl, rssScript[id] ?: emptyList())
    }

    fun startDebug(scope: CoroutineScope, rssSource: RssSource, key: String): Session {
        val id = "rss:" + rssSource.sourceUrl + "|" + key
        starts.add(id)
        return Session(id, rssSource.sourceUrl, rssScript[id] ?: emptyList())
    }

    fun reset() {
        cancellations.clear()
        starts.clear()
        bookScript.clear()
        rssScript.clear()
    }
}
