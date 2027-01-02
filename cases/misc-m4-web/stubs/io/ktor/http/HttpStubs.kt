package io.ktor.http

/** 边界替身：io.ktor.http 的 Parameters / HttpHeaders / HttpMethod / ContentType / HttpStatusCode。 */
class Parameters(val values: Map<String, List<String>>) {
    fun entries(): Set<Map.Entry<String, List<String>>> = values.entries
}

object HttpHeaders {
    val ContentType: String = "Content-Type"
}

class HttpMethod(val value: String) {
    companion object {
        val Options: HttpMethod = HttpMethod("OPTIONS")
        val Get: HttpMethod = HttpMethod("GET")
        val Post: HttpMethod = HttpMethod("POST")
    }
}

class ContentType(val value: String) {
    override fun toString(): String = value

    class ImageTypes {
        val PNG: ContentType = ContentType("image/png")
    }

    companion object {
        val Image: ImageTypes = ImageTypes()
        fun parse(text: String): ContentType = ContentType(text)
    }
}

class HttpStatusCode(val code: Int) {
    companion object {
        val OK: HttpStatusCode = HttpStatusCode(200)
        val BadRequest: HttpStatusCode = HttpStatusCode(400)
        val NotFound: HttpStatusCode = HttpStatusCode(404)
    }
}
