package io.legado.app.data

import io.legado.app.data.entities.BookSource
import io.legado.app.data.entities.RssSource

object BookSourceDaoStub {
    val sources: MutableMap<String, BookSource> = LinkedHashMap()
    fun getBookSource(tag: String): BookSource? = sources[tag]
}

object RssSourceDaoStub {
    val sources: MutableMap<String, RssSource> = LinkedHashMap()
    fun getByKey(tag: String): RssSource? = sources[tag]
}

object appDb {
    val bookSourceDao: BookSourceDaoStub = BookSourceDaoStub
    val rssSourceDao: RssSourceDaoStub = RssSourceDaoStub
}
