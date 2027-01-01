package io.legado.app.utils

import java.io.File

/** 边界替身：记录 FileUtils.delete / createFileWithReplace 调用（文件系统真实落盘在 exportToFile 里走 FileOutputStream）。 */
object FileUtilsLog {
    val entries: MutableList<String> = mutableListOf()
    fun reset() { entries.clear() }
}

object FileUtils {
    @JvmStatic
    fun delete(path: String): Boolean {
        FileUtilsLog.entries.add("delete:" + File(path).name)
        return File(path).delete()
    }

    @JvmStatic
    fun createFileWithReplace(path: String): File {
        FileUtilsLog.entries.add("create:" + File(path).name)
        val file = File(path)
        if (file.exists()) file.delete()
        return file
    }
}
