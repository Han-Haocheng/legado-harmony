package io.legado.app.model.analyzeRule

import io.legado.app.data.entities.BookSource
import java.io.ByteArrayInputStream
import java.io.IOException
import java.io.InputStream
import java.util.Base64
import kotlin.coroutines.CoroutineContext

/** [case-glue] 边界替身：AnalyzeUrl 抓取面（data: URI 本地解码；http 走 fixtures 注册表并计网络请求）。 */
class StubResponse(val code: Int, val bodyBytes: ByteArray) {
    val isSuccessful: Boolean get() = code in 200..299
    val body: StubBody get() = StubBody(bodyBytes)
    fun close() {}
}

class StubBody(val bytes: ByteArray) {
    fun byteStream(): InputStream = ByteArrayInputStream(bytes)
}

object AnalyzeUrlFixtures {
    val networkBodies = HashMap<String, ByteArray>()
    val responseCodes = HashMap<String, Int>()
    var networkFetches = 0
    fun reset() {
        networkBodies.clear()
        responseCodes.clear()
        networkFetches = 0
    }
    fun decodeDataUri(url: String): ByteArray? {
        if (!url.startsWith("data:", true)) return null
        val comma = url.indexOf(',')
        if (comma < 0) return null
        val meta = url.substring(5, comma)
        val payload = url.substring(comma + 1)
        return if (meta.contains(";base64")) {
            Base64.getDecoder().decode(payload)
        } else {
            payload.toByteArray(Charsets.UTF_8)
        }
    }
    fun bytesFor(url: String): ByteArray {
        val data = decodeDataUri(url)
        if (data != null) return data
        networkFetches++
        return networkBodies[url] ?: throw IOException("no fixture for " + url)
    }
}

class AnalyzeUrl(val url: String, val source: BookSource? = null, val coroutineContext: CoroutineContext? = null) {
    val urlNoQuery: String get() = url.substringBefore("?")
    suspend fun getInputStreamAwait(): InputStream = ByteArrayInputStream(AnalyzeUrlFixtures.bytesFor(url))
    suspend fun getResponseAwait(): StubResponse {
        val code = AnalyzeUrlFixtures.responseCodes[url] ?: 200
        AnalyzeUrlFixtures.networkFetches++
        val body = AnalyzeUrlFixtures.networkBodies[url] ?: ByteArray(0)
        return StubResponse(code, body)
    }
}

/** [case-glue] 边界替身：CustomUrl(url).getUrl()（仅剥离 `,{...}` 选项段）。 */
class CustomUrl(url: String) {
    private val mUrl: String = Regex("[ \\t\\n\\u000B\\f\\r]*,[ \\t\\n\\u000B\\f\\r]*(?=\\{)").find(url)
        ?.let { url.substring(0, it.range.first) } ?: url
    fun getUrl(): String = mUrl
}
