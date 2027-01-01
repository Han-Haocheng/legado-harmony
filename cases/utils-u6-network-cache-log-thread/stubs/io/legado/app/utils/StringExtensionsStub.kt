package io.legado.app.utils

/**
 * 最小替身（stub）：上游 StringExtensions.kt 的 isAbsUrl()/isDataUrl()（NetworkUtils 唯一同包依赖）。
 * 真实实现已由 cases/utils-u4-string-ext-convert 用 StringExtensions.kt 真身 golden 覆盖（语义与 U4 一致）。
 */
fun String?.isAbsUrl(): Boolean = this != null && (startsWith("http://", true) || startsWith("https://", true))

fun String?.isDataUrl(): Boolean = this != null && Regex("^data:.*?;base64,(.*)$").matches(this)
