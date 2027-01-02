package io.legado.app.utils

import io.legado.app.data.entities.SearchBook

/**
 * 边界替身：io.legado.app.utils 在本卡 5 个上游文件里用到的面：
 * GSON / GSON.fromJsonObject<Map<String,String>> / String?.isJson / Throwable.printOnDebug / stackTraceStr / LogUtils。
 * GSON 的 toJson 复刻上游 GSON 配置（setPrettyPrinting + disableHtmlEscaping、null 键省略、键序按声明）；
 * fromJsonObject<Map<String,String>> 用 MiniJson 解析，语义对齐 Gson：对象→Map（NUMBER/BOOLEAN 取串、null 跳过、嵌套值失败），
 * 非对象→失败。
 */
class GsonStub {
    fun toJson(value: Any?): String = pretty(value, 0)
}

val GSON = GsonStub()

inline fun <reified T> GsonStub.fromJsonObject(json: String?): Result<T> {
    if (json == null) return Result.failure(IllegalArgumentException("解析字符串为空"))
    return try {
        val parsed = MiniJson.parse(json)
        if (parsed !is Map<*, *>) throw IllegalArgumentException("not an object")
        val map = LinkedHashMap<String, String>()
        for ((k, v) in parsed) {
            val key = k.toString()
            when (v) {
                null -> {}
                is String -> map[key] = v
                is Number -> map[key] = v.toString()
                is Boolean -> map[key] = v.toString()
                else -> throw IllegalArgumentException("nested value")
            }
        }
        @Suppress("UNCHECKED_CAST")
        Result.success(map as T)
    } catch (e: Throwable) {
        Result.failure(e)
    }
}

fun String?.isJson(): Boolean {
    if (this == null) return false
    val s = this.trim()
    return (s.startsWith("{") && s.endsWith("}")) || (s.startsWith("[") && s.endsWith("]"))
}

fun Throwable.printOnDebug() {}

val Throwable.stackTraceStr: String
    get() = this.toString()

object LogUtils {
    fun e(tag: String, msg: String) {}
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

fun searchBookFields(b: SearchBook): List<Pair<String, Any?>> = listOf(
    "bookUrl" to b.bookUrl, "origin" to b.origin, "originName" to b.originName, "type" to b.type,
    "name" to b.name, "author" to b.author, "kind" to b.kind, "coverUrl" to b.coverUrl,
    "intro" to b.intro, "wordCount" to b.wordCount, "latestChapterTitle" to b.latestChapterTitle,
    "tocUrl" to b.tocUrl, "time" to b.time, "variable" to b.variable, "originOrder" to b.originOrder,
    "chapterWordCountText" to b.chapterWordCountText, "chapterWordCount" to b.chapterWordCount,
    "respondTime" to b.respondTime, "infoHtml" to b.infoHtml, "tocHtml" to b.tocHtml
)

private fun prettyFields(fields: List<Pair<String, Any?>>, depth: Int): String {
    val kept = fields.filter { it.second != null }
    if (kept.isEmpty()) return "{}"
    val pad = "  ".repeat(depth + 1)
    return "{\n" + kept.joinToString(",\n") { pad + quote(it.first) + ": " + pretty(it.second, depth + 1) } + "\n" + "  ".repeat(depth) + "}"
}

private fun prettyList(list: List<*>, depth: Int): String {
    if (list.isEmpty()) return "[]"
    val pad = "  ".repeat(depth + 1)
    return "[\n" + list.joinToString(",\n") { pad + pretty(it, depth + 1) } + "\n" + "  ".repeat(depth) + "]"
}

private fun pretty(value: Any?, depth: Int): String = when (value) {
    null -> "null"
    is String -> quote(value)
    is Boolean -> if (value) "true" else "false"
    is Number -> value.toString()
    is SearchBook -> prettyFields(searchBookFields(value), depth)
    is Map<*, *> -> prettyFields(value.entries.map { it.key.toString() to it.value }, depth)
    is List<*> -> prettyList(value, depth)
    else -> quote(value.toString())
}

/** 最小 JSON 解析器（对象/数组/字符串/数字/布尔/null；只服务 fromJsonObject 桩）。 */
object MiniJson {
    fun parse(text: String): Any? = Parser(text).parseDocument()

    private class Parser(val s: String) {
        var i = 0
        fun parseDocument(): Any? {
            val v = parseValue()
            skipWs()
            if (i != s.length) throw IllegalArgumentException("trailing garbage")
            return v
        }
        fun skipWs() { while (i < s.length && s[i].isWhitespace()) i++ }
        fun parseValue(): Any? {
            skipWs()
            if (i >= s.length) throw IllegalArgumentException("eof")
            return when (s[i]) {
                '{' -> parseObject()
                '[' -> parseArray()
                '"' -> parseString()
                't' -> { expect("true"); true }
                'f' -> { expect("false"); false }
                'n' -> { expect("null"); null }
                else -> parseNumber()
            }
        }
        fun expect(word: String) {
            if (!s.startsWith(word, i)) throw IllegalArgumentException("bad literal")
            i += word.length
        }
        fun parseObject(): Map<String, Any?> {
            val map = LinkedHashMap<String, Any?>()
            i++
            skipWs()
            if (i < s.length && s[i] == '}') { i++; return map }
            while (true) {
                skipWs()
                if (i >= s.length || s[i] != '"') throw IllegalArgumentException("expected key")
                val key = parseString()
                skipWs()
                if (i >= s.length || s[i] != ':') throw IllegalArgumentException("expected colon")
                i++
                map[key] = parseValue()
                skipWs()
                if (i >= s.length) throw IllegalArgumentException("eof in object")
                if (s[i] == ',') { i++; continue }
                if (s[i] == '}') { i++; return map }
                throw IllegalArgumentException("expected , or }")
            }
        }
        fun parseArray(): List<Any?> {
            val list = mutableListOf<Any?>()
            i++
            skipWs()
            if (i < s.length && s[i] == ']') { i++; return list }
            while (true) {
                list.add(parseValue())
                skipWs()
                if (i >= s.length) throw IllegalArgumentException("eof in array")
                if (s[i] == ',') { i++; continue }
                if (s[i] == ']') { i++; return list }
                throw IllegalArgumentException("expected , or ]")
            }
        }
        fun parseString(): String {
            i++
            val sb = StringBuilder()
            while (i < s.length) {
                val c = s[i]
                i++
                if (c == '"') return sb.toString()
                if (c == '\\') {
                    if (i >= s.length) throw IllegalArgumentException("bad escape")
                    val e = s[i]
                    i++
                    when (e) {
                        '"' -> sb.append('"')
                        '\\' -> sb.append('\\')
                        '/' -> sb.append('/')
                        'b' -> sb.append('\b')
                        'f' -> sb.append('\u000C')
                        'n' -> sb.append('\n')
                        'r' -> sb.append('\r')
                        't' -> sb.append('\t')
                        'u' -> {
                            if (i + 4 > s.length) throw IllegalArgumentException("bad unicode")
                            sb.append(s.substring(i, i + 4).toInt(16).toChar())
                            i += 4
                        }
                        else -> throw IllegalArgumentException("bad escape")
                    }
                } else {
                    sb.append(c)
                }
            }
            throw IllegalArgumentException("unterminated string")
        }
        fun parseNumber(): Number {
            val start = i
            while (i < s.length && (s[i].isDigit() || s[i] == '-' || s[i] == '+' || s[i] == '.' || s[i] == 'e' || s[i] == 'E')) i++
            val token = s.substring(start, i)
            if (token.isEmpty()) throw IllegalArgumentException("bad number")
            return if (token.contains('.') || token.contains('e') || token.contains('E')) token.toDouble() else token.toLong()
        }
    }
}
