package android.net

/** 边界替身：android.net.Uri（只保留字符串路径形态）。 */
class Uri(val value: String) {
    override fun toString(): String = value
    val path: String get() = value
    val scheme: String get() = if (value.contains("://")) value.substringBefore("://") else ""
    val lastPathSegment: String get() = value.substringAfterLast("/")
    val isContentScheme: Boolean get() = scheme == "content"
}
