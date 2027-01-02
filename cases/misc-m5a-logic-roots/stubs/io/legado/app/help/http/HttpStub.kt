package io.legado.app.help.http

import io.legado.app.constant.AppConst
import probe.Probe

/** 边界替身：help/http 的 okHttpClient/newCallResponseBody/decompressed/text（BaseRuleViewModel.resolveSource）。 */
class StubRequestBuilder {
    var urlValue: String = ""
    var uaValue: String = ""

    fun url(url: String) {
        urlValue = url
    }

    fun header(name: String, value: String) {
        if (name == AppConst.UA_NAME) {
            uaValue = value
        } else {
            Probe.record("http.header:" + name + "=" + value)
        }
    }
}

class StubResponse {
}

class StubOkHttpClient {
}

fun StubOkHttpClient.newCallResponseBody(block: StubRequestBuilder.() -> Unit): StubResponse {
    val builder = StubRequestBuilder()
    builder.block()
    val uaText = if (builder.uaValue.isEmpty()) "default" else builder.uaValue
    Probe.record("http.url=" + builder.urlValue + ",ua=" + uaText)
    return StubResponse()
}

fun StubResponse.decompressed(): StubResponse = this

fun StubResponse.text(charset: String): String = Probe.httpResponse

val okHttpClient: StubOkHttpClient = StubOkHttpClient()
