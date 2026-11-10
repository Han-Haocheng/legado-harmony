package io.legado.app.utils

import java.security.MessageDigest

/**
 * 上游 MD5Utils 的最小集（上游 digest/toHexString 在 help/crypto/CryptoUtils.kt）。
 * md5Encode16 = 小写十六进制 MD5 的 substring(8, 24)，UTF-8 取字节。
 */
object MD5Utils {

    fun md5Encode(str: String?): String {
        return digest("MD5", str.orEmpty().toByteArray()).toHexString()
    }

    fun md5Encode16(str: String): String {
        var reStr = md5Encode(str)
        reStr = reStr.substring(8, 24)
        return reStr
    }

    private fun digest(algorithm: String, data: ByteArray): ByteArray =
        MessageDigest.getInstance(algorithm).digest(data)

    private fun ByteArray.toHexString(): String {
        val builder = StringBuilder(size * 2)
        for (b in this) {
            val v = b.toInt() and 0xFF
            builder.append(HEX_CHARS[v ushr 4])
            builder.append(HEX_CHARS[v and 0x0F])
        }
        return builder.toString()
    }

    private const val HEX_CHARS = "0123456789abcdef"
}
