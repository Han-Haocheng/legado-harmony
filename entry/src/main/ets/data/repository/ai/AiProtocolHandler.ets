/**
 * 上游 `data/repository/ai/AiProtocolHandler.kt`（29 行）逐行转写。
 *
 * 三个方法：非流式生成、流式生成（emitEvent 回调）、列模型。
 * ArkTS：`Result<T>` 用「返回值 + throw」表达（上游 generate 返回 Result，本端失败直接抛
 * AiHttpException/IOException，调用方 AiRetryUtils.run 统一处理）；emitEvent 是同步回调。
 */
import {
  AiAvailableModel, AiGenerateRequest, AiGenerateResponse, AiProviderConfig
} from '../../../domain/model/AiModels';
import { AiStreamEvent, AiStreamEventContent, AiStreamEventReasoning, AiStreamEventToolCallDelta } from '../../../domain/gateway/AiTextGateway';


export interface AiProtocolHandler {
  /** 支持的协议标识集合 */
  protocols(): string[];

  /** 单次（非流式）文本生成 */
  generate(request: AiGenerateRequest): Promise<AiGenerateResponse>;

  /** 流式生成：每收到一条增量调用一次 emitEvent；结束即 resolve */
  stream(request: AiGenerateRequest, emitEvent: (event: AiStreamEvent) => void): Promise<void>;

  /** 拉取 provider 的可用模型 */
  fetchModels(provider: AiProviderConfig): Promise<AiAvailableModel[]>;

  /** 取消正在进行的流式请求（本端扩展：平台没有协程取消） */
  cancel(): void;
}
