package io.legado.app.model

/**
 * 上游 model/Debug.kt 的最小替身：只保留 log(...) 的签名与参数默认值，不产出事件流。
 * 调用点位置与参数完全一致（RssParserByRule / RssParserDefault），因此 golden 不依赖日志内容。
 */
object Debug {
    @Suppress("UNUSED_PARAMETER")
    fun log(
        sourceUrl: String?,
        msg: String = "",
        print: Boolean = true,
        isHtml: Boolean = false,
        showTime: Boolean = true,
        state: Int = 1
    ) {
        // no-op：上游在 debugSource 匹配时才 emit 事件，harness 不需要
    }

    fun log(msg: String?) {
        log(null, if (msg == null) "" else msg, true)
    }
}
