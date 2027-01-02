package io.legado.app.utils

import java.security.MessageDigest

/** 边界替身：MD5Utils.md5Encode16（真实 MD5 取 8..24 位十六进制）。 */
object MD5Utils {
    private val HEX = "0123456789abcdef"

    fun md5Encode(str: String): String {
        val digest = MessageDigest.getInstance("MD5").digest(str.toByteArray(Charsets.UTF_8))
        val sb = StringBuilder()
        for (b in digest) {
            sb.append(HEX[(b.toInt() shr 4) and 0xf]).append(HEX[b.toInt() and 0xf])
        }
        return sb.toString()
    }

    fun md5Encode16(str: String): String = md5Encode(str).substring(8, 24)
}
