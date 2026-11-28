/**
 * AiMessageParts 的 TS 转写（L2c，第一层 1:1）。
 * 上游：app/src/main/java/io/legado/app/domain/model/AiMessageParts.kt（178 行）
 *
 * 边界语义（与 golden 一致，详见 README 的证据边界）：
 *  1) golden 由**真实** kotlinx.serialization-json 1.11.0（上游版本）产出，本文件手写的 JSON
 *     编解码必须逐字节复现它的输出：classDiscriminator="type" 且排在最前、encodeDefaults=true
 *     （默认值照样写）、explicitNulls=false（null 字段省略）、ignoreUnknownKeys=true（多键忽略）；
 *  2) Kotlin 的 data class equals/hashCode 用 partsEqual / partHashCode 表达（ArkTS 无结构化相等）；
 *  3) Kotlin 的 String.trim()/isBlank() 按 Char.isWhitespace||isSpaceChar 的白名单实现，
 *     不用 JS 的 \s（两者对 U+00A0/U+202F 处理不同）；
 *  4) sealed interface 用「字符串字面量联合类型 + 同名类」表达，子类型名加 AiMessagePart 前缀
 *     （ArkTS 无嵌套类/命名空间），字段名与声明顺序逐字对齐上游。
 */

/** 对应上游 enum class AiToolApprovalState，@SerialName 见 approvalStateSerialName。 */
export type AiToolApprovalState = "AUTO" | "PENDING" | "APPROVED" | "DENIED" | "ANSWERED";

/** 对应 AiToolApprovalState.values() 的声明顺序。 */
export const AI_TOOL_APPROVAL_STATES: AiToolApprovalState[] = ["AUTO", "PENDING", "APPROVED", "DENIED", "ANSWERED"];

export function approvalStateSerialName(state: AiToolApprovalState): string {
  if (state === "AUTO") return "auto";
  if (state === "PENDING") return "pending";
  if (state === "APPROVED") return "approved";
  if (state === "DENIED") return "denied";
  return "answered";
}

export function approvalStateFromSerialName(name: string): AiToolApprovalState | null {
  if (name === "auto") return "AUTO";
  if (name === "pending") return "PENDING";
  if (name === "approved") return "APPROVED";
  if (name === "denied") return "DENIED";
  if (name === "answered") return "ANSWERED";
  return null;
}

/** 对应 AiToolApprovalState.canResumeExecution()。 */
export function canResumeExecution(state: AiToolApprovalState): boolean {
  return state === "APPROVED" || state === "DENIED" || state === "ANSWERED";
}

// ---------------------------------------------------------------------------
// 各部分（对应 sealed interface AiMessagePart 的 6 个子类型）
// ---------------------------------------------------------------------------

/** 对应 AiMessagePart.Text（@SerialName("text")）。 */
export class AiMessagePartText {
  text: string;

  constructor(text: string) {
    this.text = text;
  }
}

/** 对应 AiMessagePart.Reasoning（@SerialName("reasoning")）。 */
export class AiMessagePartReasoning {
  text: string;

  constructor(text: string) {
    this.text = text;
  }
}

/** 对应 AiMessagePart.Tool（@SerialName("tool")）：tool_call 与 tool_result 已合一的部件。 */
export class AiMessagePartTool {
  toolCallId: string;
  toolName: string;
  input: string;
  output: string;
  approvalState: AiToolApprovalState;
  rawType: string;
  metadata: string | null;

  constructor(
    toolCallId: string,
    toolName: string,
    input: string,
    output: string = "",
    approvalState: AiToolApprovalState = "AUTO",
    rawType: string = "tool_call",
    metadata: string | null = null
  ) {
    this.toolCallId = toolCallId;
    this.toolName = toolName;
    this.input = input;
    this.output = output;
    this.approvalState = approvalState;
    this.rawType = rawType;
    this.metadata = metadata;
  }
}

/** 对应 AiMessagePart.BookResult（@SerialName("book_result")）。 */
export class AiMessagePartBookResult {
  bookUrl: string;
  name: string;
  author: string;
  origin: string | null;
  coverPath: string | null;
  latestChapterTitle: string | null;
  currentChapterTitle: string | null;
  intro: string | null;

  constructor(
    bookUrl: string,
    name: string,
    author: string,
    origin: string | null = null,
    coverPath: string | null = null,
    latestChapterTitle: string | null = null,
    currentChapterTitle: string | null = null,
    intro: string | null = null
  ) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.author = author;
    this.origin = origin;
    this.coverPath = coverPath;
    this.latestChapterTitle = latestChapterTitle;
    this.currentChapterTitle = currentChapterTitle;
    this.intro = intro;
  }
}

/** 对应 AiMessagePart.ToolCall（@SerialName("tool_call")，上游 @Deprecated，仅为旧数据反序列化保留）。 */
export class AiMessagePartToolCall {
  id: string;
  name: string;
  arguments: string;
  rawType: string;
  approvalState: AiToolApprovalState;

  constructor(
    id: string,
    name: string,
    argumentsJson: string,
    rawType: string = "tool_call",
    approvalState: AiToolApprovalState = "AUTO"
  ) {
    this.id = id;
    this.name = name;
    this.arguments = argumentsJson;
    this.rawType = rawType;
    this.approvalState = approvalState;
  }
}

/** 对应 AiMessagePart.ToolResult（@SerialName("tool_result")，上游 @Deprecated）。 */
export class AiMessagePartToolResult {
  callId: string;
  name: string;
  content: string;

  constructor(callId: string, name: string, content: string) {
    this.callId = callId;
    this.name = name;
    this.content = content;
  }
}

/** 对应 sealed interface AiMessagePart。 */
export type AiMessagePart =
  | AiMessagePartText
  | AiMessagePartReasoning
  | AiMessagePartTool
  | AiMessagePartBookResult
  | AiMessagePartToolCall
  | AiMessagePartToolResult;

/** 对应 Kotlin 的 Char.isWhitespace() || Char.isSpaceChar()：String.trim()/isBlank() 的白名单。 */
function isKotlinWhitespace(code: number): boolean {
  if (code === 9 || code === 10 || code === 11 || code === 12 || code === 13) return true;
  if (code === 28 || code === 29 || code === 30 || code === 31) return true;
  if (code === 32 || code === 0xa0 || code === 0x1680) return true;
  if (code >= 0x2000 && code <= 0x200a) return true;
  if (code === 0x2028 || code === 0x2029 || code === 0x202f) return true;
  if (code === 0x205f || code === 0x3000) return true;
  return false;
}

/** 对应 Kotlin String.trim()。 */
export function trimKotlin(value: string): string {
  let start = 0;
  let end = value.length;
  while (start < end && isKotlinWhitespace(value.charCodeAt(start))) start = start + 1;
  while (end > start && isKotlinWhitespace(value.charCodeAt(end - 1))) end = end - 1;
  return value.substring(start, end);
}

/** 对应 Kotlin String.isBlank()。 */
export function isBlankKotlin(value: string): boolean {
  for (let i = 0; i < value.length; i = i + 1) {
    if (!isKotlinWhitespace(value.charCodeAt(i))) return false;
  }
  return true;
}

/** 对应 List<AiMessagePart>.textContent()。 */
export function textContent(parts: AiMessagePart[]): string {
  const texts: string[] = [];
  for (const part of parts) {
    if (part instanceof AiMessagePartText) texts.push(part.text);
  }
  return trimKotlin(texts.join("\n\n"));
}

/** 对应 List<AiMessagePart>.reasoningContent()。 */
export function reasoningContent(parts: AiMessagePart[]): string | null {
  const texts: string[] = [];
  for (const part of parts) {
    if (part instanceof AiMessagePartReasoning) texts.push(part.text);
  }
  const joined = trimKotlin(texts.join("\n\n"));
  return isBlankKotlin(joined) ? null : joined;
}

/** 对应 List<AiMessagePart>.toolParts()（含已迁移的旧部件）。 */
export function toolParts(parts: AiMessagePart[]): AiMessagePartTool[] {
  const tools: AiMessagePartTool[] = [];
  for (const part of parts) {
    if (part instanceof AiMessagePartTool) tools.push(part);
  }
  return tools;
}

/** 对应 List<AiMessagePart>.pendingToolCalls()。 */
export function pendingToolCalls(parts: AiMessagePart[]): AiMessagePartTool[] {
  const pending: AiMessagePartTool[] = [];
  for (const tool of toolParts(parts)) {
    if (isBlankKotlin(tool.output) && tool.approvalState === "PENDING") pending.push(tool);
  }
  return pending;
}

/** 对应 List<AiMessagePart>.executableToolCalls()。 */
export function executableToolCalls(parts: AiMessagePart[]): AiMessagePartTool[] {
  const executable: AiMessagePartTool[] = [];
  for (const tool of toolParts(parts)) {
    if (isBlankKotlin(tool.output) && canResumeExecution(tool.approvalState)) executable.push(tool);
  }
  return executable;
}

/** 对应 Kotlin data class 的结构化相等（同类型 + 全字段相等）。 */
export function partsEqual(a: AiMessagePart, b: AiMessagePart): boolean {
  if (a instanceof AiMessagePartText) {
    return b instanceof AiMessagePartText && a.text === b.text;
  }
  if (a instanceof AiMessagePartReasoning) {
    return b instanceof AiMessagePartReasoning && a.text === b.text;
  }
  if (a instanceof AiMessagePartTool) {
    return (
      b instanceof AiMessagePartTool &&
      a.toolCallId === b.toolCallId &&
      a.toolName === b.toolName &&
      a.input === b.input &&
      a.output === b.output &&
      a.approvalState === b.approvalState &&
      a.rawType === b.rawType &&
      a.metadata === b.metadata
    );
  }
  if (a instanceof AiMessagePartBookResult) {
    return (
      b instanceof AiMessagePartBookResult &&
      a.bookUrl === b.bookUrl &&
      a.name === b.name &&
      a.author === b.author &&
      a.origin === b.origin &&
      a.coverPath === b.coverPath &&
      a.latestChapterTitle === b.latestChapterTitle &&
      a.currentChapterTitle === b.currentChapterTitle &&
      a.intro === b.intro
    );
  }
  if (a instanceof AiMessagePartToolCall) {
    return (
      b instanceof AiMessagePartToolCall &&
      a.id === b.id &&
      a.name === b.name &&
      a.arguments === b.arguments &&
      a.rawType === b.rawType &&
      a.approvalState === b.approvalState
    );
  }
  if (a instanceof AiMessagePartToolResult) {
    return b instanceof AiMessagePartToolResult && a.callId === b.callId && a.name === b.name && a.content === b.content;
  }
  return false;
}

/** 对应 Kotlin data class hashCode 的可观察行为：相等即同值（具体数值不参与判据）。 */
export function partHashCode(part: AiMessagePart): number {
  const canonical = canonicalForHash(part);
  let hash = 0x811c9dc5;
  for (let i = 0; i < canonical.length; i = i + 1) {
    hash = (hash ^ canonical.charCodeAt(i)) >>> 0;
    hash = Math.imul(hash, 0x01000193) >>> 0;
  }
  return hash | 0;
}

function canonicalForHash(part: AiMessagePart): string {
  if (part instanceof AiMessagePartText) return "Text\u0000" + part.text;
  if (part instanceof AiMessagePartReasoning) return "Reasoning\u0000" + part.text;
  if (part instanceof AiMessagePartTool) {
    return "Tool\u0000" + part.toolCallId + "\u0000" + part.toolName + "\u0000" + part.input + "\u0000" +
      part.output + "\u0000" + part.approvalState + "\u0000" + part.rawType + "\u0000" + String(part.metadata);
  }
  if (part instanceof AiMessagePartBookResult) {
    return "BookResult\u0000" + part.bookUrl + "\u0000" + part.name + "\u0000" + part.author + "\u0000" +
      String(part.origin) + "\u0000" + String(part.coverPath) + "\u0000" + String(part.latestChapterTitle) +
      "\u0000" + String(part.currentChapterTitle) + "\u0000" + String(part.intro);
  }
  if (part instanceof AiMessagePartToolCall) {
    return "ToolCall\u0000" + part.id + "\u0000" + part.name + "\u0000" + part.arguments + "\u0000" +
      part.rawType + "\u0000" + part.approvalState;
  }
  if (part instanceof AiMessagePartToolResult) {
    return "ToolResult\u0000" + part.callId + "\u0000" + part.name + "\u0000" + part.content;
  }
  return "Unknown";
}

// ---------------------------------------------------------------------------
// JSON 编解码：对应 object AiMessagePartJson
// ---------------------------------------------------------------------------

/** 反序列化失败：对应 kotlinx.serialization 抛出的 SerializationException（被 runCatching 吞掉）。 */
export class AiMessagePartDecodeError extends Error {
  constructor(message: string) {
    super(message);
    this.name = "SerializationException";
  }
}

/** 对应 kotlinx.serialization.json.Json 的构建参数（值见上游 AiMessagePartJson.json）。 */
export const AI_MESSAGE_PART_JSON_CONFIG = {
  ignoreUnknownKeys: true,
  explicitNulls: false,
  encodeDefaults: true,
  classDiscriminator: "type",
};

/** 对应 object AiMessagePartJson。 */
export class AiMessagePartJson {
  /** 对应 json.encodeToString(parts)。 */
  static encode(parts: AiMessagePart[]): string {
    const chunks: string[] = [];
    for (const part of parts) {
      chunks.push(encodePart(part));
    }
    return "[" + chunks.join(",") + "]";
  }

  /** 对应 json.decodeFromString<List<AiMessagePart>>(partsJson).map { it.migrateLegacy() }。 */
  static decode(partsJson: string): AiMessagePart[] {
    if (isBlankKotlin(partsJson)) return [];
    let decoded: AiMessagePart[];
    try {
      decoded = readParts(partsJson);
    } catch (error) {
      return [];
    }
    const migrated: AiMessagePart[] = [];
    for (const part of decoded) {
      migrated.push(migrateLegacy(part));
    }
    return migrated;
  }
}

/** 对应 AiMessagePartJson.migrateLegacy()：旧 ToolCall/ToolResult 合成 Tool。 */
function migrateLegacy(part: AiMessagePart): AiMessagePart {
  if (part instanceof AiMessagePartToolCall) {
    return new AiMessagePartTool(part.id, part.name, part.arguments, "", part.approvalState, part.rawType, null);
  }
  if (part instanceof AiMessagePartToolResult) {
    return new AiMessagePartTool(part.callId, part.name, "", part.content, "AUTO", "tool_call", null);
  }
  return part;
}

function appendJsonString(chunks: string[], value: string): void {
  let out = "\"";
  for (let i = 0; i < value.length; i = i + 1) {
    const code = value.charCodeAt(i);
    if (code === 0x22) {
      out = out + "\\\"";
    } else if (code === 0x5c) {
      out = out + "\\\\";
    } else if (code === 0x08) {
      out = out + "\\b";
    } else if (code === 0x0c) {
      out = out + "\\f";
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
  chunks.push(out + "\"");
}

function appendField(chunks: string[], key: string, value: string | null): void {
  if (chunks.length > 0) chunks.push(",");
  appendJsonString(chunks, key);
  chunks.push(":");
  appendJsonString(chunks, value === null ? "" : value);
}

/** 单字段写入：null 省略（explicitNulls=false）。 */
function appendNullableField(chunks: string[], key: string, value: string | null): void {
  if (value === null) return;
  appendField(chunks, key, value);
}

function encodePart(part: AiMessagePart): string {
  const chunks: string[] = [];
  if (part instanceof AiMessagePartText) {
    appendField(chunks, "type", "text");
    appendField(chunks, "text", part.text);
    return "{" + chunks.join("") + "}";
  }
  if (part instanceof AiMessagePartReasoning) {
    appendField(chunks, "type", "reasoning");
    appendField(chunks, "text", part.text);
    return "{" + chunks.join("") + "}";
  }
  if (part instanceof AiMessagePartTool) {
    appendField(chunks, "type", "tool");
    appendField(chunks, "toolCallId", part.toolCallId);
    appendField(chunks, "toolName", part.toolName);
    appendField(chunks, "input", part.input);
    appendField(chunks, "output", part.output);
    appendField(chunks, "approvalState", approvalStateSerialName(part.approvalState));
    appendField(chunks, "rawType", part.rawType);
    appendNullableField(chunks, "metadata", part.metadata);
    return "{" + chunks.join("") + "}";
  }
  if (part instanceof AiMessagePartBookResult) {
    appendField(chunks, "type", "book_result");
    appendField(chunks, "bookUrl", part.bookUrl);
    appendField(chunks, "name", part.name);
    appendField(chunks, "author", part.author);
    appendNullableField(chunks, "origin", part.origin);
    appendNullableField(chunks, "coverPath", part.coverPath);
    appendNullableField(chunks, "latestChapterTitle", part.latestChapterTitle);
    appendNullableField(chunks, "currentChapterTitle", part.currentChapterTitle);
    appendNullableField(chunks, "intro", part.intro);
    return "{" + chunks.join("") + "}";
  }
  if (part instanceof AiMessagePartToolCall) {
    appendField(chunks, "type", "tool_call");
    appendField(chunks, "id", part.id);
    appendField(chunks, "name", part.name);
    appendField(chunks, "arguments", part.arguments);
    appendField(chunks, "rawType", part.rawType);
    appendField(chunks, "approvalState", approvalStateSerialName(part.approvalState));
    return "{" + chunks.join("") + "}";
  }
  const result = part as AiMessagePartToolResult;
  appendField(chunks, "type", "tool_result");
  appendField(chunks, "callId", result.callId);
  appendField(chunks, "name", result.name);
  appendField(chunks, "content", result.content);
  return "{" + chunks.join("") + "}";
}

// ---------------------------------------------------------------------------
// 反序列化：schema 定向的递归下降读取（对应 ignoreUnknownKeys / 缺失必填即失败）
// ---------------------------------------------------------------------------

class JsonCursor {
  private text: string;
  private pos: number;

  constructor(text: string) {
    this.text = text;
    this.pos = 0;
  }

  position(): number {
    return this.pos;
  }

  peek(): string {
    return this.pos < this.text.length ? this.text.charAt(this.pos) : "";
  }

  skipWhitespace(): void {
    while (this.pos < this.text.length) {
      const ch = this.text.charAt(this.pos);
      if (ch === " " || ch === "\t" || ch === "\n" || ch === "\r") {
        this.pos = this.pos + 1;
      } else {
        return;
      }
    }
  }

  expect(ch: string): void {
    this.skipWhitespace();
    if (this.peek() !== ch) throw new AiMessagePartDecodeError("expected " + ch + " at " + this.position());
    this.pos = this.pos + 1;
  }

  atEnd(): boolean {
    this.skipWhitespace();
    return this.pos >= this.text.length;
  }

  readString(): string {
    this.skipWhitespace();
    if (this.peek() !== "\"") throw new AiMessagePartDecodeError("expected string at " + this.position());
    this.pos = this.pos + 1;
    let out = "";
    while (true) {
      if (this.pos >= this.text.length) throw new AiMessagePartDecodeError("unterminated string");
      const ch = this.text.charAt(this.pos);
      this.pos = this.pos + 1;
      if (ch === "\"") return out;
      if (ch !== "\\") {
        out = out + ch;
        continue;
      }
      if (this.pos >= this.text.length) throw new AiMessagePartDecodeError("dangling escape");
      const esc = this.text.charAt(this.pos);
      this.pos = this.pos + 1;
      if (esc === "\"") {
        out = out + "\"";
      } else if (esc === "\\") {
        out = out + "\\";
      } else if (esc === "/") {
        out = out + "/";
      } else if (esc === "b") {
        out = out + "\b";
      } else if (esc === "f") {
        out = out + "\f";
      } else if (esc === "n") {
        out = out + "\n";
      } else if (esc === "r") {
        out = out + "\r";
      } else if (esc === "t") {
        out = out + "\t";
      } else if (esc === "u") {
        if (this.pos + 4 > this.text.length) throw new AiMessagePartDecodeError("short unicode escape");
        const hex = this.text.substring(this.pos, this.pos + 4);
        this.pos = this.pos + 4;
        const code = Number.parseInt(hex, 16);
        if (Number.isNaN(code)) throw new AiMessagePartDecodeError("bad unicode escape");
        out = out + String.fromCharCode(code);
      } else {
        throw new AiMessagePartDecodeError("bad escape");
      }
    }
  }

  /** 忽略未知键的值：支持对象/数组/字符串/数字/字面量。 */
  skipValue(): void {
    this.skipWhitespace();
    const ch = this.peek();
    if (ch === "{") {
      this.pos = this.pos + 1;
      this.skipWhitespace();
      if (this.peek() === "}") {
        this.pos = this.pos + 1;
        return;
      }
      while (true) {
        this.readString();
        this.expect(":");
        this.skipValue();
        this.skipWhitespace();
        const next = this.peek();
        if (next === ",") {
          this.pos = this.pos + 1;
          continue;
        }
        this.expect("}");
        return;
      }
    }
    if (ch === "[") {
      this.pos = this.pos + 1;
      this.skipWhitespace();
      if (this.peek() === "]") {
        this.pos = this.pos + 1;
        return;
      }
      while (true) {
        this.skipValue();
        this.skipWhitespace();
        const next = this.peek();
        if (next === ",") {
          this.pos = this.pos + 1;
          continue;
        }
        this.expect("]");
        return;
      }
    }
    if (ch === "\"") {
      this.readString();
      return;
    }
    if (ch === "t") {
      this.readLiteral("true");
      return;
    }
    if (ch === "f") {
      this.readLiteral("false");
      return;
    }
    if (ch === "n") {
      this.readLiteral("null");
      return;
    }
    while (this.pos < this.text.length) {
      const digit = this.text.charAt(this.pos);
      const isNumber = (digit >= "0" && digit <= "9") || digit === "-" || digit === "+" || digit === "." ||
        digit === "e" || digit === "E";
      if (!isNumber) break;
      this.pos = this.pos + 1;
    }
  }

  private readLiteral(literal: string): void {
    if (this.text.startsWith(literal, this.pos)) {
      this.pos = this.pos + literal.length;
      return;
    }
    throw new AiMessagePartDecodeError("unexpected literal at " + this.position());
  }
}

/** 一个 part 对象里所有可能出现字段的原始值（undefined = 键不存在）。 */
class PartSlots {
  type: string | null | undefined = undefined;
  text: string | null | undefined = undefined;
  toolCallId: string | null | undefined = undefined;
  toolName: string | null | undefined = undefined;
  input: string | null | undefined = undefined;
  output: string | null | undefined = undefined;
  approvalState: string | null | undefined = undefined;
  rawType: string | null | undefined = undefined;
  metadata: string | null | undefined = undefined;
  bookUrl: string | null | undefined = undefined;
  name: string | null | undefined = undefined;
  author: string | null | undefined = undefined;
  origin: string | null | undefined = undefined;
  coverPath: string | null | undefined = undefined;
  latestChapterTitle: string | null | undefined = undefined;
  currentChapterTitle: string | null | undefined = undefined;
  intro: string | null | undefined = undefined;
  id: string | null | undefined = undefined;
  argumentsJson: string | null | undefined = undefined;
  callId: string | null | undefined = undefined;
  content: string | null | undefined = undefined;
}

function readNullableString(cursor: JsonCursor): string | null {
  cursor.skipWhitespace();
  if (cursor.peek() === "n") {
    cursor.skipValue();
    return null;
  }
  return cursor.readString();
}

function readPartObject(cursor: JsonCursor): AiMessagePart {
  cursor.expect("{");
  const slots = new PartSlots();
  cursor.skipWhitespace();
  if (cursor.peek() === "}") {
    cursor.expect("}");
    throw new AiMessagePartDecodeError("missing class discriminator");
  }
  while (true) {
    cursor.skipWhitespace();
    const key = cursor.readString();
    cursor.expect(":");
    cursor.skipWhitespace();
    if (key === "type") {
      slots.type = readNullableString(cursor);
    } else if (key === "text") {
      slots.text = readNullableString(cursor);
    } else if (key === "toolCallId") {
      slots.toolCallId = readNullableString(cursor);
    } else if (key === "toolName") {
      slots.toolName = readNullableString(cursor);
    } else if (key === "input") {
      slots.input = readNullableString(cursor);
    } else if (key === "output") {
      slots.output = readNullableString(cursor);
    } else if (key === "approvalState") {
      slots.approvalState = readNullableString(cursor);
    } else if (key === "rawType") {
      slots.rawType = readNullableString(cursor);
    } else if (key === "metadata") {
      slots.metadata = readNullableString(cursor);
    } else if (key === "bookUrl") {
      slots.bookUrl = readNullableString(cursor);
    } else if (key === "name") {
      slots.name = readNullableString(cursor);
    } else if (key === "author") {
      slots.author = readNullableString(cursor);
    } else if (key === "origin") {
      slots.origin = readNullableString(cursor);
    } else if (key === "coverPath") {
      slots.coverPath = readNullableString(cursor);
    } else if (key === "latestChapterTitle") {
      slots.latestChapterTitle = readNullableString(cursor);
    } else if (key === "currentChapterTitle") {
      slots.currentChapterTitle = readNullableString(cursor);
    } else if (key === "intro") {
      slots.intro = readNullableString(cursor);
    } else if (key === "id") {
      slots.id = readNullableString(cursor);
    } else if (key === "arguments") {
      slots.argumentsJson = readNullableString(cursor);
    } else if (key === "callId") {
      slots.callId = readNullableString(cursor);
    } else if (key === "content") {
      slots.content = readNullableString(cursor);
    } else {
      cursor.skipValue();
    }
    cursor.skipWhitespace();
    const next = cursor.peek();
    if (next === ",") {
      cursor.skipWhitespace();
      cursor.expect(",");
      continue;
    }
    cursor.expect("}");
    return buildPart(slots);
  }
}

function requiredString(value: string | null | undefined, field: string): string {
  if (value === undefined) throw new AiMessagePartDecodeError("missing field " + field);
  if (value === null) throw new AiMessagePartDecodeError("null field " + field);
  return value;
}

function optionalString(value: string | null | undefined, fallback: string): string {
  if (value === undefined || value === null) return fallback;
  return value;
}

function buildPart(slots: PartSlots): AiMessagePart {
  const type = requiredString(slots.type, "type");
  if (type === "text") {
    return new AiMessagePartText(requiredString(slots.text, "text"));
  }
  if (type === "reasoning") {
    return new AiMessagePartReasoning(requiredString(slots.text, "text"));
  }
  if (type === "tool") {
    const stateName = optionalString(slots.approvalState, "auto");
    const state = approvalStateFromSerialName(stateName);
    if (state === null) throw new AiMessagePartDecodeError("bad approvalState " + stateName);
    return new AiMessagePartTool(
      requiredString(slots.toolCallId, "toolCallId"),
      requiredString(slots.toolName, "toolName"),
      requiredString(slots.input, "input"),
      optionalString(slots.output, ""),
      state,
      optionalString(slots.rawType, "tool_call"),
      slots.metadata === undefined ? null : slots.metadata
    );
  }
  if (type === "book_result") {
    return new AiMessagePartBookResult(
      requiredString(slots.bookUrl, "bookUrl"),
      requiredString(slots.name, "name"),
      requiredString(slots.author, "author"),
      slots.origin === undefined ? null : slots.origin,
      slots.coverPath === undefined ? null : slots.coverPath,
      slots.latestChapterTitle === undefined ? null : slots.latestChapterTitle,
      slots.currentChapterTitle === undefined ? null : slots.currentChapterTitle,
      slots.intro === undefined ? null : slots.intro
    );
  }
  if (type === "tool_call") {
    const stateName = optionalString(slots.approvalState, "auto");
    const state = approvalStateFromSerialName(stateName);
    if (state === null) throw new AiMessagePartDecodeError("bad approvalState " + stateName);
    return new AiMessagePartToolCall(
      requiredString(slots.id, "id"),
      requiredString(slots.name, "name"),
      requiredString(slots.argumentsJson, "arguments"),
      optionalString(slots.rawType, "tool_call"),
      state
    );
  }
  if (type === "tool_result") {
    return new AiMessagePartToolResult(
      requiredString(slots.callId, "callId"),
      requiredString(slots.name, "name"),
      requiredString(slots.content, "content")
    );
  }
  throw new AiMessagePartDecodeError("unknown type " + type);
}

function readParts(partsJson: string): AiMessagePart[] {
  const cursor = new JsonCursor(partsJson);
  cursor.skipWhitespace();
  cursor.expect("[");
  const parts: AiMessagePart[] = [];
  cursor.skipWhitespace();
  if (cursor.peek() === "]") {
    cursor.expect("]");
  } else {
    while (true) {
      parts.push(readPartObject(cursor));
      cursor.skipWhitespace();
      const next = cursor.peek();
      if (next === ",") {
        cursor.expect(",");
        continue;
      }
      cursor.expect("]");
      break;
    }
  }
  if (!cursor.atEnd()) throw new AiMessagePartDecodeError("trailing content");
  return parts;
}
