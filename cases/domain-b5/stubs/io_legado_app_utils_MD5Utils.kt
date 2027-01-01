package io.legado.app.utils

import java.security.MessageDigest

/** 边界替身：MD5Utils.md5Encode（Java MessageDigest MD5 小写 hex，与上游 MD5Utils.kt 同算法）。 */
object MD5Utils {
    fun md5Encode(str: String?): String {
        val bytes = MessageDigest.getInstance("MD5").digest((str ?: "").toByteArray(Charsets.UTF_8))
        return bytes.joinToString("") { "%02x".format(it) }
    }
}
