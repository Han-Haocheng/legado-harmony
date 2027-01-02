package io.ktor.server.routing

import io.ktor.server.application.Application
import io.ktor.server.application.ApplicationCall
import io.ktor.server.websocket.DefaultWebSocketServerSession

class RoutingContext(val call: ApplicationCall)

class Routing {
    val posts: LinkedHashMap<String, suspend RoutingContext.() -> Unit> = LinkedHashMap()
    val gets: LinkedHashMap<String, suspend RoutingContext.() -> Unit> = LinkedHashMap()
    val webSockets: LinkedHashMap<String, suspend DefaultWebSocketServerSession.() -> Unit> = LinkedHashMap()

    fun post(path: String, handler: suspend RoutingContext.() -> Unit) {
        posts[path] = handler
    }

    fun get(path: String, handler: suspend RoutingContext.() -> Unit) {
        gets[path] = handler
    }
}

fun Application.routing(configuration: Routing.() -> Unit) {
    val r = Routing()
    this.routingTable = r
    configuration(r)
}
