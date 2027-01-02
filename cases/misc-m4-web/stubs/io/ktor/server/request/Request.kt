package io.ktor.server.request

import io.ktor.http.Parameters
import io.ktor.http.content.MultiPartData
import io.ktor.server.application.ApplicationCall
import io.ktor.server.application.ApplicationRequest

suspend fun ApplicationCall.receiveText(): String = scriptedBody

suspend fun ApplicationCall.receiveMultipart(): MultiPartData = scriptedMultipart ?: MultiPartData(emptyList())

val ApplicationCall.queryParameters: Parameters
    get() = Parameters(scriptedQuery)

fun ApplicationRequest.path(): String = call.scriptedPath
