package android.content

import android.net.Uri
import java.io.File
import java.io.OutputStream

/**
 * 边界替身：ExportBookshelfUseCase 只用到 context.filesDir 与 context.contentResolver.openOutputStream(uri)。
 * 写入目标由 harness 注入（真实 Context/ContentResolver 是 Android 平台对象，不在 JVM 闭包内）。
 */
class ContentResolver(private val opener: (Uri) -> OutputStream?) {
    fun openOutputStream(uri: Uri): OutputStream? = opener(uri)
}

class Context(val filesDir: File, private val resolver: ContentResolver) {
    val contentResolver: ContentResolver get() = resolver
}
