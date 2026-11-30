import { TranslationConstants } from '../../../help/config/settings/TranslationConstants';

/**
 * TranslationSettings —— 上游 domain/model/settings/TranslationSettings.kt（11 行）逐项复刻。
 *
 * data class -> 带只读字段与默认值构造参数的类。
 * 默认 provider 取 TranslationConstants.PROVIDER_GOOGLE（产品侧该常量在
 * help/config/settings/TranslationConstants.ets，与上游 domain/model/TranslationConstants.kt 同一份转写）。
 */
export class TranslationSettings {
  readonly provider: string;
  readonly targetLanguage: string;
  readonly maxCharsPerChunk: number;
  readonly concurrentChunks: number;
  readonly retryCount: number;

  constructor(provider: string = TranslationConstants.PROVIDER_GOOGLE, targetLanguage: string = 'zh',
    maxCharsPerChunk: number = 10000, concurrentChunks: number = 1, retryCount: number = 2) {
    this.provider = provider;
    this.targetLanguage = targetLanguage;
    this.maxCharsPerChunk = maxCharsPerChunk;
    this.concurrentChunks = concurrentChunks;
    this.retryCount = retryCount;
  }
}
