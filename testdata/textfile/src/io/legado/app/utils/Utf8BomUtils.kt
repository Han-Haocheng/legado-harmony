package io.legado.app.utils

/** 上游 Utf8BomUtils 的最小集：TextFile 只用到 hasBom。 */
object Utf8BomUtils {
    private val UTF8_BOM_BYTES = byteArrayOf(0xEF.toByte(), 0xBB.toByte(), 0xBF.toByte())

    fun hasBom(bytes: ByteArray): Boolean {
        return (bytes.size > 3
                && bytes[0] == UTF8_BOM_BYTES[0]
                && bytes[1] == UTF8_BOM_BYTES[1]
                && bytes[2] == UTF8_BOM_BYTES[2])
    }
}
