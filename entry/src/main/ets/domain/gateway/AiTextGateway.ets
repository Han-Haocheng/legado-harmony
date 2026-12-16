import {
  AiAvailableModel, AiGenerateRequest, AiGenerateResponse, AiProviderConfig
} from '../model/AiModels';

/**
 * AiTextGateway —— 上游 domain/gateway/AiTextGateway.kt（25 行，3 个方法 + 1 个 sealed 事件）逐项复刻。
 *
 * 形态差异：
 *  - 上游返回 Result<T>：本端 Promise 化——成功即 resolve、失败即 reject（不引入 Result 包装类）；
 *  - generateStream 的 Flow<AiStreamEvent> -> 回调监听（上层传 listener，逐事件回调）。
 *    为什么是回调而不是 Promise 数组：流式增量是「边生成边消费」，缓冲成数组就丢掉语义了；
 *    本仓已有同类做法（domain/gateway/ai/AiChatPorts.ets 的 AiChatDeltaListener 用函数字段）。
 *  - sealed interface AiStreamEvent -> abstract class + 3 个子类（同 AiMessageParts.ets 的判别联合写法）。
 */
export abstract class AiStreamEvent {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

export class AiStreamEventContent extends AiStreamEvent {
  readonly text: string;

  constructor(text: string) {
    super('Content');
    this.text = text;
  }
}

export class AiStreamEventReasoning extends AiStreamEvent {
  readonly text: string;

  constructor(text: string) {
    super('Reasoning');
    this.text = text;
  }
}

export class AiStreamEventToolCallDelta extends AiStreamEvent {
  readonly id: string | null;
  readonly index: number | null;
  readonly name: string | null;
  readonly argumentsDelta: string | null;
  readonly rawType: string;

  constructor(id: string | null, index: number | null, name: string | null,
    argumentsDelta: string | null, rawType: string) {
    super('ToolCallDelta');
    this.id = id;
    this.index = index;
    this.name = name;
    this.argumentsDelta = argumentsDelta;
    this.rawType = rawType;
  }
}

/** 上游 Flow<AiStreamEvent> 的消费端投影：用函数字段承载回调（ArkTS 严格模式不允许对象字面量实现带方法的接口） */
export class AiStreamListener {
  onEvent: (event: AiStreamEvent) => void = () => {};

  onError: (error: Error) => void = () => {};

  onComplete: () => void = () => {};
}

export interface AiTextGateway {
  /** 上游 suspend fun generate(request: AiGenerateRequest): Result<AiGenerateResponse>（失败走 reject） */
  generate(request: AiGenerateRequest): Promise<AiGenerateResponse>;

  /** 上游 fun generateStream(request: AiGenerateRequest): Flow<AiStreamEvent>（本端回调投影） */
  generateStream(request: AiGenerateRequest, listener: AiStreamListener): Promise<void>;

  /** 上游 suspend fun fetchModels(provider: AiProviderConfig): Result<List<AiAvailableModel>>（失败走 reject） */
  fetchModels(provider: AiProviderConfig): Promise<AiAvailableModel[]>;
}
