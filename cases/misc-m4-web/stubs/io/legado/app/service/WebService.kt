package io.legado.app.service

/** 边界替身：WebService.serve()（心跳；本端 no-op 语义由 stub 记录调用）。 */
object WebService {
    var serveCount: Int = 0
    fun serve() {
        serveCount++
    }
}
