import { AiCapability, AiImageInput, AiModelConfig, AiProtocol } from './AiModels';

/**
 * AiImageModels —— 上游 domain/model/AiImageModels.kt（49 行，6 个成员 + 2 个类型）逐项复刻。
 *
 * 形态差异：
 *  - Kotlin object 的成员 -> 静态成员（同名）；val outputCapabilities: Set<String> -> string[]；
 *  - Set<String> / Set<String>? -> string[] / string[] | null（ArkTS 侧判断用 includes，语义不变）；
 *  - ByteArray -> Uint8Array。
 * 上游注释（语义要保留）：图片输出能力与 VISION（图片输入）是两件事；无法识别的模型名保留
 * 用户可配置性（返回 null 而不是猜一个能力集）。
 */
export class AiImageModels {
  /** 存储用来源标记，向服务调用方暴露有效能力前会被剔除 */
  static readonly EXPLICIT_CAPABILITIES: string = '_explicit_capabilities';

  static readonly outputCapabilities: string[] = [
    AiCapability.IMAGE_GENERATION, AiCapability.IMAGE_EDITING
  ];

  /** 上游 fun inferCapabilities(modelId: String): Set<String>? —— 认不出返回 null */
  static inferCapabilities(modelId: string): string[] | null {
    const id: string = modelId.toLowerCase();
    if (id.includes('qwen-image-edit')) {
      return [AiCapability.IMAGE_EDITING, AiCapability.VISION];
    }
    if (id.includes('gpt-image') || id.includes('seedream') || id.includes('grok-imagine-image')
      || (id.includes('gemini') && (id.includes('image') || id.includes('nano-banana')))
      || id.includes('qwen-image-2')) {
      return AiImageModels.outputCapabilities.concat([AiCapability.VISION]);
    }
    if (id.includes('dall-e') || id.startsWith('imagen-') || id.includes('/imagen-')
      || id.includes('qwen-image')) {
      return [AiCapability.IMAGE_GENERATION];
    }
    return null;
  }

  /**
   * 上游 fun capabilities(modelId: String, stored: String): Set<String>
   * 旧图片档案可能被误判成 GPT/Gemini 文本模型，所以这里优先相信显式标记。
   */
  static capabilities(modelId: string, stored: string): string[] {
    const saved: string[] = [];
    const parts: string[] = stored.split(',');
    for (let i = 0; i < parts.length; i++) {
      const trimmed: string = parts[i].trim();
      if (trimmed.length > 0) {
        saved.push(trimmed);
      }
    }
    if (saved.includes(AiImageModels.EXPLICIT_CAPABILITIES)) {
      return saved.filter((it: string) => it !== AiImageModels.EXPLICIT_CAPABILITIES);
    }
    let hasOutputCapability: boolean = false;
    for (let i = 0; i < saved.length; i++) {
      if (AiImageModels.outputCapabilities.includes(saved[i])) {
        hasOutputCapability = true;
        break;
      }
    }
    if (!hasOutputCapability) {
      const inferred: string[] | null = AiImageModels.inferCapabilities(modelId);
      return inferred === null ? saved : inferred;
    }
    return saved;
  }

  /** 上游 fun isTextModel(protocol, modelId, stored): Boolean */
  static isTextModel(protocol: string, modelId: string, stored: string): boolean {
    const caps: string[] = AiImageModels.capabilities(modelId, stored);
    let hasOutputCapability: boolean = false;
    for (let i = 0; i < caps.length; i++) {
      if (AiImageModels.outputCapabilities.includes(caps[i])) {
        hasOutputCapability = true;
        break;
      }
    }
    return !AiProtocol.imageProtocols().includes(protocol)
      && AiImageModels.inferCapabilities(modelId) === null
      && !hasOutputCapability;
  }

  /** 上游 fun editProtocol(protocol: String): String? */
  static editProtocol(protocol: string): string | null {
    if (AiProtocol.imageProtocols().includes(protocol)) {
      return protocol;
    }
    if (protocol === AiProtocol.OPENAI_CHAT_COMPLETIONS || protocol === AiProtocol.OPENAI_RESPONSES) {
      return AiProtocol.OPENAI_IMAGES;
    }
    return null;
  }
}

/** 上游 data class AiImageRequest(model, prompt, image = null, endpointPath = null) */
export class AiImageRequest {
  readonly model: AiModelConfig;
  readonly prompt: string;
  readonly image: AiImageInput | null;
  readonly endpointPath: string | null;

  constructor(model: AiModelConfig, prompt: string, image: AiImageInput | null = null,
    endpointPath: string | null = null) {
    this.model = model;
    this.prompt = prompt;
    this.image = image;
    this.endpointPath = endpointPath;
  }

  toString(): string {
    return 'AiImageRequest(model=' + this.model.id + ', editing=' + String(this.image !== null) + ')';
  }
}

/** 上游 class AiImageResult(val bytes: ByteArray) */
export class AiImageResult {
  readonly bytes: Uint8Array;

  constructor(bytes: Uint8Array) {
    this.bytes = bytes;
  }

  toString(): string {
    return 'AiImageResult(' + String(this.bytes.length) + ' bytes)';
  }
}
