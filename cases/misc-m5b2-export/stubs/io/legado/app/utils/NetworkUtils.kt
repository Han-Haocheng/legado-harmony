package io.legado.app.utils

/** 边界替身：NetworkUtils.getAbsoluteURL（确定性 URL 拼接，与 TS 重放同一约定）。 */
object NetworkUtils {
    fun getAbsoluteURL(baseURL: String?, relativePath: String): String {
        if (relativePath.startsWith("http://") || relativePath.startsWith("https://")) return relativePath
        if (baseURL == null || baseURL.isEmpty()) return relativePath
        if (relativePath.startsWith("/")) {
            val schemeEnd = baseURL.indexOf("://")
            if (schemeEnd < 0) return relativePath
            val hostEnd = baseURL.indexOf('/', schemeEnd + 3)
            val origin = if (hostEnd < 0) baseURL else baseURL.substring(0, hostEnd)
            return origin + relativePath
        }
        val slash = baseURL.lastIndexOf('/')
        val base = if (slash >= 0) baseURL.substring(0, slash + 1) else ""
        return base + relativePath
    }
}
