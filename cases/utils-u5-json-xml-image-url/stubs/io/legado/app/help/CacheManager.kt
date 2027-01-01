package io.legado.app.help

/** 边界替身：上游 help/CacheManager（InfoMap 只调 get(key) / put(key, value, saveTime)）。 */
object CacheManager {
    val store: MutableMap<String, String> = LinkedHashMap()
    val log: MutableList<String> = mutableListOf()

    fun get(key: String, onlyDisk: Boolean = false): String? {
        log.add("get:" + key)
        return store[key]
    }

    fun put(key: String, value: Any, saveTime: Int = 0) {
        log.add("put:" + key + "|" + saveTime + "|" + value.toString())
        store[key] = value.toString()
    }

    fun getFromMemory(key: String): String? = null
    fun putMemory(key: String, value: Any) {}

    fun reset() {
        store.clear()
        log.clear()
    }
}
