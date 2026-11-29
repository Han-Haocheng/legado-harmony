package io.legado.app.utils

// 本文件由 cases/epub-book-info/prepare.mjs 生成，请勿手改。
// 上游 io/legado/app/utils/StringExtensions.kt 的 isXml（69-73，5 行）逐字节照抄；
// 文件壳（package 行）为胶水，原文件其余 200 行扩展函数不在本切片转写面内。

fun String?.isXml(): Boolean =
    this?.run {
        val str = this.trim()
        str.startsWith("<") && str.endsWith(">")
    } ?: false
