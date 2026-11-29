/*
 * 边界桩：上游 utils/StringExtensions.kt（几百行，顶部 import android.icu.text.Collator / android.net.Uri /
 * androidx.core.net.toUri / android.text.Editable）里本切片真正消费的三个纯函数。
 * 整文件照抄会把 Android 平台面拖进闭包，故只取这三个；前两个函数体与上游 L88-95 **逐字相同**。
 */
package io.legado.app.utils

fun String.splitNotBlank(vararg delimiter: String, limit: Int = 0): Array<String> = run {
    this.split(*delimiter, limit = limit).map { it.trim() }.filterNot { it.isBlank() }
        .toTypedArray()
}

fun String.splitNotBlank(regex: Regex, limit: Int = 0): Array<String> = run {
    this.split(regex, limit).map { it.trim() }.filterNot { it.isBlank() }.toTypedArray()
}

/**
 * cnCompare 替身（不是逐字照抄）：上游是
 * `Collator.getInstance(ULocale.SIMPLIFIED_CHINESE).compare(this, other)`（android.icu，API 24+，
 * 低版本回退 java.text.Collator）。替身固定走 java.text.Collator(Locale.CHINA)。
 * 两者都是 ICU 支撑的中文排序器但**不是同一实现**：本 case 分组 fixture 全部是小写 ASCII 单字与汉字单字，
 * 二者与码点序一致；混合大小写、繁简混排、带空格前缀的顺序**不在**本 golden 的证据范围内。
 */
fun String.cnCompare(other: String): Int {
    return java.text.Collator.getInstance(java.util.Locale.CHINA).compare(this, other)
}
