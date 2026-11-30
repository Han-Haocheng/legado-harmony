import { TranslationTargetLanguage } from './TranslationTargetLanguage';

/**
 * TranslationConstants —— 上游 domain/model/TranslationConstants.kt（54 行，1 个 object）逐项复刻。
 *
 * 形态差异：object 的 val/const -> 类静态只读字段；`listOf(a to b)` -> `TranslationTargetLanguage[]`
 * （本仓无 Pair，见 docs/known-deviations.md「API 映射约定」）；三引号字符串 -> 原样字符串常量
 * （换行用 \n 显式写出，**不改字面量内容**：尾部缩进空格保留原样）。
 *
 * 落地前这两个常量只有局部替身：`domain/model/manga/MangaTranslationDeps.ets:54` 声明了 6 个 provider/temperature
 * 常量（无 DEFAULT_PROMPT / OUTPUT_FORMAT / 显示名 / 目标语言表）。本文件是规范位置，替身应改为 import。
 */
export class TranslationConstants {
  static readonly PROVIDER_OPENAI: string = 'openai';
  static readonly PROVIDER_APP_AI: string = 'app_ai';
  static readonly PROVIDER_GOOGLE: string = 'google';

  static readonly MIN_TEMPERATURE: number = 0;
  static readonly MAX_TEMPERATURE: number = 2;
  static readonly DEFAULT_TEMPERATURE: number = 0.7;

  /** 上游 val providerDisplayNames = listOf("Google Translate", "应用 AI 接口") */
  static providerDisplayNames(): string[] {
    return ['Google Translate', '应用 AI 接口'];
  }

  /** 上游 val providerValues = listOf(PROVIDER_GOOGLE, PROVIDER_APP_AI) */
  static providerValues(): string[] {
    return [TranslationConstants.PROVIDER_GOOGLE, TranslationConstants.PROVIDER_APP_AI];
  }

  /** 上游 val targetLanguages = listOf("zh" to "简体中文", … 共 9 项) */
  static targetLanguages(): TranslationTargetLanguage[] {
    return [
      new TranslationTargetLanguage('zh', '简体中文'),
      new TranslationTargetLanguage('en', 'English'),
      new TranslationTargetLanguage('ja', '日本語'),
      new TranslationTargetLanguage('ko', '한국어'),
      new TranslationTargetLanguage('fr', 'Français'),
      new TranslationTargetLanguage('de', 'Deutsch'),
      new TranslationTargetLanguage('es', 'Español'),
      new TranslationTargetLanguage('ru', 'Русский'),
      new TranslationTargetLanguage('ar', 'العربية')
    ];
  }

  /** 上游 const val DEFAULT_PROMPT（三引号块原文，逐字保留） */
  static readonly DEFAULT_PROMPT: string = 'You are a professional literary translator, please translate according to the following requirements:\n'
    + '\n'
    + '1. Keep the original paragraph count and order unchanged\n'
    + '2. Maintain the literary style and tone of the original text\n'
    + '3. Do not summarize, condense, or omit any content\n'
    + '4. Only output the translation result, do not add comments or explanations\n'
    + '5. Keep name consistency across abbreviations/nicknames (e.g., Alexander → Alex → same name). Add nickname mapping to dictionary.\n'
    + '\n';

  /** 上游 const val OUTPUT_FORMAT（三引号块原文，含首行与 <example> 段；尾部 4 空格缩进保留） */
  static readonly OUTPUT_FORMAT: string = 'Output is divided into two parts:\n'
    + '\n'
    + '**New** proper nouns, place names that need to be recorded for context, and the translation result.\n'
    + '\n'
    + 'Only select the most common and important terms (max 10) to include in the dictionary.\n'
    + '\n'
    + 'Output format as follows, IMPORTANT, **dictionary** part must begin with english word **[dictionary]**, MUST NOT start with any other words. **result** part must begin with english word **[result]**,  MUST NOT start with any other words:\n'
    + '<example>\n'
    + '[dictionary]\n'
    + 'Jack -> 杰克\n'
    + 'Harry Port -> 哈利波特\n'
    + '\n'
    + '[result]\n'
    + '...\n'
    + '</example>\n'
    + '    ';
}
