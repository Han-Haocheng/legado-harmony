/*
 * 边界桩：android.text.TextUtils 只用到 join（BookSource/BookSourcePart 的 addGroup/removeGroup 拼分组串）。
 * 语义按 Android 实现：以 delimiter 连接每个 token 的 String.valueOf，null token 写成 "null"。
 */
package android.text

object TextUtils {

    @JvmStatic
    fun join(delimiter: CharSequence, tokens: Iterable<*>): String {
        val builder = StringBuilder()
        var first = true
        for (token in tokens) {
            if (!first) {
                builder.append(delimiter)
            }
            first = false
            builder.append(token)
        }
        return builder.toString()
    }

    @JvmStatic
    fun isEmpty(str: CharSequence?): Boolean {
        return str == null || str.length == 0
    }
}
