package io.legado.app.exception

/**
 * 上游 EmptyFileException 继承 NoStackTraceException（仅去掉栈填充）。
 * 这里用 Exception 保留同名类型与 message，行为等价。
 */
class EmptyFileException(msg: String) : Exception(msg)
