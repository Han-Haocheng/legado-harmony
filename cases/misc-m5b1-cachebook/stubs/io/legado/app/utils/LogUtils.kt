package io.legado.app.utils

import probe.Probe

/**
 * 边界替身：LogUtils（记录到 Probe）。
 *  - e(tag,msg) → log.e:<msg>
 *  - d(tag,msg) → log.d:<tag>:<msg>
 *  - d(tag,lazyMsg) → log.d:<tag>:<stripHeap(msg)>（堆内存读数属运行时，golden 归一成 <runtime>）
 */
object LogUtils {
    fun e(tag: String, msg: String) {
        Probe.record("log.e:" + msg)
    }

    fun d(tag: String, msg: String) {
        Probe.record("log.d:" + tag + ":" + msg)
    }

    fun d(tag: String, lazyMsg: () -> String) {
        val text = lazyMsg()
        Probe.record("log.d:" + tag + ":" + stripHeap(text))
    }

    private fun stripHeap(text: String): String {
        val idx = text.indexOf(", heap=")
        if (idx < 0) return text
        return text.substring(0, idx) + ", heap=<runtime>"
    }
}
