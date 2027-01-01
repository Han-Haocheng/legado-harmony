package io.legado.app.utils

import com.google.gson.stream.JsonWriter
import java.lang.reflect.Type

/**
 * 边界替身：上游 io.legado.app.utils.GSON（GsonExtensions.kt:42）。
 *
 * 真实 GSON = GsonBuilder().disableHtmlEscaping().setPrettyPrinting() 且 serializeNulls 默认 false。
 * 共享 gson stub 不实现 serializeNulls=false（Map 里的 null 会写成 "intro": null），
 * 故这里用最小桥接对齐真实 GSON 在本用例用到的两路：
 *  - toJson(value): String —— ExportBookshelf.exportToJson 的 List<Map<String,String?>>，两空格 pretty；
 *  - toJson(value, type, writer) —— ExportBookshelf.exportToUri/File 逐项写 JsonWriter，null 值跳过键。
 */
class GsonBridge {
    fun toJson(value: Any?): String {
        val sb = StringBuilder()
        appendPretty(value, sb, 0)
        return sb.toString()
    }

    fun toJson(value: Any?, type: Type, writer: JsonWriter) {
        if (value is Map<*, *>) {
            writer.beginObject()
            for ((k, v) in value) {
                if (v == null) continue
                writer.name(k.toString())
                when (v) {
                    is String -> writer.value(v)
                    is Number -> writer.value(v)
                    is Boolean -> writer.value(v)
                    else -> writer.value(v.toString())
                }
            }
            writer.endObject()
        } else {
            throw IllegalArgumentException("unsupported GSON bridge toJson type")
        }
    }

    private fun appendPretty(value: Any?, sb: StringBuilder, depth: Int) {
        when (value) {
            null -> sb.append("null")
            is String -> sb.append(quote(value))
            is Number, is Boolean -> sb.append(value.toString())
            is Map<*, *> -> {
                val entries = value.entries.filter { it.value != null }
                if (entries.isEmpty()) {
                    sb.append("{}")
                } else {
                    sb.append('{')
                    entries.forEachIndexed { index, entry ->
                        if (index > 0) sb.append(',')
                        sb.append('\n')
                        indent(sb, depth + 1)
                        sb.append(quote(entry.key.toString())).append(": ")
                        appendPretty(entry.value, sb, depth + 1)
                    }
                    sb.append('\n')
                    indent(sb, depth)
                    sb.append('}')
                }
            }
            is List<*> -> {
                if (value.isEmpty()) {
                    sb.append("[]")
                } else {
                    sb.append('[')
                    value.forEachIndexed { index, item ->
                        if (index > 0) sb.append(',')
                        sb.append('\n')
                        indent(sb, depth + 1)
                        appendPretty(item, sb, depth + 1)
                    }
                    sb.append('\n')
                    indent(sb, depth)
                    sb.append(']')
                }
            }
            else -> throw IllegalArgumentException("unsupported GSON bridge value: " + value::class.java.name)
        }
    }

    private fun indent(sb: StringBuilder, depth: Int) {
        repeat(depth) { sb.append("  ") }
    }

    private fun quote(value: String): String {
        val sb = StringBuilder("\"")
        for (c in value) {
            when (c) {
                '"' -> sb.append("\\\"")
                '\\' -> sb.append("\\\\")
                '\t' -> sb.append("\\t")
                '\b' -> sb.append("\\b")
                '\n' -> sb.append("\\n")
                '\r' -> sb.append("\\r")
                '\u000C' -> sb.append("\\f")
                else -> if (c.code < 0x20 || c == '\u2028' || c == '\u2029') {
                    sb.append("\\u").append("%04x".format(c.code))
                } else {
                    sb.append(c)
                }
            }
        }
        sb.append('"')
        return sb.toString()
    }
}

val GSON: GsonBridge = GsonBridge()
