package androidx.collection

/** [case-glue] 边界替身：androidx.collection.LruCache（访问序 LinkedHashMap + 淘汰 + 计数）。 */
open class LruCache<K : Any, V : Any>(maxSize: Int) {
    private val map = LinkedHashMap<K, V>(0, 0.75f, true)
    private var maxSizeField: Int = maxSize
    private var sizeField: Int = 0
    private var putCountField: Int = 0
    private var createCountField: Int = 0
    private var evictionCountField: Int = 0

    fun maxSize(): Int = maxSizeField
    fun size(): Int = sizeField
    fun putCount(): Int = putCountField
    fun createCount(): Int = createCountField
    fun evictionCount(): Int = evictionCountField
    open fun sizeOf(key: K, value: V): Int = 1
    protected open fun entryRemoved(evicted: Boolean, key: K, oldValue: V, newValue: V?) {}

    operator fun get(key: K): V? = map[key]

    fun put(key: K, value: V): V? {
        val previous = map.put(key, value)
        if (previous != null) {
            sizeField -= safeSizeOf(key, previous)
            entryRemoved(false, key, previous, value)
        } else {
            putCountField++
        }
        sizeField += safeSizeOf(key, value)
        trimToSize(maxSizeField)
        return previous
    }

    fun remove(key: K): V? {
        val previous = map.remove(key)
        if (previous != null) {
            sizeField -= safeSizeOf(key, previous)
            entryRemoved(false, key, previous, null)
        }
        return previous
    }

    fun resize(maxSize: Int) {
        maxSizeField = maxSize
        trimToSize(maxSize)
    }

    fun evictAll() {
        trimToSize(-1)
    }

    fun snapshot(): Map<K, V> = HashMap(map)

    private fun safeSizeOf(key: K, value: V): Int {
        val result = sizeOf(key, value)
        if (result < 0) throw IllegalStateException("Negative size: $key=$value")
        return result
    }

    private fun trimToSize(maxSize: Int) {
        while (sizeField > maxSize && map.isNotEmpty()) {
            val eldest = map.entries.firstOrNull() ?: break
            val key = eldest.key
            val value = eldest.value
            map.remove(key)
            sizeField -= safeSizeOf(key, value)
            evictionCountField++
            entryRemoved(true, key, value, null)
        }
    }
}
