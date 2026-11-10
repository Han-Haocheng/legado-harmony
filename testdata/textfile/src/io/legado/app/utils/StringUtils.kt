package io.legado.app.utils

import java.text.DecimalFormat

/**
 * 上游 StringUtils 的最小集：只保留 TextFile 用到的 wordCountFormat(Int)。
 *
 * 注意 words * 1.0f / 10000f.toDouble()：先按 Float(24 位尾数) 取整再转 Double 相除，
 * DecimalFormat("#.#") 默认 HALF_EVEN、默认 locale。TS 侧必须逐位复刻（见 README 语义对齐）。
 */
object StringUtils {
    private val wordCountFormatter by lazy {
        DecimalFormat("#.#")
    }

    fun wordCountFormat(words: Int): String {
        var wordsS = ""
        if (words > 0) {
            if (words > 10000) {
                val df = wordCountFormatter
                wordsS = df.format(words * 1.0f / 10000f.toDouble()) + "万字"
            } else {
                wordsS = words.toString() + "字"
            }
        }
        return wordsS
    }
}
