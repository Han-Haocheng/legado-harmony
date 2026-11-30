/**
 * MangaTranslationDeps —— AiReasoningLevel 的最小落地，**临时归属本目录**。
 *
 * 为什么在这儿：domain/model/manga 的翻译模型依赖 `AiReasoningLevel.OFF.storageValue`，该类型属于 AI 领域，
 * 本轮未落地。按 Lead 口径就地定义、不阻塞；等 AI 领域正式实现落地后，把 MangaTranslation.ets 的 import 改回去并删掉本文件。
 *
 * TranslationConstants 已有规范实现 `domain/model/TranslationConstants.ets`，本文件改为 import，不再自带替身。
 *
 * 上游出处：domain/model/AiModels.kt L261-272（枚举值、effort、budgetTokens、storageValue、isEnabled）。
 * 未搬：AiReasoningLevel.effortFor(provider)（依赖 AiProviderConfig，属 AI 领域）。
 */
import { TranslationConstants } from '../TranslationConstants';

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
