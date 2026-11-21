/**
 * 上游 domain/model/TranslationConstants.kt 的翻译服务商常量。
 * 只保留设置读取用到的三个取值（上游另有 providerValues 等，接线翻译时再补）。
 */
export class TranslationConstants {
  static readonly PROVIDER_OPENAI: string = 'openai';
  static readonly PROVIDER_APP_AI: string = 'app_ai';
  static readonly PROVIDER_GOOGLE: string = 'google';

  /** 上游 val providerValues = listOf(PROVIDER_GOOGLE, PROVIDER_APP_AI) */
  static providerValues(): string[] {
    return [TranslationConstants.PROVIDER_GOOGLE, TranslationConstants.PROVIDER_APP_AI];
  }
}
