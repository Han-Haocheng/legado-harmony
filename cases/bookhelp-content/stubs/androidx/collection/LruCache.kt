package androidx.collection

/** [case-glue] 边界替身：androidx.collection.LruCache（访问序 LinkedHashMap + 淘汰；与 cases/model-m3-localbook 同口径）。 */
open class LruCache<K : Any, V : Any>(maxSize: Int) {
    private val map = LinkedHashMap<K, V>(0, 0.75f, true)
    private var maxSizeField: Int = maxSize
    private var sizeField: Int = 0

    fun maxSize(): Int = maxSizeField
    fun size(): Int = sizeField
    open fun sizeOf(key: K, value: V): Int = 1

    operator fun get(key: K): V? = map[key]

    fun put(key: K, value: V): V? {
        val previous = map.put(key, value)
        if (previous != null) sizeField -= safeSizeOf(key, previous)
        sizeField += safeSizeOf(key, value)
        trimToSize(maxSizeField)
        return previous
    }

    fun remove(key: K): V? {
        val previous = map.remove(key)
        if (previous != null) sizeField -= safeSizeOf(key, previous)
        return previous
    }

    private fun safeSizeOf(key: K, value: V): Int {
        val result = sizeOf(key, value)
        if (result < 0) throw IllegalStateException("Negative size: " + key + "=" + value)
        return result
    }

    private fun trimToSize(maxSize: Int) {
        while (sizeField > maxSize && map.isNotEmpty()) {
            val eldest = map.entries.firstOrNull() ?: break
            map.remove(eldest.key)
            sizeField -= safeSizeOf(eldest.key, eldest.value)
        }
    }
}
