import io.legado.app.domain.model.AiMessagePart
import io.legado.app.domain.model.AiMessagePartJson
import io.legado.app.domain.model.AiToolApprovalState
import io.legado.app.domain.model.executableToolCalls
import io.legado.app.domain.model.pendingToolCalls
import io.legado.app.domain.model.reasoningContent
import io.legado.app.domain.model.textContent
import io.legado.app.domain.model.toolParts

// ai-message-parts 的 Kotlin 侧 harness：10 个确定性场景，输出 [{scenario, pages:[{text}]}]。
// 依赖真实 kotlinx.serialization-json 1.11.0（上游版本），不走替身。

private val records = mutableListOf<String>() to mutableListOf<List<String>>()

private fun rec(name: String, lines: List<String>) {
    records.first.add(name)
    records.second.add(lines)
}

private fun esc(s: String): String {
    val sb = StringBuilder()
    for (ch in s) {
        when (ch) {
            '"' -> sb.append("\\\"")
            '\\' -> sb.append("\\\\")
            '\n' -> sb.append("\\n")
            '\r' -> sb.append("\\r")
            '\t' -> sb.append("\\t")
            else -> {
                if (ch < ' ') {
                    sb.append("\\u").append(ch.code.toString(16).padStart(4, '0'))
                } else {
                    sb.append(ch)
                }
            }
        }
    }
    return sb.toString()
}

private fun repr(s: String?): String = if (s == null) "null" else "\"" + esc(s) + "\""
private fun repr(b: Boolean): String = if (b) "true" else "false"
private fun num(v: Int): String = v.toString()

private fun typeName(part: AiMessagePart): String = when (part) {
    is AiMessagePart.Text -> "Text"
    is AiMessagePart.Reasoning -> "Reasoning"
    is AiMessagePart.Tool -> "Tool"
    is AiMessagePart.BookResult -> "BookResult"
    is AiMessagePart.ToolCall -> "ToolCall"
    is AiMessagePart.ToolResult -> "ToolResult"
}

private fun norm(json: String): String = AiMessagePartJson.encode(AiMessagePartJson.decode(json))

private fun one(part: AiMessagePart): List<AiMessagePart> = listOf(part)

private fun toolDefaults(part: AiMessagePart): String {
    val t = part as AiMessagePart.Tool
    return "output=" + repr(t.output) + " approvalState=" + t.approvalState.name +
        " rawType=" + repr(t.rawType) + " metadata=" + repr(t.metadata)
}

@Suppress("DEPRECATION")
fun main() {
    // s01 空消息
    run {
        val empty: List<AiMessagePart> = emptyList()
        rec("s01-empty-message", listOf(
            "parts.size=" + num(empty.size),
            "textContent=" + repr(empty.textContent()),
            "reasoningContent=" + repr(empty.reasoningContent()),
            "toolParts.size=" + num(empty.toolParts().size),
            "pending.size=" + num(empty.pendingToolCalls().size),
            "executable.size=" + num(empty.executableToolCalls().size),
            "encode=" + repr(AiMessagePartJson.encode(empty)),
            "decode.empty.size=" + num(AiMessagePartJson.decode("").size),
            "decode.blank.size=" + num(AiMessagePartJson.decode("   ").size),
            "decode.blankLines.size=" + num(AiMessagePartJson.decode("\n\t ").size),
            "decode.emptyArray.size=" + num(AiMessagePartJson.decode("[]").size)
        ))
    }
    // s02 纯文本
    run {
        val p: List<AiMessagePart> = one(AiMessagePart.Text("hello"))
        val enc = AiMessagePartJson.encode(p)
        val dec = AiMessagePartJson.decode(enc)
        val first = if (dec.isEmpty()) null else dec[0]
        rec("s02-text-only", listOf(
            "textContent=" + repr(p.textContent()),
            "reasoningContent=" + repr(p.reasoningContent()),
            "toolParts.size=" + num(p.toolParts().size),
            "encode=" + repr(enc),
            "decode.size=" + num(dec.size),
            "decode.type=" + repr(if (first == null) "" else typeName(first)),
            "decode.text=" + repr(if (first is AiMessagePart.Text) first.text else null),
            "roundTripEquals=" + repr(p == dec),
            "blankOnly.textContent=" + repr(one(AiMessagePart.Text("   ")).textContent()),
            "emptyText.textContent=" + repr(one(AiMessagePart.Text("")).textContent()),
            "emptyText.encode=" + repr(AiMessagePartJson.encode(one(AiMessagePart.Text(""))))
        ))
    }
    // s03 多 part 顺序
    run {
        val p: List<AiMessagePart> = listOf(
            AiMessagePart.Text("A"),
            AiMessagePart.Reasoning("R"),
            AiMessagePart.Tool(toolCallId = "call-1", toolName = "search", input = "{\"q\":\"x\"}"),
            AiMessagePart.Text("B"),
            AiMessagePart.BookResult(bookUrl = "book://1", name = "N", author = "Au")
        )
        val enc = AiMessagePartJson.encode(p)
        val dec = AiMessagePartJson.decode(enc)
        val tools = p.toolParts()
        rec("s03-multi-part-order", listOf(
            "textContent=" + repr(p.textContent()),
            "reasoningContent=" + repr(p.reasoningContent()),
            "toolParts.size=" + num(tools.size),
            "toolParts.first.toolCallId=" + repr(if (tools.isEmpty()) null else tools[0].toolCallId),
            "toolParts.first.input=" + repr(if (tools.isEmpty()) null else tools[0].input),
            "encode=" + repr(enc),
            "decode.types=" + repr(dec.joinToString(",") { typeName(it) }),
            "roundTripEquals=" + repr(p == dec)
        ))
    }
    // s04 part 类型边界（6 个子类型的 tag 与默认值）
    run {
        val text = AiMessagePart.Text("t")
        val reasoning = AiMessagePart.Reasoning("r")
        val tool = AiMessagePart.Tool(toolCallId = "c", toolName = "n", input = "i")
        val bookResult = AiMessagePart.BookResult(bookUrl = "u", name = "nb", author = "au")
        val toolCall = AiMessagePart.ToolCall(id = "lc", name = "ln", arguments = "la")
        val toolResult = AiMessagePart.ToolResult(callId = "lc", name = "ln", content = "lres")
        val br = bookResult
        rec("s04-part-type-boundary", listOf(
            "encode.Text=" + repr(AiMessagePartJson.encode(one(text))),
            "encode.Reasoning=" + repr(AiMessagePartJson.encode(one(reasoning))),
            "encode.Tool=" + repr(AiMessagePartJson.encode(one(tool))),
            "encode.BookResult=" + repr(AiMessagePartJson.encode(one(bookResult))),
            "encode.ToolCall=" + repr(AiMessagePartJson.encode(one(toolCall))),
            "encode.ToolResult=" + repr(AiMessagePartJson.encode(one(toolResult))),
            "decode.Text=" + repr(typeName(AiMessagePartJson.decode(AiMessagePartJson.encode(one(text)))[0])),
            "decode.ToolResult=" + repr(typeName(AiMessagePartJson.decode(AiMessagePartJson.encode(one(toolResult)))[0])),
            "tool.defaults=" + toolDefaults(tool),
            "bookResult.defaults=" + repr(br.origin) + " " + repr(br.coverPath) + " " +
                repr(br.latestChapterTitle) + " " + repr(br.currentChapterTitle) + " " + repr(br.intro),
            "bookResult.textContent=" + repr(one(bookResult).textContent())
        ))
    }
    // s05 重复 part
    run {
        val p: List<AiMessagePart> = listOf(
            AiMessagePart.Text("dup"), AiMessagePart.Text("dup"),
            AiMessagePart.Reasoning("d"), AiMessagePart.Reasoning("d")
        )
        val dec = AiMessagePartJson.decode(AiMessagePartJson.encode(p))
        val a: AiMessagePart = AiMessagePart.Text("dup")
        val b: AiMessagePart = AiMessagePart.Reasoning("dup")
        rec("s05-duplicate-parts", listOf(
            "textContent=" + repr(p.textContent()),
            "reasoningContent=" + repr(p.reasoningContent()),
            "color.encode=" + repr(AiMessagePartJson.encode(p)),
            "decode.size=" + num(dec.size),
            "roundTripEquals=" + repr(p == dec),
            "eq.sameText=" + repr(AiMessagePart.Text("dup") == AiMessagePart.Text("dup")),
            "eq.sameTextHash=" + repr(AiMessagePart.Text("dup").hashCode() == AiMessagePart.Text("dup").hashCode()),
            "eq.crossType=" + repr(a == b),
            "eq.sameTool=" + repr(AiMessagePart.Tool("c", "n", "i") == AiMessagePart.Tool("c", "n", "i")),
            "eq.toolOutputDiff=" + repr(AiMessagePart.Tool("c", "n", "i") == AiMessagePart.Tool("c", "n", "i", "o")),
            "eq.bookResultNullVsEmpty=" + repr(
                AiMessagePart.BookResult("u", "n", "a") == AiMessagePart.BookResult("u", "n", "a", origin = "")
            )
        ))
    }
    // s06 超长 part
    run {
        val long = buildString {
            var i = 0
            while (i < 5000) {
                append(('a'.code + i % 26).toChar())
                i++
            }
        }
        val p: List<AiMessagePart> = listOf(AiMessagePart.Text(long), AiMessagePart.Reasoning(long))
        val enc = AiMessagePartJson.encode(p)
        val dec = AiMessagePartJson.decode(enc)
        val padded = one(AiMessagePart.Text(" \t " + long + "  "))
        val padDec = AiMessagePartJson.decode(AiMessagePartJson.encode(padded))
        rec("s06-long-part", listOf(
            "text.length=" + num(p.textContent().length),
            "reasoning.length=" + num((p.reasoningContent() ?: "").length),
            "encode.length=" + num(enc.length),
            "decode.size=" + num(dec.size),
            "roundTripEquals=" + repr(p == dec),
            "padded.textContent.length=" + num(padded.textContent().length),
            "padded.roundTripEquals=" + repr(padded.textContent() == long),
            "padded.decode.length=" + num(if (padDec.isEmpty()) 0 else (padDec[0] as AiMessagePart.Text).text.length)
        ))
    }
    // s07 null 与空串区别
    run {
        val pendingEmpty = one(AiMessagePart.Tool("c", "n", "i", output = "", approvalState = AiToolApprovalState.PENDING))
        val pendingBlank = one(AiMessagePart.Tool("c", "n", "i", output = "  ", approvalState = AiToolApprovalState.PENDING))
        val autoEmpty = one(AiMessagePart.Tool("c", "n", "i", output = ""))
        val approvedDash = one(
            AiMessagePart.Tool("c", "n", "i", output = "-", approvalState = AiToolApprovalState.APPROVED)
        )
        rec("s07-null-vs-empty", listOf(
            "reasoning.empty=" + repr(one(AiMessagePart.Reasoning("")).reasoningContent()),
            "reasoning.blank=" + repr(one(AiMessagePart.Reasoning(" \t")).reasoningContent()),
            "reasoning.trimmed=" + repr(one(AiMessagePart.Reasoning("  r  ")).reasoningContent()),
            "text.empty=" + repr(one(AiMessagePart.Text("")).textContent()),
            "tool.outputEmpty.pending=" + num(pendingEmpty.pendingToolCalls().size),
            "tool.outputBlank.pending=" + num(pendingBlank.pendingToolCalls().size),
            "tool.outputEmpty.autoExecutable=" + num(autoEmpty.executableToolCalls().size),
            "tool.outputDash.approvedExecutable=" + num(approvedDash.executableToolCalls().size),
            "encode.metadataNull=" + repr(AiMessagePartJson.encode(one(AiMessagePart.Tool("c", "n", "i")))),
            "encode.metadataEmpty=" + repr(AiMessagePartJson.encode(one(AiMessagePart.Tool("c", "n", "i", metadata = "")))),
            "encode.bookResultNulls=" + repr(AiMessagePartJson.encode(one(AiMessagePart.BookResult("u", "n", "a")))),
            "encode.bookResultEmpty=" + repr(
                AiMessagePartJson.encode(one(AiMessagePart.BookResult("u", "n", "a", origin = "", intro = "")))
            )
        ))
    }
    // s08 相等性与序列化（往返幂等 + 旧格式迁移 + 异常输入）
    run {
        val full: List<AiMessagePart> = listOf(
            AiMessagePart.Text("a"),
            AiMessagePart.Reasoning("b"),
            AiMessagePart.Tool(
                "c", "n", "i", output = "o",
                approvalState = AiToolApprovalState.APPROVED, metadata = "m"
            ),
            AiMessagePart.BookResult(
                "u", "nb", "au", origin = "o", coverPath = "/c",
                latestChapterTitle = "L", currentChapterTitle = "C", intro = "I"
            )
        )
        val enc1 = AiMessagePartJson.encode(full)
        val dec = AiMessagePartJson.decode(enc1)
        val enc2 = AiMessagePartJson.encode(dec)
        val legacyCall = """[{"type":"tool_call","id":"L1","name":"ln","arguments":"{\"k\":1}","rawType":"tool_result","approvalState":"pending"}]"""
        val legacyResult = """[{"type":"tool_result","callId":"L2","name":"ln2","content":"c"}]"""
        val legacyPair = """[{"type":"tool_call","id":"L3","name":"n3","arguments":"a3"},{"type":"tool_result","callId":"L3","name":"n3","content":"c3"}]"""
        val callDec = AiMessagePartJson.decode(legacyCall)
        val callTool = if (callDec.isEmpty()) null else callDec[0] as AiMessagePart.Tool
        rec("s08-equality-and-json", listOf(
            "encode=" + repr(enc1),
            "roundTripEquals=" + repr(full == dec),
            "idempotent=" + repr(enc1 == enc2),
            "legacy.toolCall.size=" + num(callDec.size),
            "legacy.toolCall.type=" + repr(if (callDec.isEmpty()) "" else typeName(callDec[0])),
            "legacy.toolCall.fields=" + repr(
                if (callTool == null) null
                else callTool.toolCallId + "|" + callTool.toolName + "|" + callTool.input + "|" +
                    callTool.output + "|" + callTool.approvalState.name + "|" + callTool.rawType + "|" +
                    callTool.metadata.toString()
            ),
            "legacy.toolResult.normalized=" + repr(norm(legacyResult)),
            "legacy.pair.normalized=" + repr(norm(legacyPair)),
            "legacy.pair.size=" + num(AiMessagePartJson.decode(legacyPair).size),
            "unknownKeys.normalized=" + repr(norm("""[{"type":"text","text":"x","zzz":1}]""")),
            "nullText.size=" + num(AiMessagePartJson.decode("""[{"type":"text","text":null}]""").size),
            "missingRequired.size=" + num(AiMessagePartJson.decode("""[{"type":"text"}]""").size),
            "wrongType.size=" + num(AiMessagePartJson.decode("""[{"type":"nope","text":"x"}]""").size),
            "notJson.size=" + num(AiMessagePartJson.decode("not json").size),
            "topLevelObject.size=" + num(AiMessagePartJson.decode("""{"type":"text","text":"a"}""").size)
        ))
    }
    // s09 审批态分类（pending / executable）
    run {
        val lines = mutableListOf<String>()
        for (state in AiToolApprovalState.values()) {
            val blank = one(AiMessagePart.Tool("c", "n", "i", output = "", approvalState = state))
            val filled = one(AiMessagePart.Tool("c", "n", "i", output = "o", approvalState = state))
            lines.add("state." + state.name + ".canResume=" + repr(state.canResumeExecution()))
            lines.add("state." + state.name + ".blankPending=" + num(blank.pendingToolCalls().size))
            lines.add("state." + state.name + ".blankExecutable=" + num(blank.executableToolCalls().size))
            lines.add("state." + state.name + ".filledExecutable=" + num(filled.executableToolCalls().size))
        }
        rec("s09-approval-classification", lines)
    }
    // s10 审批态序列化
    run {
        val lines = mutableListOf<String>()
        lines.add("enum.size=" + num(AiToolApprovalState.values().size))
        lines.add("enum.names=" + repr(AiToolApprovalState.values().joinToString(",") { it.name }))
        for (state in AiToolApprovalState.values()) {
            val enc = AiMessagePartJson.encode(one(AiMessagePart.Tool("c", "n", "i", approvalState = state)))
            val dec = AiMessagePartJson.decode(enc)
            val back = if (dec.isEmpty()) "" else (dec[0] as AiMessagePart.Tool).approvalState.name
            lines.add("encode." + state.name + "=" + repr(enc))
            lines.add("decode." + state.name + "=" + repr(back))
        }
        rec("s10-approval-serialization", lines)
    }

    // s11 转义与非 ASCII（JSON 编解码的字面量边界）
    run {
        val special = "中文 \"引号\" 反斜杠 \\ 换行\n制表\t" + "\u0001" + "控制"
        val p: List<AiMessagePart> = listOf(AiMessagePart.Text(special), AiMessagePart.Reasoning(special))
        val enc = AiMessagePartJson.encode(p)
        val dec = AiMessagePartJson.decode(enc)
        rec("s11-escaping", listOf(
            "text.length=" + num(special.length),
            "textContent=" + repr(p.textContent()),
            "encode=" + repr(enc),
            "encode.length=" + num(enc.length),
            "decode.size=" + num(dec.size),
            "roundTripEquals=" + repr(p == dec),
            "decode.text==" + repr(if (dec.isEmpty()) null else (dec[0] as AiMessagePart.Text).text)
        ))
    }

    val out = StringBuilder()
    out.append("[\n")
    var i = 0
    while (i < records.first.size) {
        if (i > 0) out.append(",\n")
        out.append("  {\"scenario\": \"").append(esc(records.first[i]))
        out.append("\", \"pages\": [{\"text\": \"")
        out.append(esc(records.second[i].joinToString("\n")))
        out.append("\"}]}")
        i++
    }
    out.append("\n]")
    println(out.toString())
}
