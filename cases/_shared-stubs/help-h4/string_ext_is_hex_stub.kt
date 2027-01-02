package io.legado.app.utils

/** 边界替身：逐字照抄上游 utils/StringExtensions.kt:82-86 的 String.isHex()（空串为 true）。 */
fun String.isHex(): Boolean {
    return all { c ->
        c in '0'..'9' || c in 'A'..'F' || c in 'a'..'f'
    }
}
