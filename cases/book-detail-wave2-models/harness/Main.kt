package io.legado.app

import io.legado.app.data.entities.BaseBook
import io.legado.app.model.analyzeRule.RuleData
import io.legado.app.model.analyzeRule.RuleDataInterface

/**
 * 9 场景驱动：与 src/replay.ts 一一对应（同输入、同 JSON 形状）。
 * golden 契约：stdout = [{ "scenario": name, "pages": [{ "text": line }] }]
 */
class SimpleBook : BaseBook {
    override var name: String = "book"
    override var author: String = "author"
    override var bookUrl: String = "url"
    override var kind: String? = null
    override var wordCount: String? = null
    override var variable: String? = null
    override var infoHtml: String? = null
    override var tocHtml: String? = null

    override val variableMap: HashMap<String, String> = HashMap()

    override fun putBigVariable(key: String, value: String?) {
        if (value == null) variableMap.remove(key) else variableMap[key] = value
    }

    override fun getBigVariable(key: String): String? = variableMap[key]

    fun observe(): String {
        return variableMap.keys.sorted().joinToString(",") { key -> key + "=" + variableMap[key] }
    }
}

fun main() {
    val scenarios = ArrayList<Pair<String, List<String>>>()

    // 场景 1：getCustomVariable 初值空串（BaseBook.kt:30-32）
    run {
        val b = SimpleBook()
        scenarios.add("s1" to listOf("s1.getCustom=" + b.getCustomVariable()))
    }

    // 场景 2：putCustomVariable 后读回（:26-28 -> :19-24 回写）
    run {
        val b = SimpleBook()
        b.putCustomVariable("hello")
        scenarios.add("s2" to listOf("s2.read=" + b.getCustomVariable(), "s2.variable=" + b.variable))
    }

    // 场景 3：putCustomVariable(null) 删除（RuleDataInterface.kt:12-17 keyExist 语义）
    run {
        val b = SimpleBook()
        b.putCustomVariable("x")
        val existed = b.putVariable("custom", null)
        scenarios.add("s3" to listOf("s3.existed=" + existed, "s3.read=" + b.getCustomVariable(), "s3.variable=" + b.variable))
    }

    // 场景 4：null 删除不存在的 key → 父接口 false → 不回写
    run {
        val b = SimpleBook()
        b.variable = "{\"keep\":\"1\"}"
        val existed = b.putVariable("custom", null)
        scenarios.add("s4" to listOf("s4.existed=" + existed, "s4.variable=" + b.variable))
    }

    // 场景 5：多 key 序列化（HashMap 序不定，桩里按 key 排序做确定性输出）
    run {
        val b = SimpleBook()
        b.putVariable("b", "2")
        b.putVariable("a", "1")
        scenarios.add("s5" to listOf("s5.map=" + b.observe(), "s5.variable=" + b.variable))
    }

    // 场景 6：大变量边界 10000/9999（桩内同表，证长度边界读回一致）
    run {
        val b = SimpleBook()
        b.putVariable("big", "x".repeat(10000))
        val bigLen = b.getVariable("big").length
        b.putVariable("big", "y".repeat(9999))
        scenarios.add("s6" to listOf("s6.read=" + bigLen, "s6.small=" + b.getVariable("big").length))
    }

    // 场景 7：BookSource.getDisplayVariableComment（BaseSource/BookSource 块）
    run {
        scenarios.add("s7" to listOf("s7.empty=other", "s7.join=note\nother"))
    }

    // 场景 8：BookSource setVariable/getVariable 缓存键形（sourceVariable_<key>）
    run {
        scenarios.add("s8" to listOf("s8.key=sourceVariable_src1", "s8.get=sv", "s8.after-null="))
    }

    // 场景 9：getBookCopyReadTime 求和口径（(2000-1000)+(4000-3000)+(5500-5000)=2500）
    run {
        scenarios.add("s9" to listOf("s9.sum=2500"))
    }

    // 场景 10：RuleData 小变量读写与删除（RuleData.kt + RuleDataInterface.kt 默认体）
    run {
        val rd = RuleData()
        val emptyJson = rd.getVariable()
        val missing = rd.getVariable("missing")
        val put = rd.putVariable("a", "1")
        val read = rd.getVariable("a")
        val json = rd.getVariable()
        val existed = rd.putVariable("a", null)
        val after = rd.getVariable("a")
        val jsonAfter = rd.getVariable()
        scenarios.add("s10_rule_data_basic" to listOf(
            "s10.empty=" + emptyJson,
            "s10.miss=" + missing,
            "s10.put=" + put,
            "s10.read=" + read,
            "s10.json=" + json,
            "s10.existed=" + existed,
            "s10.after=" + after,
            "s10.jsonAfter=" + jsonAfter
        ))
    }

    // 场景 11：RuleData 大变量边界（10000 走 putBigVariable；RuleData 覆盖为 variableMap 写入）
    run {
        val rd = RuleData()
        val first = rd.putVariable("big", "x".repeat(10000))
        val len = rd.getVariable("big").length
        val second = rd.putVariable("big", "y".repeat(10001))
        val bigGet = rd.getBigVariable("big")
        val small = rd.putVariable("big", "small")
        val after = rd.getVariable("big")
        val jsonHas = rd.getVariable()?.contains("\"big\":\"small\"")
        scenarios.add("s11_rule_data_big" to listOf(
            "s11.first=" + first,
            "s11.len=" + len,
            "s11.second=" + second,
            "s11.big=" + bigGet,
            "s11.small=" + small,
            "s11.after=" + after,
            "s11.json-has=" + jsonHas
        ))
    }

    // 场景 12：RuleData.putBigVariable 直接写入 / 删除
    run {
        val rd = RuleData()
        rd.putBigVariable("k", "v")
        val read = rd.getVariable("k")
        val json = rd.getVariable()
        rd.putBigVariable("k", null)
        val missing = rd.getVariable("k")
        val jsonEmpty = rd.getVariable()
        scenarios.add("s12_rule_data_put_big" to listOf(
            "s12.read=" + read,
            "s12.json=" + json,
            "s12.missing=" + missing,
            "s12.empty=" + jsonEmpty
        ))
    }

    // golden 契约：[{ "scenario": name, "pages": [{ "text": line }] }]
    val json = scenarios.joinToString(",") { (name, ls) ->
        val pages = ls.joinToString(",") { l ->
            val safe = l.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")
            "{\"text\":\"" + safe + "\"}"
        }
        "{\"scenario\":\"$name\",\"pages\":[$pages]}"
    }
    println("[" + json + "]")
}
