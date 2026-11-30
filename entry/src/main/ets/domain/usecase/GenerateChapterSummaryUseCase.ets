import { AiArtifact } from '../../data/entities/AiArtifact';
import { AiArtifactGateway } from '../../domain/gateway/AiArtifactGateway';
import {
  AiGenerationParams,
  AiGenerateRequest,
  AiMessage,
  AiMessageRole,
  AiReasoningLevel,
  AiTaskPresetConfig,
  AiTaskType,
  AiToolContext,
} from '../model/AiModels';
import { AiStreamEvent, AiStreamEventContent, AiStreamEventReasoning } from '../gateway/AiTextGateway';
import { ContentChunker } from '../model/ContentChunker';
import { TextChunk } from '../model/TranslationModels';
import { md5Encode } from '../../utils/MD5Utils';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';

/** 上游 AiToolAwareGenerationUseCase.CACHE_PROMPT_VERSION（值取自上游字面量） */
export const CACHE_PROMPT_VERSION: string = 'tool-aware-generation-v1';

/**
 * 上游 domain/usecase/GenerateChapterSummaryUseCase.kt（320 行）的 1:1 落地。
 *
 * 两条路径、同一套缓存键（contentHash = 正文 MD5，promptHash = prompt + CACHE_PROMPT_VERSION）：
 *  - execute()：先查已存在的成功产物 → 分块逐块摘要 → 多块再合并 → upsert status=SUCCESS；
 *  - start()：交给 AiTaskManager 托管（artifact 作为任务标识），内部仍是 executeStream；
 *  - executeStream()：命中缓存直接吐 Content+Done；单块直出、多块先逐块摘要再合并，边出边 emit。
 *
 * TODO(接入)：
 *  1. 上游 AiTaskManager / AiToolAwareGenerationUseCase 未移植 → 同名端口（CACHE_PROMPT_VERSION 已按上游字面量落常量）；
 *  2. 上游 flow { ... }.flowOn(IO) → 回调式 `onEvent`（Flow→Promise/callback 口径），
 *     取消语义（CancellationException）随 Flow 一起丢失，调用方要自己在回调里判断是否已脱离界面；
 *  3. 上游 DTO/CACHE_PROMPT_VERSION 已在 domain/model/AiModels.ets 与 domain/gateway/AiArtifactGateway.ets 落地，
 *     直接复用；AiArtifact.STATUS_SUCCESS 产品实体没有对应常量 → 先写字面量 1（TODO：实体补常量后替换）；
 *  4. 上游 `preset.params.copy(reasoningLevel = ...)`：已用 AiGenerationParams.withReasoningLevel 回填
 *     （返回新实例，不改原对象；AUTO 表示沿用预设级别）；
 *  5. BookHelp.getContent(book, chapter) 未移植 → BookContentPort。
 */
export class SummaryStreamEvent {
  static readonly CONTENT: string = 'content';
  static readonly REASONING: string = 'reasoning';
  static readonly DONE: string = 'done';

  readonly kind: string;
  readonly text: string;
  readonly reasoning: string;

  private constructor(kind: string, text: string, reasoning: string) {
    this.kind = kind;
    this.text = text;
    this.reasoning = reasoning;
  }

  static content(text: string): SummaryStreamEvent {
    return new SummaryStreamEvent(SummaryStreamEvent.CONTENT, text, '');
  }

  static reasoning(text: string): SummaryStreamEvent {
    return new SummaryStreamEvent(SummaryStreamEvent.REASONING, text, '');
  }

  static done(text: string, reasoning: string): SummaryStreamEvent {
    return new SummaryStreamEvent(SummaryStreamEvent.DONE, text, reasoning);
  }
}

export interface AiProfileGateway {
  getTaskPreset(taskType: string): Promise<AiTaskPresetConfig | null>;
}

export interface AiToolAwareGenerationPort {
  generate(request: AiGenerateRequest): Promise<string>;

  /** 上游 generateStream(...).collect { }：本端用 onEvent 回调 */
  generateStream(request: AiGenerateRequest, onEvent: (event: AiStreamEvent) => void): Promise<void>;
}

export interface AiTaskManagerPort {
  observeBookTask(bookUrl: string, taskType: string, chapterIndex: number): Promise<AiArtifact | null>;

  submit(artifact: AiArtifact, action: () => Promise<string>): Promise<string>;
}

export interface BookContentPort {
  getContent(book: Book, chapter: BookChapter): Promise<string | null>;
}

export class GenerateChapterSummaryUseCase {
  static readonly DEFAULT_MAX_CHARS_PER_CHUNK: number = 8000;
  /** 上游 AiArtifact.STATUS_SUCCESS：产品实体没有常量，先写字面量（见 TODO 3）。 */
  static readonly ARTIFACT_STATUS_SUCCESS: number = 1;

  private readonly aiProfileGateway: AiProfileGateway;
  private readonly aiToolAwareGenerationUseCase: AiToolAwareGenerationPort;
  private readonly aiArtifactGateway: AiArtifactGateway;
  private readonly aiTaskManager: AiTaskManagerPort;
  private readonly bookContent: BookContentPort;

  constructor(aiProfileGateway: AiProfileGateway, aiToolAwareGenerationUseCase: AiToolAwareGenerationPort,
    aiArtifactGateway: AiArtifactGateway, aiTaskManager: AiTaskManagerPort, bookContent: BookContentPort) {
    this.aiProfileGateway = aiProfileGateway;
    this.aiToolAwareGenerationUseCase = aiToolAwareGenerationUseCase;
    this.aiArtifactGateway = aiArtifactGateway;
    this.aiTaskManager = aiTaskManager;
    this.bookContent = bookContent;
  }

  async observeTask(bookUrl: string, chapterIndex: number): Promise<AiArtifact | null> {
    return this.aiTaskManager.observeBookTask(bookUrl, AiTaskType.SUMMARIZE_CHAPTER, chapterIndex);
  }

  async start(book: Book, bookChapter: BookChapter, contentOverride: string | null = null,
    maxCharsPerChunk: number = GenerateChapterSummaryUseCase.DEFAULT_MAX_CHARS_PER_CHUNK,
    reasoningLevel: string = AiReasoningLevel.AUTO): Promise<string> {
    const content: string = await this.resolveContent(book, bookChapter, contentOverride);
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    const artifact: AiArtifact = await this.buildArtifact(book, bookChapter, content, preset);
    return this.aiTaskManager.submit(artifact, async (): Promise<string> => {
      let summary: string = '';
      await this.executeStream(book, bookChapter, content, maxCharsPerChunk, reasoningLevel,
        (event: SummaryStreamEvent) => {
          if (event.kind === SummaryStreamEvent.DONE) {
            summary = event.text;
          }
        });
      if (summary.trim().length === 0) {
        throw new Error('AI returned an empty chapter summary');
      }
      return summary;
    });
  }

  /** 上游返回 Result<String>：ArkTS 无 Result，失败抛错。 */
  async execute(book: Book, bookChapter: BookChapter, contentOverride: string | null = null,
    maxCharsPerChunk: number = GenerateChapterSummaryUseCase.DEFAULT_MAX_CHARS_PER_CHUNK,
    reasoningLevel: string = AiReasoningLevel.AUTO): Promise<string> {
    const content: string = await this.resolveContent(book, bookChapter, contentOverride);
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    const contentHash: string = md5Encode(content);
    const promptHash: string = md5Encode(preset.promptTemplate + CACHE_PROMPT_VERSION);
    const cached: AiArtifact | null = await this.aiArtifactGateway.getCachedArtifact(book.bookUrl,
      bookChapter.index, AiTaskType.SUMMARIZE_CHAPTER, contentHash, promptHash, preset.model.id);
    if (cached !== null && cached.output !== null) {
      return cached.output;
    }

    const chunks: TextChunk[] = ContentChunker.chunk(content, maxCharsPerChunk);
    if (chunks.length === 0) {
      throw new Error('Failed to chunk chapter content');
    }
    const toolContext: AiToolContext = GenerateChapterSummaryUseCase.toToolContext(book, bookChapter);
    const partialSummaries: string[] = [];
    for (const chunk of chunks) {
      partialSummaries.push(await this.generate(preset,
        'Chapter title: ' + bookChapter.title + '\n\nText:\n' + chunk.content, toolContext, reasoningLevel));
    }
    const summary: string = partialSummaries.length === 1
      ? partialSummaries[0]
      : await this.generate(preset,
        'Merge these partial summaries into one chapter summary:\n\n' + partialSummaries.join('\n\n'),
        toolContext, reasoningLevel);
    const now: number = Date.now();
    const artifact: AiArtifact = new AiArtifact();
    artifact.id = book.bookUrl + '_' + bookChapter.index + '_' + AiTaskType.SUMMARIZE_CHAPTER + '_'
      + contentHash + '_' + preset.model.id;
    artifact.taskType = AiTaskType.SUMMARIZE_CHAPTER;
    artifact.bookUrl = book.bookUrl;
    artifact.chapterIndex = bookChapter.index;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = preset.model.id;
    artifact.status = GenerateChapterSummaryUseCase.ARTIFACT_STATUS_SUCCESS;
    artifact.output = summary;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    await this.aiArtifactGateway.upsertArtifact(artifact);
    return summary;
  }

  /** 上游 `executeStream(...): Flow<StreamEvent>`：本端回调式（见 TODO 2）。 */
  async executeStream(book: Book, bookChapter: BookChapter, content: string,
    maxCharsPerChunk: number, reasoningLevel: string,
    onEvent: (event: SummaryStreamEvent) => void): Promise<void> {
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    const contentHash: string = md5Encode(content);
    const promptHash: string = md5Encode(preset.promptTemplate + CACHE_PROMPT_VERSION);
    const cached: AiArtifact | null = await this.aiArtifactGateway.getCachedArtifact(book.bookUrl,
      bookChapter.index, AiTaskType.SUMMARIZE_CHAPTER, contentHash, promptHash, preset.model.id);
    if (cached !== null && cached.output !== null) {
      onEvent(SummaryStreamEvent.content(cached.output));
      onEvent(SummaryStreamEvent.done(cached.output, ''));
      return;
    }
    const chunks: TextChunk[] = ContentChunker.chunk(content, maxCharsPerChunk);
    if (chunks.length === 0) {
      throw new Error('Failed to chunk chapter content');
    }
    const toolContext: AiToolContext = GenerateChapterSummaryUseCase.toToolContext(book, bookChapter);
    let userContent: string;
    if (chunks.length === 1) {
      userContent = 'Chapter title: ' + bookChapter.title + '\n\nText:\n' + content;
    } else {
      const partialSummaries: string[] = [];
      for (const chunk of chunks) {
        partialSummaries.push(await this.generate(preset,
          'Chapter title: ' + bookChapter.title + '\n\nText:\n' + chunk.content, toolContext, reasoningLevel));
      }
      userContent = 'Merge these partial summaries into one chapter summary:\n\n'
        + partialSummaries.join('\n\n');
    }

    let summary: string = '';
    let reasoning: string = '';
    await this.collectGenerateStream(preset, userContent, toolContext, reasoningLevel,
      (event: SummaryStreamEvent, text: string) => {
        if (event.kind === SummaryStreamEvent.CONTENT) {
          summary += text;
        } else if (event.kind === SummaryStreamEvent.REASONING) {
          reasoning += text;
        }
        onEvent(event);
      });
    const trimmed: string = summary.trim();
    if (trimmed.length === 0) {
      throw new Error('AI returned an empty chapter summary');
    }
    const now: number = Date.now();
    const artifact: AiArtifact = new AiArtifact();
    artifact.id = book.bookUrl + '_' + bookChapter.index + '_' + AiTaskType.SUMMARIZE_CHAPTER + '_'
      + contentHash + '_' + preset.model.id;
    artifact.taskType = AiTaskType.SUMMARIZE_CHAPTER;
    artifact.bookUrl = book.bookUrl;
    artifact.chapterIndex = bookChapter.index;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = preset.model.id;
    artifact.status = GenerateChapterSummaryUseCase.ARTIFACT_STATUS_SUCCESS;
    artifact.output = trimmed;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    await this.aiArtifactGateway.upsertArtifact(artifact);
    onEvent(SummaryStreamEvent.done(trimmed, reasoning));
  }

  private async resolveContent(book: Book, bookChapter: BookChapter,
    contentOverride: string | null): Promise<string> {
    if (contentOverride !== null) {
      return contentOverride;
    }
    const content: string | null = await this.bookContent.getContent(book, bookChapter);
    if (content === null) {
      throw new Error('Failed to read chapter content');
    }
    return content;
  }

  private async resolvePreset(): Promise<AiTaskPresetConfig> {
    const preset: AiTaskPresetConfig | null =
      await this.aiProfileGateway.getTaskPreset(AiTaskType.SUMMARIZE_CHAPTER);
    if (preset === null) {
      throw new Error('No AI model configured for chapter summary');
    }
    return preset;
  }

  private async buildArtifact(book: Book, bookChapter: BookChapter, content: string,
    preset: AiTaskPresetConfig): Promise<AiArtifact> {
    const contentHash: string = md5Encode(content);
    const promptHash: string = md5Encode(preset.promptTemplate + CACHE_PROMPT_VERSION);
    const now: number = Date.now();
    const artifact: AiArtifact = new AiArtifact();
    artifact.id = book.bookUrl + '_' + bookChapter.index + '_' + AiTaskType.SUMMARIZE_CHAPTER + '_'
      + contentHash + '_' + preset.model.id;
    artifact.taskType = AiTaskType.SUMMARIZE_CHAPTER;
    artifact.bookUrl = book.bookUrl;
    artifact.chapterIndex = bookChapter.index;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = preset.model.id;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    return artifact;
  }

  private async generate(preset: AiTaskPresetConfig, userContent: string, toolContext: AiToolContext,
    reasoningLevel: string): Promise<string> {
    return this.aiToolAwareGenerationUseCase.generate(GenerateChapterSummaryUseCase.request(
      preset, userContent, toolContext, reasoningLevel));
  }

  private async collectGenerateStream(preset: AiTaskPresetConfig, userContent: string,
    toolContext: AiToolContext, reasoningLevel: string,
    onChunk: (event: SummaryStreamEvent, text: string) => void): Promise<void> {
    await this.aiToolAwareGenerationUseCase.generateStream(
      GenerateChapterSummaryUseCase.request(preset, userContent, toolContext, reasoningLevel),
      (event: AiStreamEvent) => {
        if (event instanceof AiStreamEventContent) {
          const content: AiStreamEventContent = event as AiStreamEventContent;
          onChunk(SummaryStreamEvent.content(content.text), content.text);
        } else if (event instanceof AiStreamEventReasoning) {
          const reasoning: AiStreamEventReasoning = event as AiStreamEventReasoning;
          onChunk(SummaryStreamEvent.reasoning(reasoning.text), reasoning.text);
        }
        // ToolCallDelta：上游同样不处理
      });
  }

  private static request(preset: AiTaskPresetConfig, userContent: string, toolContext: AiToolContext,
    reasoningLevel: string): AiGenerateRequest {
    const messages: AiMessage[] = [
      new AiMessage(AiMessageRole.SYSTEM, preset.promptTemplate),
      new AiMessage(AiMessageRole.USER, userContent),
    ];
    // 上游 preset.params.copy(reasoningLevel = ...)：AUTO 表示沿用预设里的级别。
    const params: AiGenerationParams = preset.params.withReasoningLevel(
      reasoningLevel === AiReasoningLevel.AUTO ? preset.params.reasoningLevel : reasoningLevel);
    return new AiGenerateRequest(preset.model, messages, params, [], toolContext, null, null);
  }

  private static toToolContext(book: Book, bookChapter: BookChapter): AiToolContext {
    return new AiToolContext(book.bookUrl, book.name, bookChapter.index, bookChapter.title);
  }
}
