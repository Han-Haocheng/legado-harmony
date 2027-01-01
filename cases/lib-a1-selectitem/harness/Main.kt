package io.legado.app.lib.dialogs

import java.lang.reflect.Modifier

/**
 * lib 批 A1 的 JVM golden harness —— 只产证据，不含被测逻辑。
 *
 * 被测文件（上游 pin 2e2c63c3 真身）：app/src/main/java/io/legado/app/lib/dialogs/SelectItem.kt
 * （data class SelectItem<T>(val title: String, val value: T) { override fun toString(): String = title }）。
 * 场景 9 个（s01–s09），每场景多行；行文本全部 ASCII（esc 把 >=0x7f 的 code unit 转 \uXXXX），
 * 与 src/scenarios.ts 逐行同构。
 */
object Main {
    private val scenarios = LinkedHashMap<String, MutableList<String>>()

    private fun rec(scenario: String, row: String) {
        scenarios.getOrPut(scenario) { mutableListOf() }.add(row)
    }

    private fun hex4(code: Int): String {
        val h = Integer.toHexString(code)
        return "0".repeat(4 - h.length) + h
    }

    /** 行文本/JSON 字符串统一的 ASCII 转义：\ → \\，" → \"，<0x20 或 >=0x7f 的 code unit → \uXXXX。 */
    private fun esc(s: String): String {
        val out = StringBuilder()
        for (c in s) {
            val code = c.code
            when {
                code == 0x5c -> out.append("\\\\")
                code == 0x22 -> out.append("\\\"")
                code < 0x20 || code >= 0x7f -> out.append("\\u").append(hex4(code))
                else -> out.append(c)
            }
        }
        return out.toString()
    }

    private fun show(s: String): String = "[" + esc(s) + "]"

    private fun fieldsOf(obj: Any): List<java.lang.reflect.Field> {
        val fields = obj.javaClass.declaredFields.filter { f ->
            !f.isSynthetic && !Modifier.isStatic(f.modifiers)
        }
        for (f in fields) {
            f.setAccessible(true)
        }
        return fields
    }

    private fun jsonValue(v: Any?): String = when (v) {
        null -> "null"
        is String -> "\"" + esc(v) + "\""
        is Number, is Boolean -> v.toString()
        else -> "\"" + esc(v.toString()) + "\""
    }

    private fun fieldNames(obj: Any): String = fieldsOf(obj).joinToString(",") { it.name }

    /** 按声明字段顺序序列化为 JSON 形状（键名/键序取被测类真实字段，不硬编码）。 */
    private fun jsonShape(obj: Any): String {
        val parts = fieldsOf(obj).map { f -> "\"" + esc(f.name) + "\":" + jsonValue(f.get(obj)) }
        return "{" + parts.joinToString(",") + "}"
    }

    private fun describe(item: SelectItem<*>): String {
        return "fields=" + fieldNames(item) + "|title=" + show(item.title) +
            "|value=" + jsonValue(item.value) + "|toString=" + show(item.toString()) +
            "|template=" + show("$item")
    }

    private fun render(): String {
        val sb = StringBuilder("[")
        var first = true
        for ((name, rows) in scenarios) {
            if (!first) sb.append(',')
            first = false
            sb.append("{\"scenario\":\"").append(esc(name)).append("\",\"pages\":[")
            var i = 0
            for (row in rows) {
                if (i > 0) sb.append(',')
                i++
                sb.append("{\"text\":\"").append(esc(row)).append("\"}")
            }
            sb.append("]}")
        }
        sb.append(']')
        return sb.toString()
    }

    @JvmStatic
    fun main(args: Array<String>) {
        // s01 String value：字段 / toString / 字符串模板
        run {
            val item = SelectItem("引擎 A", "engine-a")
            rec("s01_string_value", "c01=" + describe(item))
            rec("s01_string_value", "c02=json=" + jsonShape(item))
        }
        // s02 Int value
        run {
            val a = SelectItem("音色 1", 42)
            rec("s02_int_value", "c01=" + describe(a))
            rec("s02_int_value", "c02=" + describe(SelectItem("zero", 0)))
            rec("s02_int_value", "c03=" + describe(SelectItem("neg", -7)))
            rec("s02_int_value", "c04=json=" + jsonShape(a))
        }
        // s03 可空 value
        run {
            val n = SelectItem<String?>("无值", null)
            rec("s03_nullable_value", "c01=" + describe(n))
            rec("s03_nullable_value", "c02=json=" + jsonShape(n))
            rec("s03_nullable_value", "c03=" + describe(SelectItem<String?>("empty-str", "")))
        }
        // s04 title 边界：空串/空白/换行/制表/回车换行
        run {
            rec("s04_title_edges", "c01=" + describe(SelectItem("", "v0")))
            rec("s04_title_edges", "c02=" + describe(SelectItem(" ", "v1")))
            rec("s04_title_edges", "c03=" + describe(SelectItem("  padded  ", "v2")))
            rec("s04_title_edges", "c04=" + describe(SelectItem("line\nbreak", "v3")))
            rec("s04_title_edges", "c05=" + describe(SelectItem("tab\there", "v4")))
            rec("s04_title_edges", "c06=" + describe(SelectItem("\r\n", "v5")))
        }
        // s05 Unicode / 转义字符 title
        run {
            rec("s05_unicode_title", "c01=" + describe(SelectItem("中文标题", "u1")))
            rec("s05_unicode_title", "c02=" + describe(SelectItem("emoji \uD83D\uDE00 title", "u2")))
            rec("s05_unicode_title", "c03=" + describe(SelectItem("A\u0000B", "u3")))
            rec("s05_unicode_title", "c04=" + describe(SelectItem("q\"b\\s", "u4")))
            rec("s05_unicode_title", "c05=" + describe(SelectItem("ascii-only", "u5")))
        }
        // s06 JSON 形状（字段名 title/value 与声明序）
        run {
            rec("s06_json_shape", "c01=" + jsonShape(SelectItem("引擎 A", "engine-a")))
            rec("s06_json_shape", "c02=" + jsonShape(SelectItem("音色 1", 42)))
            rec("s06_json_shape", "c03=" + jsonShape(SelectItem<String?>("无值", null)))
            rec("s06_json_shape", "c04=" + jsonShape(SelectItem("q\"b\\s", "line\nbreak")))
            rec("s06_json_shape", "c05=" + jsonShape(SelectItem("bool", true)))
            rec("s06_json_shape", "c06=fields=" + fieldNames(SelectItem("n", "v")))
        }
        // s07 toString 在字符串转换中的行为
        run {
            val item = SelectItem("标题", "v")
            rec("s07_string_conversion", "c01=eq=" + (item.toString() == item.title))
            rec("s07_string_conversion", "c02=call=[" + esc(item.toString()) + "]")
            rec("s07_string_conversion", "c03=template=[" + esc("$item") + "]")
            rec("s07_string_conversion", "c04=concat=[" + esc("prefix:" + item) + "]")
        }
        // s08 value 引用保持（泛型 T 原样保存，不做拷贝）
        run {
            val list = mutableListOf("a", "b")
            val item = SelectItem("list", list)
            rec("s08_value_identity", "c01=identity=" + (item.value === list))
            rec("s08_value_identity", "c02=lenBefore=" + item.value.size)
            list.add("c")
            rec("s08_value_identity", "c03=lenAfter=" + item.value.size)
            rec("s08_value_identity", "c04=titleAfter=[" + esc(item.toString()) + "]")
            rec("s08_value_identity", "c05=valueLen=" + item.value.size)
        }
        // s09 实例独立性
        run {
            val a = SelectItem("same", "v")
            val b = SelectItem("same", "v")
            val c = SelectItem("other", "w")
            rec("s09_instances", "c01=sameRef=" + (a === b))
            rec("s09_instances", "c02=a=[" + esc(a.toString()) + "]|b=[" + esc(b.toString()) + "]|c=[" + esc(c.toString()) + "]")
            rec("s09_instances", "c03=aTitle=[" + esc(a.title) + "]|aValue=[" + esc(a.value.toString()) + "]|cTitle=[" + esc(c.title) + "]|cValue=[" + esc(c.value.toString()) + "]")
        }
        println(render())
    }
}
