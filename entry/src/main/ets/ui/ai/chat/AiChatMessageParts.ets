/**
 * 渲染分组：上游 `ui/ai/chat/AiChatMessageParts.kt`（57 行）逐行转写。
 *
 * 把一段消息的分片序列折成「思考块 + 内容块」：连续的 reasoning / tool 分片合成一个 ThinkingBlock，
 * 其它分片（文本 / 书卡）各自成为 ContentBlock，顺序保持。思考块带 thinkingDurationSeconds（模型思考耗时），
 * 用于卡片标题「思考了 N 秒」。
 */
import {
  AiBookResultPart, AiMessagePart, AiReasoningPart, AiToolPart, AiTextPart
} from '../../../domain/model/AiMessageParts';

/** 思考块里的一个步骤：推理文本或一次工具调用（上游 AiThinkingStep） */
export class AiThinkingStep {
  /** 'reasoning' | 'tool' */
  readonly kind: string;
  readonly text: string;
  readonly tool: AiToolPart | null;

  private constructor(kind: string, text: string, tool: AiToolPart | null) {
    this.kind = kind;
    this.text = text;
    this.tool = tool;
  }

  static reasoning(text: string): AiThinkingStep {
    return new AiThinkingStep('reasoning', text, null);
  }

  static tool(part: AiToolPart): AiThinkingStep {
    return new AiThinkingStep('tool', '', part);
  }
}

/** 渲染块：思考块或单个内容块（上游 AiMessagePartBlock） */
export class AiMessagePartBlock {
  /** 'thinking' | 'content' */
  readonly kind: string;
  readonly steps: AiThinkingStep[];
  readonly part: AiMessagePart | null;
  readonly index: number;
  readonly durationSeconds: number;

  private constructor(kind: string, steps: AiThinkingStep[], part: AiMessagePart | null,
    index: number, durationSeconds: number) {
    this.kind = kind;
    this.steps = steps;
    this.part = part;
    this.index = index;
    this.durationSeconds = durationSeconds;
  }

  static thinking(steps: AiThinkingStep[], durationSeconds: number): AiMessagePartBlock {
    return new AiMessagePartBlock('thinking', steps, null, -1, durationSeconds);
  }

  static content(part: AiMessagePart, index: number): AiMessagePartBlock {
    return new AiMessagePartBlock('content', [], part, index, 0);
  }
}

/** 上游 fun List<AiMessagePart>.groupMessageParts(thinkingDurationSeconds = 0) */
export function groupMessageParts(parts: AiMessagePart[],
  thinkingDurationSeconds: number = 0): AiMessagePartBlock[] {
  const result: AiMessagePartBlock[] = [];
  let currentSteps: AiThinkingStep[] = [];
  for (let index = 0; index < parts.length; index++) {
    const part: AiMessagePart = parts[index];
    if (part instanceof AiReasoningPart) {
      currentSteps.push(AiThinkingStep.reasoning((part as AiReasoningPart).text));
      continue;
    }
    if (part instanceof AiToolPart) {
      currentSteps.push(AiThinkingStep.tool(part as AiToolPart));
      continue;
    }
    if (currentSteps.length > 0) {
      result.push(AiMessagePartBlock.thinking(currentSteps.slice(), thinkingDurationSeconds));
      currentSteps = [];
    }
    result.push(AiMessagePartBlock.content(part, index));
  }
  if (currentSteps.length > 0) {
    result.push(AiMessagePartBlock.thinking(currentSteps.slice(), thinkingDurationSeconds));
  }
  return result;
}

/** 便捷：这段分片里是否有可见正文（文本非空或书卡） */
export function hasVisibleContent(parts: AiMessagePart[]): boolean {
  for (const part of parts) {
    if (part instanceof AiTextPart && (part as AiTextPart).text.trim().length > 0) {
      return true;
    }
    if (part instanceof AiBookResultPart) {
      return true;
    }
  }
  return false;
}
