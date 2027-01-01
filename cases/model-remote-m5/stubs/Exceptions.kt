package io.legado.app.exception

open class NoStackTraceException(msg: String) : Exception(msg)

class ConcurrentException(msg: String, val waitTime: Long) : NoStackTraceException(msg)
