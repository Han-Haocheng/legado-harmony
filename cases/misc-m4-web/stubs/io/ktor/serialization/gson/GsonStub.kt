package io.ktor.serialization.gson

import io.ktor.server.plugins.contentnegotiation.ContentNegotiationConfig

class GsonBuilder {
    fun setLenient() {}
}

fun ContentNegotiationConfig.gson(block: GsonBuilder.() -> Unit) {
    block(GsonBuilder())
}
