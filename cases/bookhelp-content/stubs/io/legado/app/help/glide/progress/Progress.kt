package io.legado.app.help.glide.progress

import java.io.ByteArrayInputStream
import java.io.InputStream

/** [case-glue] 边界替身：ProgressManager / ProgressResponseBody（同步字节流）。 */
object ProgressManager {
    val LISTENER: Any = Any()
}

class ProgressResponseBody(val url: String, val listener: Any?, val body: Any?) {
    fun byteStream(): InputStream {
        val b = body as? io.legado.app.model.analyzeRule.StubBody
        return b?.byteStream() ?: ByteArrayInputStream(ByteArray(0))
    }
}
