package io.legado.app.constant

import probe.Probe

/** 边界替身：AppLog.put（记录文案；toast 只记录不弹）。 */
object AppLog {
    fun put(message: String?, throwable: Throwable? = null, toast: Boolean = false) {
        val text = message ?: return
        Probe.record("appLog:" + text.replace("\n", "\\n"))
    }
}
