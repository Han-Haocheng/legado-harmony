/**
 * MangaTranslationDeps —— 两个上游领域类型的最小落地，**临时归属本目录**。
 *
 * 为什么在这儿：domain/model/manga 的翻译/排版模型依赖 `AiReasoningLevel.OFF.storageValue` 与
 * `TranslationConstants.PROVIDER_GOOGLE`，而这两个类型分别属于 AI 领域与通用翻译领域，本轮未落地。
 * 按 Lead 口径就地定义、不阻塞；等正式实现在各自目录落地后，把 MangaTranslation.ets 的 import 改回去并删掉本文件。
 *
 * 上游出处：
 *  - AiReasoningLevel：domain/model/AiModels.kt L261-272（枚举值、effort、budgetTokens、storageValue、isEnabled）
 *  - TranslationConstants：domain/model/TranslationConstants.kt L3-13（provider 常量与列表）
 * 未搬：AiReasoningLevel.effortFor(provider)（依赖 AiProviderConfig，属 AI 领域）。
 */

export enum AiReasoningLevel { OFF, AUTO, LOW, MEDIUM, HIGH, XHIGH, MAX }

/** 上游 val effort: String */
export function aiReasoningLevelEffort(level: AiReasoningLevel): string {
  switch (level) {
    case AiReasoningLevel.OFF: return 'none';
    case AiReasoningLevel.AUTO: return 'auto';
    case AiReasoningLevel.LOW: return 'low';
    case AiReasoningLevel.MEDIUM: return 'medium';
    case AiReasoningLevel.HIGH: return 'high';
    case AiReasoningLevel.XHIGH: return 'xhigh';
    case AiReasoningLevel.MAX: return 'max';
    default: return 'none';
  }
}

/** 上游 val budgetTokens: Int */
export function aiReasoningLevelBudgetTokens(level: AiReasoningLevel): number {
  switch (level) {
    case AiReasoningLevel.OFF: return 0;
    case AiReasoningLevel.AUTO: return -1;
    case AiReasoningLevel.LOW: return 1000;
    case AiReasoningLevel.MEDIUM: return 2000;
    case AiReasoningLevel.HIGH: return 8000;
    case AiReasoningLevel.XHIGH: return 16000;
    case AiReasoningLevel.MAX: return 32000;
    default: return 0;
  }
}

/** 上游 val storageValue: String get() = name.lowercase() */
export function aiReasoningLevelStorageValue(level: AiReasoningLevel): string {
  return AiReasoningLevel[level].toLowerCase();
}

/** 上游 val isEnabled: Boolean get() = this != OFF */
export function aiReasoningLevelIsEnabled(level: AiReasoningLevel): boolean {
  return level !== AiReasoningLevel.OFF;
}

export class TranslationConstants {
  static readonly PROVIDER_OPENAI: string = 'openai';
  static readonly PROVIDER_APP_AI: string = 'app_ai';
  static readonly PROVIDER_GOOGLE: string = 'google';
  static readonly MIN_TEMPERATURE: number = 0;
  static readonly MAX_TEMPERATURE: number = 2;
  static readonly DEFAULT_TEMPERATURE: number = 0.7;

  static providerValues(): string[] {
    return [TranslationConstants.PROVIDER_GOOGLE, TranslationConstants.PROVIDER_APP_AI];
  }
}
