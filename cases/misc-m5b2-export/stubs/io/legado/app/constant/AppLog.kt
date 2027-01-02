package io.legado.app.constant

import probe.Probe

/** 边界替身：AppLog.put（记录文案）。 */
object AppLog {
    fun put(message: String?, throwable: Throwable? = null, toast: Boolean = false) {
        if (message == null) return
        Probe.record("appLog:" + Probe.esc(message))
    }
}
