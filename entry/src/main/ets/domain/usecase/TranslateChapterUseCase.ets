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
      if (cached.status === TranslationCache.STATUS_SUCCESS && cached.translatedChunkContent !== null) {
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

  private async translateAndCacheChunk(chunk: TextChunk, book: Book, bookChapter: BookChapter,
    targetLanguage: string, contentHash: string, provider: string, preset: AiTaskPresetConfig | null,
    retryCount: number, onPreviewSnapshot: (preview: string) => void, onPreviewReset: () => void,
    onThinkingChanged: (thinking: boolean) => void): Promise<string> {
    const existingCache: TranslationCache | null = await this.translationCacheGateway.getCachedChunk(book,
      bookChapter, targetLanguage, chunk.index);
    if (existingCache !== null && existingCache.status === TranslationCache.STATUS_SUCCESS
      && existingCache.translatedChunkContent !== null) {
      return existingCache.translatedChunkContent;
    }
    const translated: ChunkTranslation = await this.translateChunkWithRetry(chunk, book, targetLanguage,
      provider, preset, retryCount, onPreviewSnapshot, onPreviewReset, onThinkingChanged);
    if (translated.discoveredPairs.length > 0) {
      await this.dictionaryGateway.mergeDiscoveredPairs(book, translated.discoveredPairs);
    }
    await this.translationCacheGateway.saveChunk(book, bookChapter, targetLanguage, chunk.index,
      chunk.content, contentHash, provider, TranslationCache.STATUS_SUCCESS, translated.text, null);
    return translated.text;
  }

  private async translateChunkWithRetry(chunk: TextChunk, book: Book, targetLanguage: string,
    provider: string, preset: AiTaskPresetConfig | null, retryCount: number,
    onPreviewSnapshot: (preview: string) => void, onPreviewReset: () => void,
    onThinkingChanged: (thinking: boolean) => void): Promise<ChunkTranslation> {
    let lastError: Error | null = null;
    let lastRetryReason: string | null = null;
    const attempts: number = Math.min(Math.max(retryCount, 0), 5);
    for (let attempt: number = 0; attempt <= attempts; attempt++) {
      try {
        if (provider === TranslationConstants.PROVIDER_GOOGLE) {
          const text: string = await this.googleTranslate.translate(chunk.content, targetLanguage);
          return new ChunkTranslation(text);
        }
        if (provider === TranslationConstants.PROVIDER_APP_AI) {
          if (preset === null) {
            throw new Error('No AI translation preset configured');
          }
          const bundle: DictionaryBundle = await this.dictionaryGateway.getBookDictionaries(book);
          const allDictionaries: DictPair[] = bundle.pairs;
          return await this.translateWithAiGateway(chunk.content, targetLanguage, preset, allDictionaries,
            this.dictionaryPolicy.selectRelevantPairs(allDictionaries, chunk.content), lastRetryReason,
            onPreviewSnapshot, onThinkingChanged);
        }
        throw new Error('Unknown translation provider: ' + provider);
      } catch (err) {
        onPreviewReset();
        lastError = err as Error;
        lastRetryReason = TranslateChapterUseCase.parseRetryReason(lastError);
      }
    }
    throw (lastError !== null ? lastError : new Error('Translation failed after retries'));
  }

  private async translateWithAiGateway(text: string, targetLanguage: string, preset: AiTaskPresetConfig,
    allDictionaries: DictPair[], relevantDictionaries: DictPair[], retryReason: string | null,
    onPreviewSnapshot: (preview: string) => void,
    onThinkingChanged: (thinking: boolean) => void): Promise<ChunkTranslation> {
    if (targetLanguage === 'en' && TranslateChapterUseCase.isMostlyEnglish(text)) {
      return new ChunkTranslation(text);
    }
    if (targetLanguage === 'zh' && TranslateChapterUseCase.isMostlyChinese(text)) {
      return new ChunkTranslation(text);
    }
    if (preset.model.provider.baseUrl.trim().length === 0 || preset.model.provider.apiKey.trim().length === 0
      || preset.model.modelId.trim().length === 0) {
      throw new Error('AI model configuration is incomplete');
    }
    const dictionaryInstruction: string = TranslateChapterUseCase.buildDictionaryInstruction(relevantDictionaries);
    const retryInstruction: string = TranslateChapterUseCase.buildRetryInstruction(retryReason);
    const systemPrompt: string = TranslateChapterUseCase.buildSystemPrompt(preset.promptTemplate, targetLanguage,
      dictionaryInstruction, retryInstruction, TranslationConstants.OUTPUT_FORMAT);
    // TODO(接入): 上游 preset.params.copy(temperature = ... 默认 0.7) 未生效（AiGenerationParams 无 copy），
    // 这里直接传 preset.params；params 补 copy 后回填。
    const request: AiGenerateRequest = new AiGenerateRequest(preset.model,
      [new AiMessage(AiMessageRole.SYSTEM, systemPrompt),
        new AiMessage(AiMessageRole.USER, 'Translate the following text:\n\n' + text)],
      preset.params, [], null, null, null);
    let rawContent: string = '';
    const previewParser: TranslationPreviewParserPort = this.previewParserFactory.create();
    try {
      await this.aiTextGateway.generateStream(request, (event: AiStreamEvent) => {
        if (event.kind === 'reasoning') {
          onThinkingChanged(true);
        } else if (event.kind === 'content') {
          onThinkingChanged(false);
          rawContent += event.text;
          for (const preview of previewParser.feed(event.text)) {
            onPreviewSnapshot(preview);
          }
        }
        // ToolCallDelta：上游同样不处理
      });
      for (const preview of previewParser.finish()) {
        onPreviewSnapshot(preview);
      }
    } finally {
      onThinkingChanged(false);
    }
    if (rawContent.trim().length === 0) {
      throw new Error('Empty translation result');
    }
    const parseResult: ParseOutputResult = TranslateChapterUseCase.parseLlmOutput(rawContent, allDictionaries);
    const finalText: string = targetLanguage === 'zh'
      ? TranslateChapterUseCase.filterHighEnglishParagraphs(parseResult.translatedText)
      : parseResult.translatedText;
    if (finalText.trim().length === 0) {
      throw new Error('Empty translation result');
    }
    return new ChunkTranslation(finalText, parseResult.extractedPairs.slice(0, 10));
  }

  /** 上游 parseLlmOutput：[dictionary] 段进术语表，[result] 段是正文；没有分段标记时整段当正文。 */
  private static parseLlmOutput(rawOutput: string, existingDictionaries: DictPair[]): ParseOutputResult {
    const existingOriginals: Set<string> = new Set<string>();
    for (const pair of existingDictionaries) {
      existingOriginals.add(TranslateChapterUseCase.normalizeOriginalKey(pair.original));
    }
    let dictionarySection: string = '';
    let resultSection: string = '';
    let currentSection: string = '';
    for (const line of rawOutput.split('\n')) {
      const trimmedLine: string = line.trim();
      const lower: string = trimmedLine.toLowerCase();
      if (lower.startsWith('[dictionary]')) {
        currentSection = 'dictionary';
        const rest: string = trimmedLine.substring('[dictionary]'.length).trim();
        if (rest.length > 0) {
          dictionarySection = rest + '\n';
        }
      } else if (lower.startsWith('[result]')) {
        currentSection = 'result';
        const rest: string = trimmedLine.substring('[result]'.length).trimStart();
        if (rest.length > 0) {
          resultSection = rest + '\n';
        }
      } else if (currentSection === 'dictionary') {
        dictionarySection += line + '\n';
      } else if (currentSection === 'result') {
        resultSection += line + '\n';
      }
    }
    const extractedPairs: DictPair[] = dictionarySection.length > 0
      ? TranslateChapterUseCase.parseDictionarySection(dictionarySection, existingOriginals) : [];
    const translatedText: string = resultSection.trim().length > 0 ? resultSection.trim() : rawOutput.trim();
    return new ParseOutputResult(translatedText, extractedPairs);
  }

  private static parseDictionarySection(section: string, existingOriginals: Set<string>): DictPair[] {
    const pairs: DictPair[] = [];
    for (const line of section.split('\n')) {
      const trimmedLine: string = line.trim();
      if (trimmedLine.length === 0) {
        continue;
      }
      if (trimmedLine.startsWith('[') || trimmedLine.toLowerCase().startsWith('dictionary')) {
        continue;
      }
      const separator: string | null = TranslateChapterUseCase.findSeparator(trimmedLine);
      if (separator === null) {
        continue;
      }
      const index: number = trimmedLine.indexOf(separator);
      const original: string = trimmedLine.substring(0, index).trim();
      const translation: string = trimmedLine.substring(index + separator.length).trim();
      if (original.length === 0 || translation.length === 0) {
        continue;
      }
      if (existingOriginals.has(TranslateChapterUseCase.normalizeOriginalKey(original))) {
        continue;
      }
      pairs.push(new DictPair(original, translation));
      if (pairs.length >= 10) {
        break;
      }
    }
    return pairs;
  }

  /** 上游分隔符判定顺序：' -> ' / ' ->' / '-> ' / '->' / ' : ' / ': ' / ' :' / ':'。 */
  private static findSeparator(line: string): string | null {
    for (const separator of [' -> ', ' ->', '-> ', '->', ' : ', ': ', ' :', ':']) {
      if (line.indexOf(separator) >= 0) {
        return separator;
      }
    }
    return null;
  }

  private static buildDictionaryInstruction(dictionaries: DictPair[]): string {
    if (dictionaries.length === 0) {
      return '';
    }
    const parts: string[] = [];
    for (const pair of dictionaries) {
      parts.push(pair.original + ' -> ' + pair.translation);
    }
    return '\n\nTerminology Dictionary (use these exact translations):\n' + parts.join('\n') + '\n';
  }

  private static buildRetryInstruction(retryReason: string | null): string {
    if (retryReason === RetryReason.EMPTY_RESPONSE) {
      return '\nPrevious attempt returned empty content. Return only the required formatted translation.';
    }
    if (retryReason === RetryReason.PARSE_ERROR) {
      return '\nPrevious attempt used an invalid format. Follow the [dictionary] and [result] format exactly.';
    }
    return '';
  }

  private static buildSystemPrompt(prompt: string, targetLanguage: string, dictionaryInstruction: string,
    retryInstruction: string, outputFormat: string): string {
    let systemPrompt: string = prompt;
    systemPrompt += '\nTarget language: ' + TranslateChapterUseCase.getLanguageDisplayName(targetLanguage);
    if (dictionaryInstruction.length > 0) {
      systemPrompt += dictionaryInstruction;
    }
    if (retryInstruction.length > 0) {
      systemPrompt += retryInstruction;
    }
    systemPrompt += '\n' + outputFormat;
    return systemPrompt;
  }

  private static getLanguageDisplayName(code: string): string {
    const index: number = TranslationConstants.targetLanguages.indexOf(code);
    return index >= 0 ? TranslationConstants.targetLanguageNames[index] : code;
  }

  private static isMostlyEnglish(text: string): boolean {
    if (text.length === 0) {
      return false;
    }
    let englishChars: number = 0;
    const punctuation: string = '.,!?;:\'"-()[]{}-';
    for (const ch of text) {
      if ((ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') || punctuation.indexOf(ch) >= 0) {
        englishChars++;
      }
    }
    return englishChars / text.length > 0.8;
  }

  private static isMostlyChinese(text: string): boolean {
    if (text.length === 0) {
      return false;
    }
    const chinesePunctuation: string = '。，！？；：“”‘’（）【】《》';
    let chineseChars: number = 0;
    for (const ch of text) {
      if ((ch >= '一' && ch <= '鿿') || chinesePunctuation.indexOf(ch) >= 0) {
        chineseChars++;
      }
    }
    return chineseChars / text.length > 0.8;
  }

  private static filterHighEnglishParagraphs(text: string): string {
    const paragraphs: string[] = [];
    for (const paragraph of text.split('\n')) {
      if (!TranslateChapterUseCase.isMostlyEnglish(paragraph)) {
        paragraphs.push(paragraph);
      }
    }
    return paragraphs.join('\n');
  }

  /**
   * 上游 parseRetryReason：AiHttpException 只看 statusCode（消息里含响应体原文，不能扫数字）；
   * 其它异常按 message 关键字猜。
   */
  private static parseRetryReason(error: Error | null): string | null {
    if (error !== null && error instanceof AiHttpException) {
      const statusCode: number = (error as AiHttpException).statusCode;
      if (statusCode === 429) {
        return RetryReason.RATE_LIMIT;
      }
      if (statusCode === 500 || statusCode === 502 || statusCode === 503 || statusCode === 504) {
        return RetryReason.SERVER_ERROR;
      }
      if (statusCode === 401 || statusCode === 403) {
        return RetryReason.AUTH_ERROR;
      }
      return RetryReason.UNKNOWN;
    }
    if (error === null) {
      return null;
    }
    const message: string = error.message;
    if (message.indexOf('429') >= 0) {
      return RetryReason.RATE_LIMIT;
    }
    if (message.indexOf('500') >= 0 || message.indexOf('502') >= 0 || message.indexOf('503') >= 0
      || message.indexOf('504') >= 0) {
      return RetryReason.SERVER_ERROR;
    }
    if (message.indexOf('401') >= 0 || message.indexOf('403') >= 0) {
      return RetryReason.AUTH_ERROR;
    }
    const lower: string = message.toLowerCase();
    if (lower.indexOf('timeout') >= 0 || lower.indexOf('timed out') >= 0) {
      return RetryReason.TIMEOUT;
    }
    if (lower.indexOf('network') >= 0 || lower.indexOf('connect') >= 0) {
      return RetryReason.NETWORK_ERROR;
    }
    return RetryReason.UNKNOWN;
  }

  private static normalizeOriginalKey(value: string): string {
    return value.trim().toLowerCase();
  }

  private async resolveTranslationPreset(): Promise<AiTaskPresetConfig | null> {
    return this.aiProfileGateway.getTaskPreset(AiTaskType.TRANSLATE_CHAPTER);
  }

  private static sortedByIndex(chunks: TextChunk[]): TextChunk[] {
    const sorted: TextChunk[] = chunks.slice();
    sorted.sort((left: TextChunk, right: TextChunk): number => left.index - right.index);
    return sorted;
  }

  private static indexSet(chunks: TextChunk[]): Set<number> {
    const indices: Set<number> = new Set<number>();
    for (const chunk of chunks) {
      indices.add(chunk.index);
    }
    return indices;
  }

  private static keysOf(translatedChunks: Map<number, string>): Set<number> {
    const indices: Set<number> = new Set<number>();
    for (const key of translatedChunks.keys()) {
      indices.add(key);
    }
    return indices;
  }
}
