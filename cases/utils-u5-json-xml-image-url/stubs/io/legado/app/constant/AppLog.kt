package io.legado.app.constant

/** 边界替身：上游 constant/AppLog（只记录调用次数/消息，不落日志）。 */
object AppLog {
    val records: MutableList<String> = mutableListOf()

    fun put(message: String?, throwable: Throwable? = null, toast: Boolean = false) {
        records.add("I:" + (message ?: "") + (if (throwable != null) "|" + throwable.javaClass.simpleName else ""))
    }

    fun putDebug(message: String?, throwable: Throwable? = null) {
        records.add("D:" + (message ?: "") + (if (throwable != null) "|" + throwable.javaClass.simpleName else ""))
    }

    fun clear() {
        records.clear()
    }
}
