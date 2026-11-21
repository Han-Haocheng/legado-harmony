package io.legado.app.data.entities

/**
 * 上游 data/entities/RssReadRecord.kt 逐行（去 Room 注解）。
 */
data class RssReadRecord(
    val record: String,
    val title: String? = null,
    val readTime: Long? = null,
    val read: Boolean = true,
    val origin: String = "",
    var sort: String = "",
    var image: String? = null,
    var type: Int = 0,
    var durPos: Int = 0,
    var pubDate: String? = null
) {
    fun toRssArticle(): RssArticle {
        return RssArticle(
            title = title ?: "",
            origin = origin,
            link = record,
            sort = sort,
            image = image,
            type = type,
            durPos = durPos,
            pubDate = pubDate
        )
    }

    fun toStar(): RssStar {
        return RssStar(
            title = title ?: "",
            origin = origin,
            link = record,
            sort = sort,
            image = image,
            type = type,
            durPos = durPos,
            pubDate = pubDate
        )
    }
}
