package io.legado.app.utils

/** 边界替身：BookExtensions.kt 编译所需的最小 utils 扩展面。 */
fun String.cnCompare(other: String): Int = this.compareTo(other)

fun String.normalizeFileName(): String = this.replace(Regex("[\\/:*?\"<>|]"), "_")

fun String.splitNotBlank(regex: Regex, limit: Int = 0): Array<String> =
    this.split(regex, limit = limit).map { it.trim() }.filter { it.isNotEmpty() }.toTypedArray()

fun String.toUri(): android.net.Uri = android.net.Uri(this)
