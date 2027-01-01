package android.net

/** [case-glue] 边界替身：android.net.Uri（只保留 path / scheme）。 */
class Uri(val path: String?, val scheme: String?) {
    override fun toString(): String = path ?: ""
}
