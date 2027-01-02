package io.ktor.http.content

import io.ktor.utils.io.ByteReadChannel

/** 边界替身：io.ktor.http.content.PartData / MultiPartData。 */
sealed class PartData {
    abstract val name: String?

    class FormItem(override val name: String?, val value: String) : PartData()

    class FileItem(override val name: String?, val originalFileName: String?, val channel: ByteReadChannel) : PartData() {
        fun provider(): ByteReadChannel = channel
    }

    fun dispose() {}
}

class MultiPartData(val parts: List<PartData>) {
    suspend fun forEachPart(block: suspend (PartData) -> Unit) {
        for (part in parts) block(part)
    }
}
