package io.legado.app.utils

// 边界桩：上游 GSON 的语义面（空 map = "{}"、fromJsonObject.getOrNull()）。
object GSON {
    @JvmStatic
    fun toJson(map: HashMap<String, String>): String {
        if (map.isEmpty()) return "{}"
        return map.entries.sortedBy { it.key }.joinToString(",", prefix = "{", postfix = "}") { "\"${it.key}\":\"${it.value}\"" }
    }

    @JvmStatic
    fun <T> fromJsonObject(json: String?): GsonHolder<T> = GsonHolder(json)
}

// 上游 FromJsonResults.getOrNull() 语义：解析失败 → null
class GsonHolder<T>(private val json: String?) {
    fun getOrNull(): T? = null
}
