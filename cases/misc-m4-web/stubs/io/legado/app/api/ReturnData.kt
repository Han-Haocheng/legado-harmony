package io.legado.app.api

/** 边界替身：上游 api/ReturnData.kt（isSuccess / errorMsg / data + 两个链式 setter）。 */
class ReturnData {
    var isSuccess: Boolean = false
    var errorMsg: String = "未知错误,请联系开发者!"
    var data: Any? = null

    fun setErrorMsg(errorMsg: String): ReturnData {
        this.isSuccess = false
        this.errorMsg = errorMsg
        return this
    }

    fun setData(data: Any): ReturnData {
        this.isSuccess = true
        this.errorMsg = ""
        this.data = data
        return this
    }
}

/**
 * harness 侧的 ReturnData JSON 序列化（上游 Ktor ContentNegotiation + 默认 Gson：compact、null 键省略、
 * 键序 isSuccess/errorMsg/data）。与产品 KtorServer.respondReturnData 的 JSON 契约独立实现、逐字节对拍。
 */
object KtorJson {
    fun returnDataToJson(rd: ReturnData): String {
        val sb = StringBuilder()
        sb.append("{\"isSuccess\":").append(if (rd.isSuccess) "true" else "false")
        sb.append(",\"errorMsg\":").append(quote(rd.errorMsg))
        if (rd.data != null) sb.append(",\"data\":").append(value(rd.data))
        sb.append("}")
        return sb.toString()
    }

    fun value(v: Any?): String = when (v) {
        null -> "null"
        is String -> quote(v)
        is Boolean -> if (v) "true" else "false"
        is Number -> v.toString()
        is List<*> -> v.joinToString(",", "[", "]") { value(it) }
        is Map<*, *> -> v.entries.joinToString(",", "{", "}") { quote(it.key.toString()) + ":" + value(it.value) }
        else -> quote(v.toString())
    }

    fun quote(s: String): String {
        val sb = StringBuilder("\"")
        for (c in s) {
            when (c) {
                '"' -> sb.append("\\\"")
                '\\' -> sb.append("\\\\")
                '\b' -> sb.append("\\b")
                '\u000C' -> sb.append("\\f")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\t' -> sb.append("\\t")
                else -> if (c.code < 0x20) sb.append("\\u%04x".format(c.code)) else sb.append(c)
            }
        }
        sb.append("\"")
        return sb.toString()
    }
}
