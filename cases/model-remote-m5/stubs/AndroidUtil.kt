package android.util

object Base64 {
    const val DEFAULT: Int = 0
    fun decode(str: String, flags: Int): ByteArray {
        val cleaned = str.filter { !it.isWhitespace() }
        return java.util.Base64.getDecoder().decode(cleaned)
    }
}
