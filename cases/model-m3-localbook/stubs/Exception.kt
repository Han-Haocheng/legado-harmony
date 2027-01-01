package io.legado.app.exception

/** [case-glue] 边界替身：NoStackTraceException（ImageProvider 解码失败分支用）。 */
class NoStackTraceException(message: String? = null) : RuntimeException(message)
