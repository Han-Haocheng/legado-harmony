package io.legado.app.utils

/** 边界替身：上游 StringExtensions.kt:88-91 的 splitNotBlank（JsoupExtensions.textArray 唯一依赖，取字面量分隔符重载）。 */
fun String.splitNotBlank(vararg delimiter: String, limit: Int = 0): Array<String> = run {
    this.split(*delimiter, limit = limit).map { it.trim() }.filterNot { it.isBlank() }.toTypedArray()
}
