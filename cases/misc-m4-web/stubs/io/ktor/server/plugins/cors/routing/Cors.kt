package io.ktor.server.plugins.cors.routing

import io.ktor.http.HttpMethod

object CORS

class CORSConfig {
    fun anyHost() {}
    fun allowHeader(header: String) {}
    fun allowMethod(method: HttpMethod) {}
}
