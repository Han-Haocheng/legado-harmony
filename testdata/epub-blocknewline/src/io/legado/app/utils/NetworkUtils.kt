package io.legado.app.utils

import java.net.URL

/**
 * manual-extraction stub（最小忠实切片，非完整副本）：
 * 上游 NetworkUtils.getAbsoluteURL(URL?, String) 的 baseURL == null 分支。
 */
object NetworkUtils {
    fun getAbsoluteURL(baseURL: URL?, relativePath: String): String {
        val relativePathTrim = relativePath.trim()
        if (baseURL == null) return relativePathTrim
        return URL(baseURL, relativePath).toString()
    }
}
