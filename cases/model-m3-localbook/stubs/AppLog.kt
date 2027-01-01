package io.legado.app.constant

/** [case-glue] 边界替身：AppLog.put/putDebug 记录到可断言的日志表。 */
object AppLog {
    val messages = ArrayList<String>()
    fun put(msg: String, e: Throwable? = null) { messages.add(msg) }
    fun putDebug(msg: String) { messages.add("debug:" + msg) }
}
