/**
 * 上游 `data/repository/ai/AiReasoningRequest.kt`（72 行）逐行转写：按协议拼思考参数。
 *
 * 三条规则（与上游一致，含 DeepSeek 模型级开关）：
 *  1. DeepSeek Flash / V4 系列有独立开关：thinking.type=disabled/enabled；
 *     Responses 协议用 reasoning.effort；Anthropic 协议额外写 output_config.effort；
 *  2. 其它模型只有声明了 reasoning 能力才写参数：chat 用 reasoning_effort、responses 用
 *     reasoning{summary:auto, effort}、anthropic 用 thinking{adaptive,display:summarized}+output_config；
 *  3. 能力位缺失时 Anthropic 退回 temperature（不写 thinking），与上游一致。
 *
 * ArkTS：用 Map<string, Object> 承载请求体片段（handlers 再序列化），不用对象字面量。
 */
import { AiGenerationParams, AiGenerateRequest, AiProviderConfig, AiProtocol, AiProviderConfig as Provider,
  AiReasoningLevel } from '../../../domain/model/AiModels';
import { hasReasoningCapability } from './AiSseUtils';

const DEEPSEEK_V4: RegExp = /^deepseek-v4(?:[.:-]|$)/;

/** 上游 deepSeekReasoningParameters()：非 DeepSeek Flash/V4 返回 null */
export function deepSeekReasoningParameters(request: AiGenerateRequest): Map<string, Object> | null {
  const provider: AiProviderConfig = request.model.provider;
  const fullId: string = request.model.modelId.toLowerCase();
  const slash: number = fullId.lastIndexOf('/');
  const id: string = slash >= 0 ? fullId.substring(slash + 1) : fullId;
  const modern: boolean = id === 'deepseek-flash' || id.startsWith('deepseek-flash-')
    || id.startsWith('deepseek-flash:') || DEEPSEEK_V4.test(id);
  const protocolOk: boolean = provider.protocol === AiProtocol.OPENAI_CHAT_COMPLETIONS
    || provider.protocol === AiProtocol.OPENAI_RESPONSES
    || provider.protocol === AiProtocol.ANTHROPIC_MESSAGES;
  if (!modern || !protocolOk) {
    return null;
  }
  const level: string = request.params.reasoningLevel;
  if (level === AiReasoningLevel.AUTO) {
    return new Map<string, Object>();
  }
  let effort: string = 'max';
  if (level === AiReasoningLevel.OFF) {
    effort = 'none';
  } else if (level === AiReasoningLevel.LOW) {
    effort = 'low';
  } else if (level === AiReasoningLevel.MEDIUM || level === AiReasoningLevel.HIGH
    || level === AiReasoningLevel.XHIGH) {
    effort = 'high';
  }
  const params: Map<string, Object> = new Map<string, Object>();
  if (provider.protocol === AiProtocol.OPENAI_RESPONSES) {
    const reasoning: Map<string, Object> = new Map<string, Object>();
    reasoning.set('effort', effort);
    params.set('reasoning', reasoning);
    return params;
  }
  const thinking: Map<string, Object> = new Map<string, Object>();
  thinking.set('type', level === AiReasoningLevel.OFF ? 'disabled' : 'enabled');
  params.set('thinking', thinking);
  if (level !== AiReasoningLevel.OFF) {
    if (provider.protocol === AiProtocol.ANTHROPIC_MESSAGES) {
      const outputConfig: Map<string, Object> = new Map<string, Object>();
      outputConfig.set('effort', effort);
      params.set('output_config', outputConfig);
    } else {
      params.set('reasoning_effort', effort);
    }
  }
  return params;
}

/** 上游 applyChatReasoning(request)：把思考参数写进 chat completions 请求体 */
export function applyChatReasoning(body: Map<string, Object>, request: AiGenerateRequest): void {
  const deepSeek: Map<string, Object> | null = deepSeekReasoningParameters(request);
  if (deepSeek !== null) {
    copyInto(body, deepSeek);
    return;
  }
  if (hasReasoningCapability(request.model.capabilities)) {
    const effort: string | null = AiReasoningLevel.effortFor(request.params.reasoningLevel,
      request.model.provider);
    if (effort !== null) {
      body.set('reasoning_effort', effort);
    }
  }
}

/** 上游 applyResponsesReasoning(request) */
export function applyResponsesReasoning(body: Map<string, Object>, request: AiGenerateRequest): void {
  const deepSeek: Map<string, Object> | null = deepSeekReasoningParameters(request);
  if (deepSeek !== null) {
    copyInto(body, deepSeek);
    return;
  }
  if (hasReasoningCapability(request.model.capabilities)) {
    const reasoning: Map<string, Object> = new Map<string, Object>();
    reasoning.set('summary', 'auto');
    const effort: string | null = AiReasoningLevel.effortFor(request.params.reasoningLevel,
      request.model.provider);
    if (effort !== null) {
      reasoning.set('effort', effort);
    }
    body.set('reasoning', reasoning);
  }
}

/** 上游 applyAnthropicReasoning(request) */
export function applyAnthropicReasoning(body: Map<string, Object>, request: AiGenerateRequest): void {
  const params: AiGenerationParams = request.params;
  const deepSeek: Map<string, Object> | null = deepSeekReasoningParameters(request);
  if (deepSeek !== null) {
    copyInto(body, deepSeek);
    if (params.reasoningLevel === AiReasoningLevel.OFF && params.temperature !== null) {
      body.set('temperature', params.temperature);
    }
    return;
  }
  const level: string = params.reasoningLevel;
  if (hasReasoningCapability(request.model.capabilities)) {
    const thinking: Map<string, Object> = new Map<string, Object>();
    thinking.set('type', level === AiReasoningLevel.OFF ? 'disabled' : 'adaptive');
    if (level !== AiReasoningLevel.OFF) {
      thinking.set('display', 'summarized');
    }
    body.set('thinking', thinking);
    const effort: string | null = AiReasoningLevel.effortFor(level, request.model.provider);
    if (effort !== null) {
      const outputConfig: Map<string, Object> = new Map<string, Object>();
      outputConfig.set('effort', effort);
      body.set('output_config', outputConfig);
    }
  } else if (params.temperature !== null) {
    body.set('temperature', params.temperature);
  }
}

function copyInto(target: Map<string, Object>, source: Map<string, Object>): void {
  const keys: string[] = Array.from(source.keys());
  for (const key of keys) {
    const value: Object | undefined = source.get(key);
    if (value !== undefined) {
      target.set(key, value);
    }
  }
}
