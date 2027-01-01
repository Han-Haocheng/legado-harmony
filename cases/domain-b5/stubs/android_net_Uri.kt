package android.net

/** 边界替身：android.net.Uri → 原始 URI 字符串（本用例只把它透传给 ContentResolver）。 */
class Uri(private val raw: String) {
    override fun toString(): String = raw

    companion object {
        fun parse(value: String): Uri = Uri(value)
    }
}
