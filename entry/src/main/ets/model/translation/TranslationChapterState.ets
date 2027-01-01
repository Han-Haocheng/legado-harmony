/**
 * 上游 model/translation/TranslationChapterState.kt（35 行）的 ArkTS 1:1 转写。
 *
 * 对齐口径（model 层 1:1）：类名 / 字段名 / 字段顺序 / 枚举成员名 / 默认值逐字对齐。形态差异只有：
 *   - Kotlin data class → readonly 字段类 + 构造默认值；`copy(...)` 用显式补丁接口 TranslationChapterStatePatch 承载
 *     （与 domain/model/TranslationModels.ets 的 TextChunk.copy(patch) 同口径）；
 *   - Enum 成员名即值（同 CacheDownloadSource / CacheChapterProgressPhase 写法）。
 */
export class TranslationChapterKey {
  readonly bookUrl: string;
  readonly chapterIndex: number;

  constructor(bookUrl: string, chapterIndex: number) {
    this.bookUrl = bookUrl;
    this.chapterIndex = chapterIndex;
  }
}

/** 上游 enum class TranslationChapterStatus（成员名即值） */
export enum TranslationChapterStatus {
  Idle = 'Idle',
  Translating = 'Translating',
  Thinking = 'Thinking',
  Translated = 'Translated',
  Failed = 'Failed',
}

/** Kotlin data class TranslationChapterState.copy(...) 的补丁参数：未给的字段保持原值。 */
export interface TranslationChapterStatePatch {
  key?: TranslationChapterKey;
  status?: TranslationChapterStatus;
  currentChunk?: number;
  totalChunks?: number;
  mixedContent?: string | null;
  translatedContent?: string | null;
  errorMessage?: string | null;
}

/** 上游 data class TranslationChapterState */
export class TranslationChapterState {
  readonly key: TranslationChapterKey;
  readonly status: TranslationChapterStatus;
  readonly currentChunk: number;
  readonly totalChunks: number;
  readonly mixedContent: string | null;
  readonly translatedContent: string | null;
  readonly errorMessage: string | null;

  constructor(key: TranslationChapterKey, status: TranslationChapterStatus = TranslationChapterStatus.Idle,
    currentChunk: number = 0, totalChunks: number = 0, mixedContent: string | null = null,
    translatedContent: string | null = null, errorMessage: string | null = null) {
    this.key = key;
    this.status = status;
    this.currentChunk = currentChunk;
    this.totalChunks = totalChunks;
    this.mixedContent = mixedContent;
    this.translatedContent = translatedContent;
    this.errorMessage = errorMessage;
  }

  /** Kotlin data class copy(key = ..., status = ..., ...) 的等价形态 */
  copy(patch: TranslationChapterStatePatch): TranslationChapterState {
    return new TranslationChapterState(
      patch.key !== undefined ? patch.key : this.key,
      patch.status !== undefined ? patch.status : this.status,
      patch.currentChunk !== undefined ? patch.currentChunk : this.currentChunk,
      patch.totalChunks !== undefined ? patch.totalChunks : this.totalChunks,
      patch.mixedContent !== undefined ? patch.mixedContent : this.mixedContent,
      patch.translatedContent !== undefined ? patch.translatedContent : this.translatedContent,
      patch.errorMessage !== undefined ? patch.errorMessage : this.errorMessage,
    );
  }
}
