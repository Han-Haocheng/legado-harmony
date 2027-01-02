package android.net

/** [case-glue] 边界替身：android.net.Uri（BookHelp.getLocalUri 的 path/scheme 两字段）。 */
class Uri(val path: String?, val scheme: String?) {
    override fun toString(): String = path ?: ""
}
