package io.legado.app.constant

object AppPattern {
    val bookFileRegex: Regex = Regex("""^[^\n\r\u0085\u2028\u2029]*\.(txt|epub|umd|pdf|mobi|azw3|azw)$""", RegexOption.IGNORE_CASE)
    val archiveFileRegex: Regex = Regex("""^[^\n\r\u0085\u2028\u2029]*\.(zip|cbz|rar|7z)$""", RegexOption.IGNORE_CASE)
}

object BookType {
    const val webDavTag: String = "webDav::"
}

object AppLog {
    val logs: MutableList<String> = mutableListOf()
    fun put(message: String?, throwable: Throwable? = null, toast: Boolean = false) {
        if (message != null) logs.add(message)
    }
    fun clear() { logs.clear() }
}
