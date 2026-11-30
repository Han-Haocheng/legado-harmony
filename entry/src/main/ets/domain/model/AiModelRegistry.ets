import { AiCapability } from './AiModels';
import { AiImageModels } from './AiImageModels';

/**
 * AiModelRegistry —— 上游 domain/model/AiModelRegistry.kt（120 行，1 个 object）逐项复刻。
 *
 * 上游注释（语义要保留）：轻量模型能力登记表，灵感来自 RikkaHub 的 ModelRegistry；用 token 模式匹配
 * 从模型 ID 推断能力（tools / reasoning / vision / streaming）。用于模型导入时自动填 capabilities，
 * 以及构造请求时决定发哪些参数。
 *
 * 形态差异（本仓 object 口径，按裁定落静态类而非导出函数）：
 *  - object AiModelRegistry -> 类 + 静态方法；
 *  - 上游 private data class ModelPattern -> 私有类（仅本文件使用，不导出）；
 *  - Set<String> -> string[]（与 domain/model/AiImageModels.ets 同口径）。
 */
class ModelPattern {
  readonly tokens: string[];
  readonly notTokens: string[];
  readonly exactIds: string[];
  readonly capabilities: string[];

  constructor(tokens: string[], notTokens: string[], exactIds: string[], capabilities: string[]) {
    this.tokens = tokens;
    this.notTokens = notTokens;
    this.exactIds = exactIds;
    this.capabilities = capabilities;
  }
}

export class AiModelRegistry {
  /** 上游 private val patterns: List<ModelPattern>（16 条，顺序即匹配优先级；命中 token 最多者优先） */
  private static patterns(): ModelPattern[] {
    return [
      new ModelPattern(['gpt-5'], [], [], [AiCapability.TOOLS, AiCapability.REASONING, AiCapability.VISION, AiCapability.STREAMING]),
      new ModelPattern(['gpt'], ['gpt-5'], [], [AiCapability.TOOLS, AiCapability.VISION, AiCapability.STREAMING]),
      new ModelPattern(['o1'], ['mini'], [], [AiCapability.TOOLS, AiCapability.REASONING, AiCapability.STREAMING]),
      new ModelPattern(['o3'], [], [], [AiCapability.TOOLS, AiCapability.REASONING, AiCapability.STREAMING]),
      new ModelPattern(['o4'], [], [], [AiCapability.TOOLS, AiCapability.REASONING, AiCapability.STREAMING]),
      new ModelPattern(['claude'], [], [], [AiCapability.TOOLS, AiCapability.REASONING, AiCapability.VISION, AiCapability.STREAMING]),
      new ModelPattern(['deepseek', 'reasoner'], [], [], [AiCapability.REASONING, AiCapability.STREAMING]),
      new ModelPattern(['deepseek'], ['reasoner'], [], [AiCapability.TOOLS, AiCapability.REASONING, AiCapability.STREAMING]),
      new ModelPattern(['gemini'], [], [], [AiCapability.TOOLS, AiCapability.REASONING, AiCapability.VISION, AiCapability.STREAMING]),
      new ModelPattern(['mimo'], [], [], [AiCapability.TOOLS, AiCapability.REASONING, AiCapability.STREAMING]),
      new ModelPattern(['qwen'], [], [], [AiCapability.TOOLS, AiCapability.STREAMING]),
      new ModelPattern(['grok'], [], [], [AiCapability.TOOLS, AiCapability.VISION, AiCapability.STREAMING]),
      new ModelPattern(['doubao'], [], [], [AiCapability.TOOLS, AiCapability.STREAMING]),
      new ModelPattern(['kimi'], [], [], [AiCapability.TOOLS, AiCapability.STREAMING]),
      new ModelPattern(['step'], [], [], [AiCapability.TOOLS, AiCapability.STREAMING]),
      new ModelPattern(['glm'], [], [], [AiCapability.TOOLS, AiCapability.STREAMING])
    ];
  }

  /**
   * 上游 fun inferCapabilities(modelId: String): Set<String>
   * 先由图片模型表（AiImageModels.inferCapabilities）认领；否则按 token 取最高分模式的 capabilities；
   * 一条都不命中时回落 streaming。
   */
  static inferCapabilities(modelId: string): string[] {
    const fromImage: string[] | null = AiImageModels.inferCapabilities(modelId);
    if (fromImage !== null) {
      return fromImage;
    }
    const lower: string = modelId.toLowerCase();
    let best: ModelPattern | null = null;
    let bestScore: number = 0;
    const all: ModelPattern[] = AiModelRegistry.patterns();
    for (let i = 0; i < all.length; i++) {
      const pattern: ModelPattern = all[i];
      if (pattern.exactIds.length > 0 && pattern.exactIds.includes(modelId)) {
        return pattern.capabilities;
      }
      let excluded: boolean = false;
      for (let j = 0; j < pattern.notTokens.length; j++) {
        if (lower.includes(pattern.notTokens[j])) {
          excluded = true;
          break;
        }
      }
      if (excluded) {
        continue;
      }
      let allTokensHit: boolean = true;
      for (let j = 0; j < pattern.tokens.length; j++) {
        if (!lower.includes(pattern.tokens[j])) {
          allTokensHit = false;
          break;
        }
      }
      if (allTokensHit && pattern.tokens.length > bestScore) {
        best = pattern;
        bestScore = pattern.tokens.length;
      }
    }
    return best === null ? [AiCapability.STREAMING] : best.capabilities;
  }
}
