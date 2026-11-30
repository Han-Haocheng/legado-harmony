import { AiProviderRegistry } from './ai/AiProviderRegistry';
import { OpenAiChatHandler } from './ai/OpenAiChatHandler';
import { OpenAiResponsesHandler } from './ai/OpenAiResponsesHandler';
import { AnthropicHandler } from './ai/AnthropicHandler';
import {
  AiAvailableModel,
  AiGenerateRequest,
  AiGenerateResponse,
  AiProtocol,
  AiProviderConfig,
  AiStreamEvent as ModelStreamEvent
} from '../../domain/model/AiModels';
import {
  AiStreamEvent as GatewayStreamEvent, AiStreamEventContent, AiStreamEventReasoning,
  AiStreamEventToolCallDelta, AiStreamListener, AiTextGateway
} from '../../domain/gateway/AiTextGateway';

/**
 * AI 文本生成仓储。上游：`app/src/main/java/io/legado/app/data/repository/AiTextRepositoryImpl.kt`（50 行）。
 *
 * 1:1 口径：类名、方法名、参数顺序一致；上游 `Flow<AiStreamEvent>` → 本端「emit 回调 + Promise」，
 * 上游 `Result<T>` → 本端直接返回 T、异常抛出（生态里没有 Result 类型），调用方按 try/catch 处理。
 * TODO(依赖缺口)：上游 `AiImageModels.outputCapabilities`（domain/model/AiImageModels.kt）尚未转写，
 *   图生文模型的输出能力集合先按 `IMAGE_OUTPUT_CAPABILITIES` 常量近似；补 AiImageModels 后改用其常量。
 */
const IMAGE_OUTPUT_CAPABILITIES: string[] = ['image', 'image_output', 'image_generation'];

export class AiTextRepositoryImpl implements AiTextGateway {
  private readonly registry: AiProviderRegistry;

  constructor() {
    this.registry = new AiProviderRegistry([
      new OpenAiChatHandler(),
      new OpenAiResponsesHandler(),
      new AnthropicHandler()
    ]);
  }

  /** 上游 override suspend fun generate(request): Result<AiGenerateResponse> */
  async generate(request: AiGenerateRequest): Promise<AiGenerateResponse> {
    AiTextRepositoryImpl.assertTextModel(request);
    return await this.registry.handlerFor(request.model.provider.protocol).generate(request);
  }

  /** 上游 override fun generateStream(request): Flow<AiStreamEvent>（本端投影成 AiStreamListener 回调） */
  async generateStream(request: AiGenerateRequest, listener: AiStreamListener): Promise<void> {
    AiTextRepositoryImpl.assertTextModel(request);
    await this.registry.handlerFor(request.model.provider.protocol)
      .stream(request, (event: ModelStreamEvent): void => {
        // 两套同名事件：domain/model 是 handler 的生产类型，domain/gateway 是网关的消费类型
        listener.onEvent(AiTextRepositoryImpl.toGatewayEvent(event));
      });
    listener.onComplete();
  }

  /** 生产事件 → 网关事件（字段一一对应，纯搬运） */
  private static toGatewayEvent(event: ModelStreamEvent): GatewayStreamEvent {
    if (event.kind === 'content') {
      return new AiStreamEventContent(event.text);
    }
    if (event.kind === 'reasoning') {
      return new AiStreamEventReasoning(event.text);
    }
    return new AiStreamEventToolCallDelta(event.toolCallId, event.toolIndex, event.toolName,
      event.argumentsDelta, event.rawType);
  }

  /** 上游 override suspend fun fetchModels(provider): Result<List<AiAvailableModel>> */
  async fetchModels(provider: AiProviderConfig): Promise<AiAvailableModel[]> {
    return await this.registry.handlerFor(provider.protocol).fetchModels(provider);
  }

  /**
   * 上游 require(...)：图生文模型必须走图片服务。
   * 两段校验：协议不在 AiProtocol.imageProtocols()，且模型能力不含图片输出能力。
   */
  private static assertTextModel(request: AiGenerateRequest): void {
    const protocol: string = request.model.provider.protocol;
    const imageProtocols: string[] = AiProtocol.imageProtocols();
    if (imageProtocols.indexOf(protocol) >= 0) {
      throw new Error('Use the image service for image output models');
    }
    for (const capability of request.model.capabilities) {
      if (IMAGE_OUTPUT_CAPABILITIES.indexOf(capability) >= 0) {
        throw new Error('Use the image service for image output models');
      }
    }
  }
}
