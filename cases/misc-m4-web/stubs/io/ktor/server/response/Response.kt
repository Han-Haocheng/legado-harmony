package io.ktor.server.response

import io.ktor.http.ContentType
import io.ktor.http.HttpStatusCode
import io.ktor.server.application.ApplicationCall
import io.legado.app.api.KtorJson
import io.legado.app.api.ReturnData
import java.io.ByteArrayOutputStream
import java.io.OutputStream

suspend fun ApplicationCall.respond(message: Any?) {
    if (message is HttpStatusCode) {
        status = message.code
        bodyText = ""
        return
    }
    status = 200
    bodyText = when (message) {
        is ReturnData -> KtorJson.returnDataToJson(message)
        is String -> message
        null -> ""
        else -> message.toString()
    }
}

suspend fun ApplicationCall.respond(status: HttpStatusCode, message: String) {
    this.status = status.code
    this.bodyText = message
}

suspend fun ApplicationCall.respondBytes(bytes: ByteArray, contentType: ContentType? = null, status: HttpStatusCode? = null) {
    this.status = status?.code ?: 200
    this.bodyBytes = bytes
    this.bodyText = String(bytes, Charsets.UTF_8)
    this.contentType = contentType?.toString() ?: ""
}

suspend fun ApplicationCall.respondOutputStream(contentType: ContentType? = null, status: HttpStatusCode? = null,
                                               producer: suspend OutputStream.() -> Unit) {
    val out = ByteArrayOutputStream()
    out.producer()
    this.status = status?.code ?: 200
    this.bodyBytes = out.toByteArray()
    this.bodyText = String(out.toByteArray(), Charsets.UTF_8)
    this.contentType = contentType?.toString() ?: ""
}
