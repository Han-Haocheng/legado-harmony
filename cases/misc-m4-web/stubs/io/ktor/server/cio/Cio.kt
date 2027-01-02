package io.ktor.server.cio

import io.ktor.server.engine.ApplicationEngine
import io.ktor.server.engine.ApplicationEngineFactory

open class CIOEngine : ApplicationEngine() {
    open class Config : ApplicationEngine.Configuration()
}

object CIO : ApplicationEngineFactory<CIOEngine, CIOEngine.Config>()
