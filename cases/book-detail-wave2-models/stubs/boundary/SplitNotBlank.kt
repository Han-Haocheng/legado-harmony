package io.legado.app.utils

// 边界桩：上游 StringUtils.kt:42-48 fun String.splitNotBlank(vararg delimiters: String)
fun String.splitNotBlank(vararg delimiters: String): List<String> {
    if (isEmpty()) return emptyList()
    return split(*delimiters).mapNotNull { it.ifBlank { null } }
}
