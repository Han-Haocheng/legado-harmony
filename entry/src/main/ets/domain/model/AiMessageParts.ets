/**
 * 消息分片模型：上游 `domain/model/AiMessageParts.kt`（178 行）的逐行转写。
 * （渲染分组见 chat/AiChatMessageParts.ets，对应上游 ui/ai/chat/AiChatMessageParts.kt）
 *
 * 上游是 sealed interface + kotlinx.serialization（classDiscriminator="type"，encodeDefaults=true，
 * explicitNulls=false），存库形态是 partsJson 字符串。ArkTS 没有 sealed interface / 无参序列化，用
 * 「基类 + kind + 子类」表达判别联合，用 AiMessagePartJson 手工编解码，**JSON 形状与上游逐字节对齐**：
 *   [{"type":"text","text":"..."},{"type":"reasoning","text":"..."},
 *    {"type":"tool","toolCallId":"..","toolName":"..","input":"..","output":"..",
 *     "approvalState":"auto","rawType":"tool_call"},
 *    {"type":"book_result","bookUrl":"..","name":"..","author":".."}]
 *  - encodeDefaults = true：默认值字段也要写出来（output/approvalState/rawType）；
 *  - explicitNulls = false：值为 null 的可空字段（metadata/origin/coverPath/...）整键省略；
 *  - decode 遇到未知 type / 坏 JSON 回退空数组（上游 runCatching{}.getOrElse{ emptyList() }）；
 *  - 旧的 tool_call / tool_result 分片在 decode 时迁移成统一 Tool 分片（上游 migrateLegacy）。
 */

/** 工具审批状态：上游 enum AiToolApprovalState（@SerialName 全小写） */
export class AiToolApprovalState {
  static readonly AUTO: string = 'auto';
  static readonly PENDING: string = 'pending';
  static readonly APPROVED: string = 'approved';
  static readonly DENIED: string = 'denied';
  static readonly ANSWERED: string = 'answered';

  /** 上游 canResumeExecution()：已审批（同意/拒绝/已回答）才能继续跑工具轮次 */
  static canResumeExecution(state: string): boolean {
    return state === AiToolApprovalState.APPROVED || state === AiToolApprovalState.DENIED
      || state === AiToolApprovalState.ANSWERED;
  }
}

/** 消息分片基类：kind 对应上游 @SerialName */
export abstract class AiMessagePart {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

export class AiTextPart extends AiMessagePart {
  readonly text: string;

  constructor(text: string) {
    super('text');
    this.text = text;
  }
}

export class AiReasoningPart extends AiMessagePart {
  readonly text: string;

  constructor(text: string) {
    super('reasoning');
    this.text = text;
  }
}

/** 统一工具分片：调用与结果合体（上游 Tool） */
export class AiToolPart extends AiMessagePart {
  readonly toolCallId: string;
  readonly toolName: string;
  readonly input: string;
  readonly output: string;
  readonly approvalState: string;
  readonly rawType: string;
  readonly metadata: string | null;

  constructor(toolCallId: string, toolName: string, input: string, output: string = '',
    approvalState: string = AiToolApprovalState.AUTO, rawType: string = 'tool_call',
    metadata: string | null = null) {
    super('tool');
    this.toolCallId = toolCallId;
    this.toolName = toolName;
    this.input = input;
    this.output = output;
    this.approvalState = approvalState;
    this.rawType = rawType;
    this.metadata = metadata;
  }
}

/** 书城结果分片（AI 回书时给出可点的书卡） */
export class AiBookResultPart extends AiMessagePart {
  readonly bookUrl: string;
  readonly name: string;
  readonly author: string;
  readonly origin: string | null;
  readonly coverPath: string | null;
  readonly latestChapterTitle: string | null;
  readonly currentChapterTitle: string | null;
  readonly intro: string | null;

  constructor(bookUrl: string, name: string, author: string, origin: string | null = null,
    coverPath: string | null = null, latestChapterTitle: string | null = null,
    currentChapterTitle: string | null = null, intro: string | null = null) {
    super('book_result');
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
/**
 * 上游 AiMessagePartJson：partsJson 编解码（形状见文件头）。
 * encode：默认值全写出、null 字段整键省略；decode：未知 type 忽略、坏 JSON 回退空数组、
 * 旧 tool_call / tool_result 迁移成统一 Tool。
 */
export class AiMessagePartJson {
  static encode(parts: AiMessagePart[]): string {
    const items: string[] = [];
    for (const part of parts) {
      items.push(AiMessagePartJson.encodePart(part));
    }
    return '[' + items.join(',') + ']';
  }

  static decode(partsJson: string): AiMessagePart[] {
    if (partsJson.trim().length === 0) {
      return [];
    }
    let raw: Object | null = null;
    try {
      raw = JSON.parse(partsJson) as Object;
    } catch (err) {
      return [];
    }
    if (raw === null || !Array.isArray(raw)) {
      return [];
    }
    const parts: AiMessagePart[] = [];
    const array: Object[] = raw as Object[];
    for (const item of array) {
      const part: AiMessagePart | null = AiMessagePartJson.decodePart(item);
      if (part !== null) {
        parts.push(part);
      }
    }
    return parts;
  }

  private static encodePart(part: AiMessagePart): string {
    if (part instanceof AiTextPart) {
      return '{"type":"text","text":' + JSON.stringify((part as AiTextPart).text) + '}';
    }
    if (part instanceof AiReasoningPart) {
      return '{"type":"reasoning","text":' + JSON.stringify((part as AiReasoningPart).text) + '}';
    }
    if (part instanceof AiToolPart) {
      const tool: AiToolPart = part as AiToolPart;
      let json: string = '{"type":"tool"'
        + ',"toolCallId":' + JSON.stringify(tool.toolCallId)
        + ',"toolName":' + JSON.stringify(tool.toolName)
        + ',"input":' + JSON.stringify(tool.input)
        + ',"output":' + JSON.stringify(tool.output)
        + ',"approvalState":' + JSON.stringify(tool.approvalState)
        + ',"rawType":' + JSON.stringify(tool.rawType);
      if (tool.metadata !== null) {
        const metadata: string = tool.metadata;
        json += ',"metadata":' + JSON.stringify(metadata);
      }
      return json + '}';
    }
    const book: AiBookResultPart = part as AiBookResultPart;
    let json: string = '{"type":"book_result"'
      + ',"bookUrl":' + JSON.stringify(book.bookUrl)
      + ',"name":' + JSON.stringify(book.name)
      + ',"author":' + JSON.stringify(book.author);
    if (book.origin !== null) {
      const origin: string = book.origin;
      json += ',"origin":' + JSON.stringify(origin);
    }
    if (book.coverPath !== null) {
      const coverPath: string = book.coverPath;
      json += ',"coverPath":' + JSON.stringify(coverPath);
    }
    if (book.latestChapterTitle !== null) {
      const latestChapterTitle: string = book.latestChapterTitle;
      json += ',"latestChapterTitle":' + JSON.stringify(latestChapterTitle);
    }
    if (book.currentChapterTitle !== null) {
      const currentChapterTitle: string = book.currentChapterTitle;
      json += ',"currentChapterTitle":' + JSON.stringify(currentChapterTitle);
    }
    if (book.intro !== null) {
      const intro: string = book.intro;
      json += ',"intro":' + JSON.stringify(intro);
    }
    return json + '}';
  }

  private static decodePart(item: Object): AiMessagePart | null {
    let record: Record<string, Object> | null = null;
    try {
      record = item as Record<string, Object>;
    } catch (err) {
      return null;
    }
    if (record === null) {
      return null;
    }
    const type: string = AiMessagePartJson.str(record, 'type');
    if (type === 'text') {
      return new AiTextPart(AiMessagePartJson.str(record, 'text'));
    }
    if (type === 'reasoning') {
      return new AiReasoningPart(AiMessagePartJson.str(record, 'text'));
    }
    if (type === 'tool') {
      return new AiToolPart(AiMessagePartJson.str(record, 'toolCallId'),
        AiMessagePartJson.str(record, 'toolName'), AiMessagePartJson.str(record, 'input'),
        AiMessagePartJson.str(record, 'output'),
        AiMessagePartJson.strOr(record, 'approvalState', AiToolApprovalState.AUTO),
        AiMessagePartJson.strOr(record, 'rawType', 'tool_call'),
        AiMessagePartJson.strOrNull(record, 'metadata'));
    }
    if (type === 'book_result') {
      return new AiBookResultPart(AiMessagePartJson.str(record, 'bookUrl'),
        AiMessagePartJson.str(record, 'name'), AiMessagePartJson.str(record, 'author'),
        AiMessagePartJson.strOrNull(record, 'origin'),
        AiMessagePartJson.strOrNull(record, 'coverPath'),
        AiMessagePartJson.strOrNull(record, 'latestChapterTitle'),
        AiMessagePartJson.strOrNull(record, 'currentChapterTitle'),
        AiMessagePartJson.strOrNull(record, 'intro'));
    }
    if (type === 'tool_call') {
      return new AiToolPart(AiMessagePartJson.str(record, 'id'),
        AiMessagePartJson.str(record, 'name'), AiMessagePartJson.str(record, 'arguments'),
        '', AiMessagePartJson.strOr(record, 'approvalState', AiToolApprovalState.AUTO),
        AiMessagePartJson.strOr(record, 'rawType', 'tool_call'),
        AiMessagePartJson.strOrNull(record, 'metadata'));
    }
    if (type === 'tool_result') {
      return new AiToolPart(AiMessagePartJson.str(record, 'callId'),
        AiMessagePartJson.str(record, 'name'), '', AiMessagePartJson.str(record, 'content'),
        AiToolApprovalState.AUTO, 'tool_result', null);
    }
    return null;
  }

  private static str(record: Record<string, Object>, key: string): string {
    const value: Object | undefined = record[key];
    return value === undefined || value === null ? '' : String(value);
  }

  private static strOr(record: Record<string, Object>, key: string, fallback: string): string {
    const value: Object | undefined = record[key];
    return value === undefined || value === null ? fallback : String(value);
  }

  private static strOrNull(record: Record<string, Object>, key: string): string | null {
    const value: Object | undefined = record[key];
    return value === undefined || value === null ? null : String(value);
  }
}
