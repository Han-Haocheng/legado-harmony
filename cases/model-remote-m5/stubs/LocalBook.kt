package io.legado.app.model.localBook

import android.net.Uri
import java.io.InputStream

object LocalBook {
    val onShelf: MutableSet<String> = mutableSetOf()
    val savedFiles: MutableList<String> = mutableListOf()
    fun isOnBookShelf(fileName: String): Boolean = onShelf.contains(fileName)
    fun saveBookFile(inputStream: InputStream, fileName: String): Uri {
        val bytes = inputStream.readBytes()
        savedFiles.add(fileName + "|" + bytes.toString(Charsets.UTF_8))
        return Uri.parse("file:///saved/" + fileName)
    }
    fun reset() { onShelf.clear(); savedFiles.clear() }
}
