import {
  AI_TOOL_APPROVAL_STATES,
  type AiMessagePart,
  AiMessagePartBookResult,
  AiMessagePartJson,
  AiMessagePartReasoning,
  AiMessagePartText,
  AiMessagePartTool,
  AiMessagePartToolCall,
  AiMessagePartToolResult,
  canResumeExecution,
  executableToolCalls,
  pendingToolCalls,
  reasoningContent,
  textContent,
  toolParts,
  type AiToolApprovalState,
} from "./aiMessageParts.ts";

// 与 harness/Main.kt 一一对应的 11 个确定性场景。

function esc(value: string): string {
  let out = "";
  for (let i = 0; i < value.length; i = i + 1) {
    const code = value.charCodeAt(i);
    if (code === 0x22) {
      out = out + "\\\"";
    } else if (code === 0x5c) {
      out = out + "\\\\";
    } else if (code === 0x0a) {
      out = out + "\\n";
    } else if (code === 0x0d) {
      out = out + "\\r";
    } else if (code === 0x09) {
      out = out + "\\t";
    } else if (code < 0x20) {
      out = out + "\\u" + code.toString(16).padStart(4, "0");
    } else {
      out = out + value.charAt(i);
    }
  }
  return out;
}

function repr(value: string | null): string {
  return value === null ? "null" : "\"" + esc(value) + "\"";
}

function reprBool(value: boolean): string {
  return value ? "true" : "false";
}

function num(value: number): string {
  return String(value);
}

function typeName(part: AiMessagePart): string {
  if (part instanceof AiMessagePartText) return "Text";
  if (part instanceof AiMessagePartReasoning) return "Reasoning";
  if (part instanceof AiMessagePartTool) return "Tool";
  if (part instanceof AiMessagePartBookResult) return "BookResult";
  if (part instanceof AiMessagePartToolCall) return "ToolCall";
  if (part instanceof AiMessagePartToolResult) return "ToolResult";
  return "";
}

function textOfPart(part: AiMessagePart): string | null {
  if (part instanceof AiMessagePartText) return part.text;
  if (part instanceof AiMessagePartReasoning) return part.text;
  return null;
}

function asTool(part: AiMessagePart): AiMessagePartTool | null {
  return part instanceof AiMessagePartTool ? part : null;
}

function partTypes(parts: AiMessagePart[]): string {
  const names: string[] = [];
  for (const part of parts) names.push(typeName(part));
  return names.join(",");
}

function listsEqual(a: AiMessagePart[], b: AiMessagePart[]): boolean {
  if (a.length !== b.length) return false;
  for (let i = 0; i < a.length; i = i + 1) {
    if (!partsEqualLocal(a[i], b[i])) return false;
  }
  return true;
}

/** 对应 Kotlin 的 List<AiMessagePart> == List<AiMessagePart>（逐元素 data class equals）。 */
function partsEqualLocal(a: AiMessagePart, b: AiMessagePart): boolean {
  if (typeName(a) !== typeName(b)) return false;
  return AiMessagePartJson.encode([a]) === AiMessagePartJson.encode([b]) &&
    JSON.stringify(hashInput(a)) === JSON.stringify(hashInput(b));
}

function hashInput(part: AiMessagePart): string[] {
  if (part instanceof AiMessagePartText) return ["text", part.text];
  if (part instanceof AiMessagePartReasoning) return ["reasoning", part.text];
  if (part instanceof AiMessagePartTool) {
    return [
      "tool", part.toolCallId, part.toolName, part.input, part.output,
      part.approvalState, part.rawType, String(part.metadata),
    ];
  }
  if (part instanceof AiMessagePartBookResult) {
    return [
      "book", part.bookUrl, part.name, part.author, String(part.origin), String(part.coverPath),
      String(part.latestChapterTitle), String(part.currentChapterTitle), String(part.intro),
    ];
  }
  if (part instanceof AiMessagePartToolCall) {
    return ["tool_call", part.id, part.name, part.arguments, part.rawType, part.approvalState];
  }
  const result = part as AiMessagePartToolResult;
  return ["tool_result", result.callId, result.name, result.content];
}

function partHash(part: AiMessagePart): number {
  const canonical = hashInput(part).join("\u0000");
  let hash = 0x811c9dc5;
  for (let i = 0; i < canonical.length; i = i + 1) {
    hash = (hash ^ canonical.charCodeAt(i)) >>> 0;
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash | 0;
}

function toolDefaultsLine(tool: AiMessagePartTool): string {
  return "output=" + repr(tool.output) + " approvalState=" + tool.approvalState +
    " rawType=" + repr(tool.rawType) + " metadata=" + repr(tool.metadata);
}

function norm(json: string): string {
  return AiMessagePartJson.encode(AiMessagePartJson.decode(json));
}

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];

function push(name: string, lines: string[]): void {
  scenarios.push({ scenario: name, pages: [{ text: lines.join("\n") }] });
}

function main(): void {
  // s01 空消息
  {
    const empty: AiMessagePart[] = [];
    push("s01-empty-message", [
      "parts.size=" + num(empty.length),
      "textContent=" + repr(textContent(empty)),
      "reasoningContent=" + repr(reasoningContent(empty)),
      "toolParts.size=" + num(toolParts(empty).length),
      "pending.size=" + num(pendingToolCalls(empty).length),
      "executable.size=" + num(executableToolCalls(empty).length),
      "encode=" + repr(AiMessagePartJson.encode(empty)),
      "decode.empty.size=" + num(AiMessagePartJson.decode("").length),
      "decode.blank.size=" + num(AiMessagePartJson.decode("   ").length),
      "decode.blankLines.size=" + num(AiMessagePartJson.decode("\n\t ").length),
      "decode.emptyArray.size=" + num(AiMessagePartJson.decode("[]").length),
    ]);
  }
  // s02 纯文本
  {
    const parts: AiMessagePart[] = [new AiMessagePartText("hello")];
    const encoded = AiMessagePartJson.encode(parts);
    const decoded = AiMessagePartJson.decode(encoded);
    const first = decoded.length === 0 ? null : decoded[0];
    push("s02-text-only", [
      "textContent=" + repr(textContent(parts)),
      "reasoningContent=" + repr(reasoningContent(parts)),
      "toolParts.size=" + num(toolParts(parts).length),
      "encode=" + repr(encoded),
      "decode.size=" + num(decoded.length),
      "decode.type=" + repr(first === null ? "" : typeName(first)),
      "decode.text=" + repr(first === null ? null : textOfPart(first)),
      "roundTripEquals=" + reprBool(listsEqual(parts, decoded)),
      "blankOnly.textContent=" + repr(textContent([new AiMessagePartText("   ")])),
      "emptyText.textContent=" + repr(textContent([new AiMessagePartText("")])),
      "emptyText.encode=" + repr(AiMessagePartJson.encode([new AiMessagePartText("")])),
    ]);
  }
  // s03 多 part 顺序
  {
    const parts: AiMessagePart[] = [
      new AiMessagePartText("A"),
      new AiMessagePartReasoning("R"),
      new AiMessagePartTool("call-1", "search", "{\"q\":\"x\"}"),
      new AiMessagePartText("B"),
      new AiMessagePartBookResult("book://1", "N", "Au"),
    ];
    const encoded = AiMessagePartJson.encode(parts);
    const decoded = AiMessagePartJson.decode(encoded);
    const tools = toolParts(parts);
    push("s03-multi-part-order", [
      "textContent=" + repr(textContent(parts)),
      "reasoningContent=" + repr(reasoningContent(parts)),
      "toolParts.size=" + num(tools.length),
      "toolParts.first.toolCallId=" + repr(tools.length === 0 ? null : tools[0].toolCallId),
      "toolParts.first.input=" + repr(tools.length === 0 ? null : tools[0].input),
      "encode=" + repr(encoded),
      "decode.types=" + repr(partTypes(decoded)),
      "roundTripEquals=" + reprBool(listsEqual(parts, decoded)),
    ]);
  }
  // s04 part 类型边界
  {
    const text = new AiMessagePartText("t");
    const reasoning = new AiMessagePartReasoning("r");
    const tool = new AiMessagePartTool("c", "n", "i");
    const bookResult = new AiMessagePartBookResult("u", "nb", "au");
    const toolCall = new AiMessagePartToolCall("lc", "ln", "la");
    const toolResult = new AiMessagePartToolResult("lc", "ln", "lres");
    push("s04-part-type-boundary", [
      "encode.Text=" + repr(AiMessagePartJson.encode([text])),
      "encode.Reasoning=" + repr(AiMessagePartJson.encode([reasoning])),
      "encode.Tool=" + repr(AiMessagePartJson.encode([tool])),
      "encode.BookResult=" + repr(AiMessagePartJson.encode([bookResult])),
      "encode.ToolCall=" + repr(AiMessagePartJson.encode([toolCall])),
      "encode.ToolResult=" + repr(AiMessagePartJson.encode([toolResult])),
      "decode.Text=" + repr(typeName(AiMessagePartJson.decode(AiMessagePartJson.encode([text]))[0])),
      "decode.ToolResult=" + repr(typeName(AiMessagePartJson.decode(AiMessagePartJson.encode([toolResult]))[0])),
      "tool.defaults=" + toolDefaultsLine(tool),
      "bookResult.defaults=" + repr(bookResult.origin) + " " + repr(bookResult.coverPath) + " " +
        repr(bookResult.latestChapterTitle) + " " + repr(bookResult.currentChapterTitle) + " " +
        repr(bookResult.intro),
      "bookResult.textContent=" + repr(textContent([bookResult])),
    ]);
  }
  // s05 重复 part
  {
    const parts: AiMessagePart[] = [
      new AiMessagePartText("dup"), new AiMessagePartText("dup"),
      new AiMessagePartReasoning("d"), new AiMessagePartReasoning("d"),
    ];
    const decoded = AiMessagePartJson.decode(AiMessagePartJson.encode(parts));
    const a: AiMessagePart = new AiMessagePartText("dup");
    const b: AiMessagePart = new AiMessagePartReasoning("dup");
    push("s05-duplicate-parts", [
      "textContent=" + repr(textContent(parts)),
      "reasoningContent=" + repr(reasoningContent(parts)),
      "color.encode=" + repr(AiMessagePartJson.encode(parts)),
      "decode.size=" + num(decoded.length),
      "roundTripEquals=" + reprBool(listsEqual(parts, decoded)),
      "eq.sameText=" + reprBool(partsEqualLocal(new AiMessagePartText("dup"), new AiMessagePartText("dup"))),
      "eq.sameTextHash=" + reprBool(partHash(new AiMessagePartText("dup")) === partHash(new AiMessagePartText("dup"))),
      "eq.crossType=" + reprBool(partsEqualLocal(a, b)),
      "eq.sameTool=" + reprBool(partsEqualLocal(new AiMessagePartTool("c", "n", "i"), new AiMessagePartTool("c", "n", "i"))),
      "eq.toolOutputDiff=" + reprBool(partsEqualLocal(new AiMessagePartTool("c", "n", "i"), new AiMessagePartTool("c", "n", "i", "o"))),
      "eq.bookResultNullVsEmpty=" + reprBool(
        partsEqualLocal(new AiMessagePartBookResult("u", "n", "a"), new AiMessagePartBookResult("u", "n", "a", ""))
      ),
    ]);
  }
  // s06 超长 part
  {
    let long = "";
    let i = 0;
    while (i < 5000) {
      long = long + String.fromCharCode("a".charCodeAt(0) + (i % 26));
      i = i + 1;
    }
    const parts: AiMessagePart[] = [new AiMessagePartText(long), new AiMessagePartReasoning(long)];
    const encoded = AiMessagePartJson.encode(parts);
    const decoded = AiMessagePartJson.decode(encoded);
    const padded = [new AiMessagePartText(" \t " + long + "  ")];
    const padDecoded = AiMessagePartJson.decode(AiMessagePartJson.encode(padded));
    const padFirst = padDecoded.length === 0 ? null : padDecoded[0];
    const reasoning = reasoningContent(parts);
    push("s06-long-part", [
      "text.length=" + num(textContent(parts).length),
      "reasoning.length=" + num(reasoning === null ? 0 : reasoning.length),
      "encode.length=" + num(encoded.length),
      "decode.size=" + num(decoded.length),
      "roundTripEquals=" + reprBool(listsEqual(parts, decoded)),
      "padded.textContent.length=" + num(textContent(padded).length),
      "padded.roundTripEquals=" + reprBool(textContent(padded) === long),
      "padded.decode.length=" + num(padFirst === null ? 0 : (textOfPart(padFirst) === null ? 0 : (textOfPart(padFirst) as string).length)),
    ]);
  }
  // s07 null 与空串区别
  {
    const pendingEmpty = [new AiMessagePartTool("c", "n", "i", "", "PENDING")];
    const pendingBlank = [new AiMessagePartTool("c", "n", "i", "  ", "PENDING")];
    const autoEmpty = [new AiMessagePartTool("c", "n", "i", "")];
    const approvedDash = [new AiMessagePartTool("c", "n", "i", "-", "APPROVED")];
    push("s07-null-vs-empty", [
      "reasoning.empty=" + repr(reasoningContent([new AiMessagePartReasoning("")])),
      "reasoning.blank=" + repr(reasoningContent([new AiMessagePartReasoning(" \t")])),
      "reasoning.trimmed=" + repr(reasoningContent([new AiMessagePartReasoning("  r  ")])),
      "text.empty=" + repr(textContent([new AiMessagePartText("")])),
      "tool.outputEmpty.pending=" + num(pendingToolCalls(pendingEmpty).length),
      "tool.outputBlank.pending=" + num(pendingToolCalls(pendingBlank).length),
      "tool.outputEmpty.autoExecutable=" + num(executableToolCalls(autoEmpty).length),
      "tool.outputDash.approvedExecutable=" + num(executableToolCalls(approvedDash).length),
      "encode.metadataNull=" + repr(AiMessagePartJson.encode([new AiMessagePartTool("c", "n", "i")])),
      "encode.metadataEmpty=" + repr(AiMessagePartJson.encode([new AiMessagePartTool("c", "n", "i", "", "AUTO", "tool_call", "")])),
      "encode.bookResultNulls=" + repr(AiMessagePartJson.encode([new AiMessagePartBookResult("u", "n", "a")])),
      "encode.bookResultEmpty=" + repr(AiMessagePartJson.encode([new AiMessagePartBookResult("u", "n", "a", "", null, null, null, "")])),
    ]);
  }
  // s08 相等性与序列化
  {
    const full: AiMessagePart[] = [
      new AiMessagePartText("a"),
      new AiMessagePartReasoning("b"),
      new AiMessagePartTool("c", "n", "i", "o", "APPROVED", "tool_call", "m"),
      new AiMessagePartBookResult("u", "nb", "au", "o", "/c", "L", "C", "I"),
    ];
    const enc1 = AiMessagePartJson.encode(full);
    const decoded = AiMessagePartJson.decode(enc1);
    const enc2 = AiMessagePartJson.encode(decoded);
    const legacyCall = "[{\"type\":\"tool_call\",\"id\":\"L1\",\"name\":\"ln\",\"arguments\":\"{\\\"k\\\":1}\",\"rawType\":\"tool_result\",\"approvalState\":\"pending\"}]";
    const legacyResult = "[{\"type\":\"tool_result\",\"callId\":\"L2\",\"name\":\"ln2\",\"content\":\"c\"}]";
    const legacyPair = "[{\"type\":\"tool_call\",\"id\":\"L3\",\"name\":\"n3\",\"arguments\":\"a3\"},{\"type\":\"tool_result\",\"callId\":\"L3\",\"name\":\"n3\",\"content\":\"c3\"}]";
    const callDecoded = AiMessagePartJson.decode(legacyCall);
    const callTool = callDecoded.length === 0 ? null : asTool(callDecoded[0]);
    push("s08-equality-and-json", [
      "encode=" + repr(enc1),
      "roundTripEquals=" + reprBool(listsEqual(full, decoded)),
      "idempotent=" + reprBool(enc1 === enc2),
      "legacy.toolCall.size=" + num(callDecoded.length),
      "legacy.toolCall.type=" + repr(callDecoded.length === 0 ? "" : typeName(callDecoded[0])),
      "legacy.toolCall.fields=" + repr(
        callTool === null ? null
          : callTool.toolCallId + "|" + callTool.toolName + "|" + callTool.input + "|" +
            callTool.output + "|" + callTool.approvalState + "|" + callTool.rawType + "|" +
            (callTool.metadata === null ? "null" : callTool.metadata)
      ),
      "legacy.toolResult.normalized=" + repr(norm(legacyResult)),
      "legacy.pair.normalized=" + repr(norm(legacyPair)),
      "legacy.pair.size=" + num(AiMessagePartJson.decode(legacyPair).length),
      "unknownKeys.normalized=" + repr(norm("[{\"type\":\"text\",\"text\":\"x\",\"zzz\":1}]")),
      "nullText.size=" + num(AiMessagePartJson.decode("[{\"type\":\"text\",\"text\":null}]").length),
      "missingRequired.size=" + num(AiMessagePartJson.decode("[{\"type\":\"text\"}]").length),
      "wrongType.size=" + num(AiMessagePartJson.decode("[{\"type\":\"nope\",\"text\":\"x\"}]").length),
      "notJson.size=" + num(AiMessagePartJson.decode("not json").length),
      "topLevelObject.size=" + num(AiMessagePartJson.decode("{\"type\":\"text\",\"text\":\"a\"}").length),
    ]);
  }
  // s09 审批态分类
  {
    const lines: string[] = [];
    for (const state of AI_TOOL_APPROVAL_STATES) {
      const blank = [new AiMessagePartTool("c", "n", "i", "", state)];
      const filled = [new AiMessagePartTool("c", "n", "i", "o", state)];
      lines.push("state." + state + ".canResume=" + reprBool(canResumeExecution(state)));
      lines.push("state." + state + ".blankPending=" + num(pendingToolCalls(blank).length));
      lines.push("state." + state + ".blankExecutable=" + num(executableToolCalls(blank).length));
      lines.push("state." + state + ".filledExecutable=" + num(executableToolCalls(filled).length));
    }
    push("s09-approval-classification", lines);
  }
  // s10 审批态序列化
  {
    const lines: string[] = [];
    lines.push("enum.size=" + num(AI_TOOL_APPROVAL_STATES.length));
    lines.push("enum.names=" + repr(AI_TOOL_APPROVAL_STATES.join(",")));
    for (const state of AI_TOOL_APPROVAL_STATES) {
      const enc = AiMessagePartJson.encode([new AiMessagePartTool("c", "n", "i", "", state)]);
      const decoded = AiMessagePartJson.decode(enc);
      const back = decoded.length === 0 ? "" : (asTool(decoded[0]) === null ? "" : (asTool(decoded[0]) as AiMessagePartTool).approvalState);
      lines.push("encode." + state + "=" + repr(enc));
      lines.push("decode." + state + "=" + repr(back));
    }
    push("s10-approval-serialization", lines);
  }
  // s11 转义与非 ASCII
  {
    const special = "中文 \"引号\" 反斜杠 \\ 换行\n制表\t" + "\u0001" + "控制";
    const parts: AiMessagePart[] = [new AiMessagePartText(special), new AiMessagePartReasoning(special)];
    const encoded = AiMessagePartJson.encode(parts);
    const decoded = AiMessagePartJson.decode(encoded);
    const first = decoded.length === 0 ? null : decoded[0];
    push("s11-escaping", [
      "text.length=" + num(special.length),
      "textContent=" + repr(textContent(parts)),
      "encode=" + repr(encoded),
      "encode.length=" + num(encoded.length),
      "decode.size=" + num(decoded.length),
      "roundTripEquals=" + reprBool(listsEqual(parts, decoded)),
      "decode.text==" + repr(first === null ? null : textOfPart(first)),
    ]);
  }

  process.stdout.write(JSON.stringify(scenarios));
}

main();
