package io.ktor.server.engine

import io.ktor.server.application.Application

/** 边界替身：io.ktor.server.engine 的 embeddedServer / EmbeddedServer / ApplicationEngine。 */
open class ApplicationEngine {
    open class Configuration
}

open class ApplicationEngineFactory<TEngine : ApplicationEngine, TConfiguration : ApplicationEngine.Configuration>

class EmbeddedServer<TEngine : ApplicationEngine, TConfiguration : ApplicationEngine.Configuration> {
    fun start(wait: Boolean = false): EmbeddedServer<TEngine, TConfiguration> = this
    fun stop(gracePeriodMillis: Long, timeoutMillis: Long) {}
}

object KtorStub {
    val apps: MutableList<Application> = mutableListOf()
    fun reset() { apps.clear() }
}

fun <TEngine : ApplicationEngine, TConfiguration : ApplicationEngine.Configuration> embeddedServer(
    factory: ApplicationEngineFactory<TEngine, TConfiguration>,
    port: Int,
    host: String = "0.0.0.0",
    module: Application.() -> Unit
): EmbeddedServer<TEngine, TConfiguration> {
    val app = Application()
    app.module()
    KtorStub.apps.add(app)
    return EmbeddedServer()
}
