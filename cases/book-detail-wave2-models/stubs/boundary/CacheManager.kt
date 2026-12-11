package io.legado.app.help

// 边界桩：上游 CacheManager.kt 的 put/get/delete 三个签名（场景 8 的宿主键形）。
// 桩内不落库：golden 里只断言键形与空读语义，不断言磁盘内容。
object CacheManager {
    private val memory = LinkedHashMap<String, String>()

    @JvmStatic
    fun put(key: String, value: Any, saveTime: Int = 0) {
        memory[key] = value.toString()
    }

    @JvmStatic
    fun get(key: String): String? = memory[key]

    @JvmStatic
    fun get(key: String, onlyDisk: Boolean): String? = if (onlyDisk) null else memory[key]

    @JvmStatic
    fun delete(key: String) {
        memory.remove(key)
    }
}
