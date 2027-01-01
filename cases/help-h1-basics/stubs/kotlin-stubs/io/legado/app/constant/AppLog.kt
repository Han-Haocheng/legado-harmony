package io.legado.app.constant

/** 边界替身：AppLog.put（ReplaceRule.isValid 的日志调用，无返回/无副作用）。 */
object AppLog {
    fun put(msg: String, e: Throwable? = null) {
    }
}
