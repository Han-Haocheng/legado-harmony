import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { TranslationCache } from '../../data/entities/TranslationCache';
import { ContentChunker, TextChunk } from '../model/ContentChunker';
import {
  AiGenerateRequest,
  AiHttpException,
  AiMessage,
  AiMessageRole,
  AiReasoningLevel,
  AiStreamEvent,
  AiTaskPresetConfig,
  AiTaskType,
} from '../model/AiModels';
import { AiProfileGateway } from './GenerateChapterSummaryUseCase';

/**
 * 上游 domain/usecase/TranslateChapterUseCase.kt（576 行）的 1:1 落地。
 *
 * 一条完整的「整章翻译」链路：
 *  设置（provider / 目标语言 / 每块字数 / 重试次数）→ 读原文 → 整章缓存命中即返回 →
 *  分块（每块 >= 1000 字）→ 读成功块缓存，只翻未缓存块（边翻边 emit 混合内容预览）→
 *  逐块走翻译（Google 直连 / 应用 AI 流式，带术语表 + 重试原因指令 + 预览解析器）→
 *  全块齐了合并、写整章缓存、报完成。
 *
 * TODO(接入)：上游 domain/model 的 5 个纯逻辑件与 6 个网关在产品树没有对应实现，全部就地声明：
 *  - 常量/枚举/数据类（TranslationConstants / RetryReason / DictPair）→ 本文件按上游字面值内联；
 *  - PartialTranslationAssembler / TranslationDictionaryPolicy / TranslationResultPreviewParser / GoogleTranslateClient
 *    → 端口（算法本体不在本文件，避免「读一半猜一半」）；
 *  - TranslationCacheGateway / DictionaryGateway / TranslationSettingsGateway / AiTextGateway
 *    → 端口（产品虽有同名文件，但签名未核对，先按上游调用面声明；核对后换 import）。
 * 另：上游 `Result<T>` 统一改成「成功返回值 / 失败抛错」；`Flow<AiStreamEvent>` 改成回调。
 */

/** 上游 domain/model/TranslationConstants（本用例用到的部分，字面值逐字复制） */
export class TranslationConstants {
  static readonly PROVIDER_OPENAI: string = 'openai';
  static readonly PROVIDER_APP_AI: string = 'app_ai';
  static readonly PROVIDER_GOOGLE: string = 'google';
  static readonly MIN_TEMPERATURE: number = 0;
  static readonly MAX_TEMPERATURE: number = 2;
  static readonly DEFAULT_TEMPERATURE: number = 0.7;
  static readonly targetLanguages: string[] = ['zh', 'en', 'ja', 'ko', 'fr', 'de', 'es', 'ru', 'ar'];
  static readonly targetLanguageNames: string[] = ['简体中文', 'English', '日本語', '한국어', 'Français',
    'Deutsch', 'Español', 'Русский', 'العربية'];
  static readonly OUTPUT_FORMAT: string = 'Output is divided into two parts:\n\n**New** proper nouns, place names'
    + ' that need to be recorded for context, and the translation result.\n\nOnly select the most common and'
    + ' important terms (max 10) to include in the dictionary.\n\nOutput format as follows, IMPORTANT,'
    + ' **dictionary** part must begin with english word **[dictionary]**, MUST NOT start with any other words.'
    + ' **result** part must begin with english word **[result]**,  MUST NOT start with any other words:\n<example>'
    + '\n[dictionary]\nJack -> 杰克\nHarry Port -> 哈利波特\n\n[result]\n...\n</example>\n    ';
}

/** 上游 domain/model/TranslationModels.kt 的 RetryReason */
export class RetryReason {
  static readonly NETWORK_ERROR: string = 'NETWORK_ERROR';
  static readonly RATE_LIMIT: string = 'RATE_LIMIT';
  static readonly SERVER_ERROR: string = 'SERVER_ERROR';
  static readonly AUTH_ERROR: string = 'AUTH_ERROR';
  static readonly TIMEOUT: string = 'TIMEOUT';
  static readonly PARSE_ERROR: string = 'PARSE_ERROR';
  static readonly EMPTY_RESPONSE: string = 'EMPTY_RESPONSE';
  static readonly PERMANENT_FAILURE: string = 'PERMANENT_FAILURE';
  static readonly UNKNOWN: string = 'UNKNOWN';
}

/** 上游 domain/model/TranslationModels.kt 的 data class DictPair */
export class DictPair {
  original: string;
  translation: string;

  constructor(original: string, translation: string) {
    this.original = original;
    this.translation = translation;
  }
}

export class PartialChunkTranslation {
  chunkIndex: number;
  text: string;

  constructor(chunkIndex: number, text: string) {
    this.chunkIndex = chunkIndex;
    this.text = text;
  }
}

export interface PartialTranslationAssemblerPort {
  /** 上游 PartialTranslationAssembler.assemble(chunks, translatedMap, partialChunk?) */
  assemble(chunks: TextChunk[], translatedMap: Map<number, string>,
    partialChunk: PartialChunkTranslation | null): string;
}

export interface TranslationDictionaryPolicyPort {
  normalizeOriginal(value: string): string;

  isValidNewOriginal(value: string): boolean;

  selectRelevantPairs(all: DictPair[], content: string): DictPair[];
}

export interface TranslationPreviewParserPort {
  /** 上游 TranslationResultPreviewParser.feed(text)：返回可展示的预览片段 */
  feed(text: string): string[];

  /** 上游 finish()：冲刷尾部预览 */
  finish(): string[];
}

export interface TranslationPreviewParserFactoryPort {
  create(): TranslationPreviewParserPort;
}

export interface GoogleTranslatePort {
  translate(text: string, targetLanguage: string): Promise<string>;
}

export class DictionaryBundle {
  pairs: DictPair[];

  constructor(pairs: DictPair[] = []) {
    this.pairs = pairs;
  }
}

export interface DictionaryGateway {
  getBookDictionaries(book: Book): Promise<DictionaryBundle>;

  mergeDiscoveredPairs(book: Book, pairs: DictPair[]): Promise<void>;
}

export interface TranslationCacheGateway {
  readTranslation(book: Book, chapter: BookChapter, targetLanguage: string): Promise<string | null>;

  computeContentHash(content: string): string;

  getCachedChunks(book: Book, chapter: BookChapter, targetLanguage: string,
    contentHash: string): Promise<TranslationCache[]>;

  getCachedChunk(book: Book, chapter: BookChapter, targetLanguage: string,
    chunkIndex: number): Promise<TranslationCache | null>;

  saveChunk(book: Book, chapter: BookChapter, targetLanguage: string, chunkIndex: number,
    originalContent: string, contentHash: string, provider: string, status: number,
    translatedContent: string | null, errorMessage: string | null): Promise<void>;

  writeTranslation(book: Book, chapter: BookChapter, targetLanguage: string,
    translatedContent: string): Promise<void>;
}

export class TranslationSettings {
  provider: string;
  targetLanguage: string;
  maxCharsPerChunk: number;
  retryCount: number;

  constructor(provider: string = TranslationConstants.PROVIDER_GOOGLE, targetLanguage: string = 'zh',
    maxCharsPerChunk: number = 3000, retryCount: number = 2) {
    this.provider = provider;
    this.targetLanguage = targetLanguage;
    this.maxCharsPerChunk = maxCharsPerChunk;
    this.retryCount = retryCount;
  }
}

export interface TranslationSettingsGatewayPort {
  currentSettings(): TranslationSettings;
}

export interface AiTextStreamPort {
  /** 上游 aiTextGateway.generateStream(request).collect { ... } */
  generateStream(request: AiGenerateRequest, onEvent: (event: AiStreamEvent) => void): Promise<void>;
}

export interface BookContentReadPort {
  getContent(book: Book, chapter: BookChapter): Promise<string | null>;
}

export class TranslationProgress {
  currentChunk: number;
  totalChunks: number;
  mixedContent: string | null;
  translatedChunkIndices: Set<number>;

  constructor(currentChunk: number, totalChunks: number, mixedContent: string | null = null,
    translatedChunkIndices: Set<number> = new Set<number>()) {
    this.currentChunk = currentChunk;
    this.totalChunks = totalChunks;
    this.mixedContent = mixedContent;
    this.translatedChunkIndices = translatedChunkIndices;
  }
}

class ChunkTranslation {
  text: string;
  discoveredPairs: DictPair[];

  constructor(text: string, discoveredPairs: DictPair[] = []) {
    this.text = text;
    this.discoveredPairs = discoveredPairs;
  }
}

class ParseOutputResult {
  translatedText: string;
  extractedPairs: DictPair[];

  constructor(translatedText: string, extractedPairs: DictPair[]) {
    this.translatedText = translatedText;
    this.extractedPairs = extractedPairs;
  }
}

export class TranslateChapterUseCase {
  private readonly aiTextGateway: AiTextStreamPort;
  private readonly translationCacheGateway: TranslationCacheGateway;
  private readonly dictionaryGateway: DictionaryGateway;
  private readonly aiProfileGateway: AiProfileGateway;
  private readonly translationSettingsGateway: TranslationSettingsGatewayPort;
  private readonly googleTranslate: GoogleTranslatePort;
  private readonly assembler: PartialTranslationAssemblerPort;
  private readonly dictionaryPolicy: TranslationDictionaryPolicyPort;
  private readonly previewParserFactory: TranslationPreviewParserFactoryPort;
  private readonly bookContent: BookContentReadPort;

  constructor(aiTextGateway: AiTextStreamPort, translationCacheGateway: TranslationCacheGateway,
    dictionaryGateway: DictionaryGateway, aiProfileGateway: AiProfileGateway,
    translationSettingsGateway: TranslationSettingsGatewayPort, googleTranslate: GoogleTranslatePort,
    assembler: PartialTranslationAssemblerPort, dictionaryPolicy: TranslationDictionaryPolicyPort,
    previewParserFactory: TranslationPreviewParserFactoryPort, bookContent: BookContentReadPort) {
    this.aiTextGateway = aiTextGateway;
    this.translationCacheGateway = translationCacheGateway;
    this.dictionaryGateway = dictionaryGateway;
    this.aiProfileGateway = aiProfileGateway;
    this.translationSettingsGateway = translationSettingsGateway;
    this.googleTranslate = googleTranslate;
    this.assembler = assembler;
    this.dictionaryPolicy = dictionaryPolicy;
    this.previewParserFactory = previewParserFactory;
    this.bookContent = bookContent;
  }

  /** 上游返回 Result<String>：失败抛错（"Failed to read original content" 等），取消语义按调用方处理。 */
  async execute(book: Book, bookChapter: BookChapter, onProgress: (progress: TranslationProgress) => void,
    onTranslateStarted: () => void,
    onThinkingChanged: (thinking: boolean) => void = (thinking: boolean): void => {}): Promise<string> {
    const settings: TranslationSettings = this.translationSettingsGateway.currentSettings();
    const provider: string = settings.provider;
    const preset: AiTaskPresetConfig | null = provider === TranslationConstants.PROVIDER_APP_AI
      ? await this.resolveTranslationPreset() : null;
    if (provider === TranslationConstants.PROVIDER_APP_AI && preset === null) {
      throw new Error('No AI translation preset configured');
    }
    const targetLanguage: string = settings.targetLanguage;
    const originalContent: string | null = await this.bookContent.getContent(book, bookChapter);
    if (originalContent === null) {
      throw new Error('Failed to read original content');
    }

    const cachedTranslation: string | null =
      await this.translationCacheGateway.readTranslation(book, bookChapter, targetLanguage);
    if (cachedTranslation !== null) {
      onProgress(new TranslationProgress(1, 1, cachedTranslation, new Set<number>()));
      return cachedTranslation;
    }

    const contentHash: string = this.translationCacheGateway.computeContentHash(originalContent);
    const chunks: TextChunk[] = ContentChunker.chunk(originalContent,
      Math.max(settings.maxCharsPerChunk, 1000));
    if (chunks.length === 0) {
      throw new Error('Failed to chunk content');
    }
    const cachedChunks: TranslationCache[] =
      await this.translationCacheGateway.getCachedChunks(book, bookChapter, targetLanguage, contentHash);
    const cachedChunkMap: Map<number, TranslationCache> = new Map<number, TranslationCache>();
    for (const cached of cachedChunks) {
      if (TranslationCache.isSuccess(cached) && cached.translatedChunkContent !== null) {
        cachedChunkMap.set(cached.chunkIndex, cached);
      }
    }

    const translatedChunks: Map<number, string> = new Map<number, string>();
    const pendingChunks: TextChunk[] = [];
    for (const chunk of chunks) {
      const cached: TranslationCache | undefined = cachedChunkMap.get(chunk.index);
      if (cached !== undefined && cached.translatedChunkContent !== null) {
        translatedChunks.set(chunk.index, cached.translatedChunkContent);
      } else {
        pendingChunks.push(chunk);
      }
    }

    if (translatedChunks.size > 0) {
      const mixedContent: string = this.assembler.assemble(chunks, translatedChunks, null);
      onProgress(new TranslationProgress(translatedChunks.size, chunks.length, mixedContent,
        TranslateChapterUseCase.keysOf(translatedChunks)));
    }

    if (pendingChunks.length === 0) {
      const mergedContent: string = await this.mergeAndWrite(book, bookChapter, targetLanguage, chunks,
        translatedChunks);
      onProgress(new TranslationProgress(chunks.length, chunks.length, mergedContent,
        TranslateChapterUseCase.indexSet(chunks)));
      return mergedContent;
    }

    onTranslateStarted();
    const sortedPending: TextChunk[] = TranslateChapterUseCase.sortedByIndex(pendingChunks);
    for (const chunk of sortedPending) {
      const publishWithoutPartial = (): void => {
        const mixed: string = this.assembler.assemble(chunks, translatedChunks, null);
        onProgress(new TranslationProgress(translatedChunks.size, chunks.length, mixed,
          TranslateChapterUseCase.keysOf(translatedChunks)));
      };
      let translated: string;
      try {
        translated = await this.translateAndCacheChunk(chunk, book, bookChapter, targetLanguage, contentHash,
          provider, preset, settings.retryCount, (preview: string): void => {
            const mixed: string = this.assembler.assemble(chunks, translatedChunks,
              new PartialChunkTranslation(chunk.index, preview));
            onProgress(new TranslationProgress(translatedChunks.size, chunks.length, mixed,
              TranslateChapterUseCase.keysOf(translatedChunks)));
          }, publishWithoutPartial, onThinkingChanged);
      } catch (err) {
        publishWithoutPartial();
        throw err as Error;
      }
      translatedChunks.set(chunk.index, translated);
      publishWithoutPartial();
    }

    if (translatedChunks.size !== chunks.length) {
      throw new Error('Translation incomplete');
    }
    const mergedContent: string = await this.mergeAndWrite(book, bookChapter, targetLanguage, chunks,
      translatedChunks);
    onProgress(new TranslationProgress(chunks.length, chunks.length, mergedContent,
      TranslateChapterUseCase.indexSet(chunks)));
    return mergedContent;
  }

  private async mergeAndWrite(book: Book, bookChapter: BookChapter, targetLanguage: string,
    chunks: TextChunk[], translatedChunks: Map<number, string>): Promise<string> {
    const sortedChunks: TextChunk[] = [];
    for (const chunk of TranslateChapterUseCase.sortedByIndex(chunks)) {
      const content: string | undefined = translatedChunks.get(chunk.index);
      if (content !== undefined) {
        sortedChunks.push(new TextChunk(chunk.index, content, chunk.paragraphIndices));
      }
    }
    const mergedContent: string = ContentChunker.merge(sortedChunks);
    await this.translationCacheGateway.writeTranslation(book, bookChapter, targetLanguage, mergedContent);
    return mergedContent;
  }
