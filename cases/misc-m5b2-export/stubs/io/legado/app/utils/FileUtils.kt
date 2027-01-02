package io.legado.app.utils

object FileUtils {
    fun getNameExcludeExtension(path: String): String {
        val name = path.substringAfterLast('/')
        val dot = name.lastIndexOf('.')
        return if (dot > 0) name.substring(0, dot) else name
    }
}
