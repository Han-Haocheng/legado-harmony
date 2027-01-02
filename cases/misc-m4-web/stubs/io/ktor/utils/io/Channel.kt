package io.ktor.utils.io

/** 边界替身：io.ktor.utils.io.ByteReadChannel + readAvailable。 */
class ByteReadChannel(val data: ByteArray) {
    var pos: Int = 0
}

suspend fun ByteReadChannel.readAvailable(buffer: ByteArray): Int {
    if (pos >= data.size) return -1
    val n = minOf(buffer.size, data.size - pos)
    System.arraycopy(data, pos, buffer, 0, n)
    pos += n
    return n
}
