package io.legado.app.data.entities.rule

import com.google.gson.JsonDeserializer
import io.legado.app.utils.INITIAL_GSON

/** 边界替身：GsonExtensions 注册的 6 个规则实体 jsonDeserializer（字段列表按上游精简）。 */
data class ContentRule(
    var content: String? = null,
    var imageDecode: String? = null,
) {
    companion object {
        val jsonDeserializer = JsonDeserializer<ContentRule?> { json, _, _ ->
            when {
                json.isJsonObject -> INITIAL_GSON.fromJson(json, ContentRule::class.java)
                json.isJsonPrimitive -> INITIAL_GSON.fromJson(json.asString, ContentRule::class.java)
                else -> null
            }
        }
    }
}

data class ExploreRule(
    var bookList: String? = null,
    var name: String? = null,
    var pageParam: String? = null,
) {
    companion object {
        val jsonDeserializer = JsonDeserializer<ExploreRule?> { json, _, _ ->
            when {
                json.isJsonObject -> INITIAL_GSON.fromJson(json, ExploreRule::class.java)
                json.isJsonPrimitive -> INITIAL_GSON.fromJson(json.asString, ExploreRule::class.java)
                else -> null
            }
        }
    }
}

data class SearchRule(
    var bookList: String? = null,
    var name: String? = null,
    var checkKeyWord: String? = null,
) {
    companion object {
        val jsonDeserializer = JsonDeserializer<SearchRule?> { json, _, _ ->
            when {
                json.isJsonObject -> INITIAL_GSON.fromJson(json, SearchRule::class.java)
                json.isJsonPrimitive -> INITIAL_GSON.fromJson(json.asString, SearchRule::class.java)
                else -> null
            }
        }
    }
}

data class BookInfoRule(
    var init: String? = null,
    var name: String? = null,
) {
    companion object {
        val jsonDeserializer = JsonDeserializer<BookInfoRule?> { json, _, _ ->
            when {
                json.isJsonObject -> INITIAL_GSON.fromJson(json, BookInfoRule::class.java)
                json.isJsonPrimitive -> INITIAL_GSON.fromJson(json.asString, BookInfoRule::class.java)
                else -> null
            }
        }
    }
}

data class TocRule(
    var chapterList: String? = null,
    var chapterName: String? = null,
) {
    companion object {
        val jsonDeserializer = JsonDeserializer<TocRule?> { json, _, _ ->
            when {
                json.isJsonObject -> INITIAL_GSON.fromJson(json, TocRule::class.java)
                json.isJsonPrimitive -> INITIAL_GSON.fromJson(json.asString, TocRule::class.java)
                else -> null
            }
        }
    }
}

data class ReviewRule(
    var reviewList: String? = null,
    var avatar: String? = null,
) {
    companion object {
        val jsonDeserializer = JsonDeserializer<ReviewRule?> { json, _, _ ->
            when {
                json.isJsonObject -> INITIAL_GSON.fromJson(json, ReviewRule::class.java)
                json.isJsonPrimitive -> INITIAL_GSON.fromJson(json.asString, ReviewRule::class.java)
                else -> null
            }
        }
    }
}
