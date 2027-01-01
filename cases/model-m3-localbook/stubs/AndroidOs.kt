package android.os

import java.io.Closeable
import java.io.File

/** [case-glue] 边界替身：ParcelFileDescriptor（只保留 path + close；open 按注册表决定成败）。 */
class ParcelFileDescriptor(val path: String) : Closeable {
    var closed: Boolean = false
    override fun close() { closed = true }
    companion object {
        const val MODE_READ_ONLY: Int = 0
        val pageCountByPath = HashMap<String, Int>()
        val openFails = HashSet<String>()
        val openCalls = ArrayList<String>()
        fun open(file: File, mode: Int): ParcelFileDescriptor? {
            openCalls.add(file.path)
            if (openFails.contains(file.path)) return null
            return ParcelFileDescriptor(file.path)
        }
    }
}
