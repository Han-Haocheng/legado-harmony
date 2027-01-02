package android.content.res

import java.io.ByteArrayInputStream
import java.io.FileNotFoundException
import java.io.InputStream

/** 边界替身：android.content.res.AssetManager.open（AssetsWeb.kt 只用到 open）。 */
class AssetManager {
    val assets: MutableMap<String, ByteArray> = LinkedHashMap()
    val opened: MutableList<String> = mutableListOf()

    fun open(fileName: String): InputStream {
        opened.add(fileName)
        val bytes = assets[fileName] ?: throw FileNotFoundException(fileName)
        return ByteArrayInputStream(bytes)
    }
}
