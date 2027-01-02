package io.legado.app.help.crypto

/** 边界替身：io.legado.app.help.crypto.toHexString（上游 CryptoUtils.kt:11-19 同实现）。只供 AppConst.kt 编译。 */
fun ByteArray.toHexString(): String {
    val hex = "0123456789abcdef"
    val sb = StringBuilder(size * 2)
    for (b in this) {
        val v = b.toInt() and 0xFF
        sb.append(hex[v ushr 4]).append(hex[v and 0x0F])
    }
    return sb.toString()
}
