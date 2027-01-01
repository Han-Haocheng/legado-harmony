package io.legado.app.utils

import splitties.init.appCtx
import java.io.File

/** 边界替身：上游 utils/FileUtils.kt 的 getPath / writeTextAtomic / resolveAssetFile + FileExtensions.getFile */
object FileUtils {
    fun resolveAssetFile(path: String): File? {
        if (path.isBlank()) return null
        val direct = File(path)
        if (direct.isAbsolute) return direct
        val name = direct.name
        if (name.isBlank()) return null
        val external = appCtx.externalFiles
        val candidates = listOfNotNull(
            File(appCtx.filesDir, path),
            appCtx.filesDir.parentFile?.let { File(it, path) },
            File(external, path),
            external.parentFile?.let { File(it, path) },
            File(external, "bg/$name"),
            File(appCtx.filesDir, "bg/$name"),
        )
        return candidates.firstOrNull { it.isFile }
    }

    fun getPath(rootPath: String, vararg subDirFiles: String): String {
        var path = rootPath
        for (sub in subDirFiles) { path = if (path.endsWith(File.separator)) path + sub else path + File.separator + sub }
        return path
    }
    fun getPath(root: File, vararg subDirFiles: String): String = getPath(root.path, *subDirFiles)
    fun writeTextAtomic(filePath: String, text: String) {
        val f = File(filePath)
        f.parentFile?.mkdirs()
        f.writeText(text)
    }
}

fun File.getFile(vararg subDirFiles: String): File {
    var f = this
    for (sub in subDirFiles) { f = File(f, sub) }
    return f
}