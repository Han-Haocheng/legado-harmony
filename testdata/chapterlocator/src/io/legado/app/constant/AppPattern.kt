package io.legado.app.constant

/**
 * AppPattern 批次 1 最小切片：只保留 BookHelp 书名/作者清洗用到的两条正则（上游 35-36 行原样）。
 */
@Suppress("RegExpRedundantEscape", "unused")
object AppPattern {
    val nameRegex = Regex("\\s+作\\s*者.*|\\s+\\S+\\s+著")
    val authorRegex = Regex("^\\s*作\\s*者[:：\\s]+|\\s+著")
}
