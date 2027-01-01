package io.legado.app.utils

import java.io.File

/** 最小替身（stub）：LogUtils 只用 createFolderIfNotExist(root, "logs") 与 getPath(root, "appLog-...txt")。 */
object FileUtils {
    fun createFolderIfNotExist(root: File, vararg subDirFiles: String): File {
        var f = root
        for (name in subDirFiles) {
            f = File(f, name)
            if (!f.exists()) {
                f.mkdirs()
            }
        }
        return f
    }

    fun getPath(root: File, vararg subDirFiles: String): String {
        var f = root
        for (name in subDirFiles) {
            f = File(f, name)
        }
        return f.path
    }
}
