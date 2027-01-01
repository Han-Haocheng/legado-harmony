package io.legado.app.constant

/** 最小替身（stub）：AppLog.put / putNotSave 调用记录器（LogUtils/NetworkUtils 错误分支）。 */
object AppLog {
    val calls: MutableList<String> = mutableListOf()

    fun put(message: String?, throwable: Throwable? = null, toast: Boolean = false) {
        calls.add("put|" + (message ?: "") + "|t=" + (throwable != null))
    }

    fun putNotSave(message: String?, throwable: Throwable? = null, toast: Boolean = false) {
        calls.add("ns|" + (message ?: "") + "|t=" + (throwable != null))
    }

    fun clear() {
        calls.clear()
    }
}
