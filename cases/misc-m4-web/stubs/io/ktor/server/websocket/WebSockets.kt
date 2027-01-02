package io.ktor.server.websocket

import io.ktor.server.routing.Routing
import io.ktor.websocket.CloseReason
import io.ktor.websocket.Frame
import io.ktor.websocket.WebSocketSession
import kotlinx.coroutines.CoroutineScope
import kotlin.coroutines.CoroutineContext
import kotlin.coroutines.EmptyCoroutineContext

object WebSockets

open class DefaultWebSocketServerSession(val frames: List<Frame> = emptyList()) : WebSocketSession, CoroutineScope {
    override val sent: MutableList<String> = mutableListOf()
    override val closed: MutableList<CloseReason> = mutableListOf()
    val incoming: List<Frame> get() = frames
    override val coroutineContext: CoroutineContext = EmptyCoroutineContext
}

fun Routing.webSocket(path: String, handler: suspend DefaultWebSocketServerSession.() -> Unit) {
    webSockets[path] = handler
}
