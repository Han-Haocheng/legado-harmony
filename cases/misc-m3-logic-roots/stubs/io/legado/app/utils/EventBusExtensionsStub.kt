package io.legado.app.utils

/**
 * 边界替身：io.legado.app.utils.postEvent（上游 EventBusExtensions.kt:16 的 inline fun）。
 * 上游走 LiveEventBus post；harness 只需记录 (tag, payload) 序列，故替换为静态日志。
 */
object PostEventLog {
    val events: MutableList<String> = ArrayList()

    fun record(tag: String, event: Any?) {
        events.add(tag + ":" + (event?.toString() ?: "null"))
    }

    fun clear() {
        events.clear()
    }
}

inline fun <reified EVENT> postEvent(tag: String, event: EVENT) {
    PostEventLog.record(tag, event)
}
