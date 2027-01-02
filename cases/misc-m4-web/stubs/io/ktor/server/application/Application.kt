package io.ktor.server.application

import io.ktor.http.content.MultiPartData
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.plugins.contentnegotiation.ContentNegotiationConfig
import io.ktor.server.plugins.cors.routing.CORS
import io.ktor.server.plugins.cors.routing.CORSConfig
import io.ktor.server.routing.Routing
import io.ktor.server.websocket.WebSockets

/** 边界替身：io.ktor.server.application 的 Application / ApplicationCall / ApplicationRequest / IgnoreTrailingSlash。 */
object IgnoreTrailingSlash

class Application {
    var routingTable: Routing? = null

    fun install(plugin: IgnoreTrailingSlash) {}

    fun install(plugin: ContentNegotiation, configure: ContentNegotiationConfig.() -> Unit) {
        ContentNegotiationConfig().apply(configure)
    }

    fun install(plugin: CORS, configure: CORSConfig.() -> Unit) {
        CORSConfig().apply(configure)
    }

    fun install(plugin: WebSockets) {}
}

class ApplicationCall {
    var scriptedBody: String = ""
    var scriptedPath: String = "/"
    var scriptedQuery: Map<String, List<String>> = emptyMap()
    var scriptedMultipart: MultiPartData? = null
    var status: Int? = null
    var bodyText: String = ""
    var bodyBytes: ByteArray? = null
    var contentType: String = ""
}

class ApplicationRequest(val call: ApplicationCall)

val ApplicationCall.request: ApplicationRequest
    get() = ApplicationRequest(this)
