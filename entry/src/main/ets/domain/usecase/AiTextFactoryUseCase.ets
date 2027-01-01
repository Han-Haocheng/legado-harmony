import { AiArtifact } from '../../data/entities/AiArtifact';
import { AiArtifactGateway } from '../gateway/AiArtifactGateway';
import { AiProfileGateway } from '../gateway/AiProfileGateway';
import {
  AiStreamEvent,
  AiStreamEventContent,
  AiStreamEventReasoning,
} from '../gateway/AiTextGateway';
import {
  AiGenerateRequest,
  AiMessage,
  AiMessageRole,
  AiPromptTemplate,
  AiReasoningLevel,
  AiTaskPresetConfig,
  AiTaskType,
  AiToolContext,
} from '../model/AiModels';
import { ContentChunker } from '../model/ContentChunker';
import { TextChunk } from '../model/TranslationModels';
import { md5Encode } from '../../utils/MD5Utils';
import { AiToolAwareGenerationUseCase, CACHE_PROMPT_VERSION } from './AiToolAwareGenerationUseCase';
import { AiTaskManager, AiTaskReporter, AiTaskSnapshot } from './AiTaskManager';

/**
 * 上游 domain/usecase/AiTextFactoryUseCase.kt（410 行）的 1:1 落地。
 *
 * 形态差异（本仓既有口径）：
 *  - suspend → async；Flow<StreamEvent> → 回调式 onEvent（executeStream 追加尾参 onEvent）；
 *  - 嵌套 data class Request → 顶层 AiTextFactoryRequest（ArkTS 无嵌套类型，且无命名参数：
 *    必填字段在前、默认字段在后，字段名与默认值逐项对齐上游）；
 *  - sealed interface StreamEvent（Content/Reasoning/Done）→ 抽象基类
 *    AiTextFactoryStreamEvent + 子类 AiTextFactoryStreamContent / Reasoning / Done，
 *    kind 保留上游变体名，判型用 instanceof（与 AiStreamEvent 同口径）；
 *  - AiArtifact.STATUS_SUCCESS → ARTIFACT_STATUS_SUCCESS = 1（产品实体无常量，与 AiTaskManager /
 *    GenerateChapterSummary 同口径；上游值为 2，数字差异在 case 中按语义 SUCCESS 对比并登记）；
 *  - Flow 观察（observeTask / observeTaskById）→ 转发 AiTaskManager 的「回调 + 退订函数」；
 *  - Result<String>（execute）→ Promise resolve/reject；
 *  - preset.params.copy(...) → AiGenerationParams.withReasoningLevel（返回新实例）。
 */
export abstract class AiTextFactoryStreamEvent {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

export class AiTextFactoryStreamContent extends AiTextFactoryStreamEvent {
  readonly text: string;

  constructor(text: string) {
    super('Content');
    this.text = text;
  }
}

export class AiTextFactoryStreamReasoning extends AiTextFactoryStreamEvent {
  readonly text: string;

  constructor(text: string) {
    super('Reasoning');
    this.text = text;
  }
}

export class AiTextFactoryStreamDone extends AiTextFactoryStreamEvent {
  readonly text: string;
  readonly reasoning: string;

  constructor(text: string, reasoning: string) {
    super('Done');
    this.text = text;
    this.reasoning = reasoning;
  }
}

/** 上游嵌套 data class Request（字段名/类型/默认值逐项对齐；构造参数：必填在前，默认值在后） */
export class AiTextFactoryRequest {
  readonly bookUrl: string;
  readonly chapterIndex: number | null;
  readonly chapterTitle: string;
  readonly inputText: string;
  readonly taskType: string;
  readonly userInstruction: string;
  readonly referenceText: string;
  readonly maxCharsPerChunk: number;
  readonly skipCache: boolean;
  readonly artifactContentHash: string | null;
  readonly reasoningLevel: string;

  constructor(bookUrl: string, inputText: string, userInstruction: string,
    chapterIndex: number | null = null, chapterTitle: string = '',
    taskType: string = AiTaskType.TEXT_FACTORY, referenceText: string = '',
    maxCharsPerChunk: number = AiTextFactoryUseCase.DEFAULT_MAX_CHARS_PER_CHUNK,
    skipCache: boolean = false, artifactContentHash: string | null = null,
    reasoningLevel: string = AiReasoningLevel.AUTO) {
    this.bookUrl = bookUrl;
    this.chapterIndex = chapterIndex;
    this.chapterTitle = chapterTitle;
    this.inputText = inputText;
    this.taskType = taskType;
    this.userInstruction = userInstruction;
    this.referenceText = referenceText;
    this.maxCharsPerChunk = maxCharsPerChunk;
    this.skipCache = skipCache;
    this.artifactContentHash = artifactContentHash;
    this.reasoningLevel = reasoningLevel;
  }

  /** 上游 Request.toToolContext() */
  toToolContext(): AiToolContext {
    return new AiToolContext(this.bookUrl, null, this.chapterIndex,
      this.chapterTitle.trim().length > 0 ? this.chapterTitle : null);
  }

  /** 上游 Request.buildArtifactId(contentHash, modelProfileId, createdAt) */
  buildArtifactId(contentHash: string, modelProfileId: string, createdAt: number): string {
    const baseId: string = this.bookUrl + '_' + this.chapterIndex + '_' + this.taskType + '_'
      + contentHash + '_' + modelProfileId;
    return this.skipCache ? baseId + '_' + createdAt : baseId;
  }
}

/** 上游 StringBuilder 对（outputBuilder / reasoningBuilder）的等价承载 */
class AiTextFactoryStreamBuilders {
  output: string = '';
  reasoning: string = '';

  appendOutput(text: string): void {
    this.output += text;
  }

  appendReasoning(text: string): void {
    this.reasoning += text;
  }
}

export class AiTextFactoryUseCase {
  static readonly DEFAULT_MAX_CHARS_PER_CHUNK: number = 8000;
  /** 上游 AiArtifact.STATUS_SUCCESS（上游值 2；产品实体无常量，按本仓实体语义口径用 1，见文件头） */
  static readonly ARTIFACT_STATUS_SUCCESS: number = 1;

  private readonly aiProfileGateway: AiProfileGateway;
  private readonly aiToolAwareGenerationUseCase: AiToolAwareGenerationUseCase;
  private readonly aiArtifactGateway: AiArtifactGateway;
  private readonly aiTaskManager: AiTaskManager;

  constructor(aiProfileGateway: AiProfileGateway,
    aiToolAwareGenerationUseCase: AiToolAwareGenerationUseCase,
    aiArtifactGateway: AiArtifactGateway, aiTaskManager: AiTaskManager) {
    this.aiProfileGateway = aiProfileGateway;
    this.aiToolAwareGenerationUseCase = aiToolAwareGenerationUseCase;
    this.aiArtifactGateway = aiArtifactGateway;
    this.aiTaskManager = aiTaskManager;
  }

  /** 上游 observeTask(bookUrl, taskType, chapterIndex): Flow<AiTaskSnapshot?> → 回调 + 退订函数 */
  observeTask(bookUrl: string, taskType: string, chapterIndex: number | null,
    listener: (snapshot: AiTaskSnapshot | null) => void): () => void {
    return this.aiTaskManager.observeBookTask(bookUrl, taskType, chapterIndex, listener);
  }

  /** 上游 observeTaskById(taskId): Flow<AiTaskSnapshot?> → 回调 + 退订函数 */
  observeTaskById(taskId: string, listener: (snapshot: AiTaskSnapshot | null) => void): () => void {
    return this.aiTaskManager.observeTask(taskId, listener);
  }

  async start(request: AiTextFactoryRequest): Promise<string> {
    const preset: AiTaskPresetConfig | null = await this.resolvePreset(request.taskType);
    if (preset === null) {
      throw new Error('No AI model configured');
    }
    const systemPrompt: string = this.buildSystemPrompt(preset, request.userInstruction);
    const userInput: string = this.buildUserInput(request.chapterTitle, request.inputText,
      request.referenceText);
    const contentHash: string = request.artifactContentHash !== null
      ? request.artifactContentHash : md5Encode(userInput);
    const promptHash: string = md5Encode(systemPrompt + CACHE_PROMPT_VERSION);
    const now: number = Date.now();
    const artifact: AiArtifact = new AiArtifact();
    artifact.id = request.buildArtifactId(contentHash, preset.model.id, now);
    artifact.taskType = request.taskType;
    artifact.bookUrl = request.bookUrl;
    artifact.chapterIndex = request.chapterIndex;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = preset.model.id;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    return this.aiTaskManager.submit(artifact, async (reporter: AiTaskReporter): Promise<string> => {
      let output: string = '';
      await this.executeStream(request, (event: AiTextFactoryStreamEvent): void => {
        if (event instanceof AiTextFactoryStreamContent) {
          reporter.appendContent((event as AiTextFactoryStreamContent).text);
        } else if (event instanceof AiTextFactoryStreamReasoning) {
          reporter.appendReasoning((event as AiTextFactoryStreamReasoning).text);
        } else if (event instanceof AiTextFactoryStreamDone) {
          output = (event as AiTextFactoryStreamDone).text;
        }
      });
      return output;
    });
  }

  /**
   * 上游 execute(request): Result<String> → Promise resolve/reject。
   * 注意上游是 runCatching { ... }.onFailure { if CancellationException throw }，其余异常包成 Result.failure；
   * 本端 Promise 语义即「异常 reject」，非取消类异常行为等价。
   */
  async execute(request: AiTextFactoryRequest): Promise<string> {
    if (request.inputText.trim().length === 0) {
      throw new Error('Input text is empty');
    }
    if (request.userInstruction.trim().length === 0) {
      throw new Error('Instruction is empty');
    }
    const preset: AiTaskPresetConfig | null = await this.resolvePreset(request.taskType);
    if (preset === null) {
      throw new Error('No AI model configured');
    }
    const systemPrompt: string = this.buildSystemPrompt(preset, request.userInstruction);
    const userInput: string = this.buildUserInput(request.chapterTitle, request.inputText,
      request.referenceText);
    const contentHash: string = request.artifactContentHash !== null
      ? request.artifactContentHash : md5Encode(userInput);
    const promptHash: string = md5Encode(systemPrompt + CACHE_PROMPT_VERSION);

    if (!request.skipCache) {
      const cached: AiArtifact | null = await this.aiArtifactGateway.getCachedArtifact(
        request.bookUrl, request.chapterIndex, request.taskType, contentHash, promptHash,
        preset.model.id);
      if (cached !== null && cached.output !== null) {
        return cached.output;
      }
    }

    const chunks: TextChunk[] = ContentChunker.chunk(request.inputText,
      request.maxCharsPerChunk >= 1000 ? request.maxCharsPerChunk : 1000);
    if (chunks.length === 0) {
      throw new Error('Failed to chunk input text');
    }
    const toolContext: AiToolContext = request.toToolContext();
    const partialOutputs: string[] = [];
    for (const chunk of chunks) {
      partialOutputs.push(await this.generate(preset, systemPrompt,
        this.buildUserInput(request.chapterTitle, chunk.content, request.referenceText),
        toolContext, request.reasoningLevel));
    }
    let output: string;
    if (partialOutputs.length === 1) {
      output = partialOutputs[0];
    } else {
      output = await this.generate(preset, systemPrompt, this.buildMergeUserInput(partialOutputs),
        toolContext, request.reasoningLevel);
    }
    const now: number = Date.now();
    const artifact: AiArtifact = new AiArtifact();
    artifact.id = request.buildArtifactId(contentHash, preset.model.id, now);
    artifact.taskType = request.taskType;
    artifact.bookUrl = request.bookUrl;
    artifact.chapterIndex = request.chapterIndex;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = preset.model.id;
    artifact.status = AiTextFactoryUseCase.ARTIFACT_STATUS_SUCCESS;
    artifact.output = output;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    await this.aiArtifactGateway.upsertArtifact(artifact);
    return output;
  }

  /** 上游 executeStream(request): Flow<StreamEvent> → 回调式（追加尾参 onEvent）。 */
  async executeStream(request: AiTextFactoryRequest,
    onEvent: (event: AiTextFactoryStreamEvent) => void): Promise<void> {
    if (request.inputText.trim().length === 0) {
      throw new Error('Input text is empty');
    }
    if (request.userInstruction.trim().length === 0) {
      throw new Error('Instruction is empty');
    }
    const preset: AiTaskPresetConfig | null = await this.resolvePreset(request.taskType);
    if (preset === null) {
      throw new Error('No AI model configured');
    }
    const systemPrompt: string = this.buildSystemPrompt(preset, request.userInstruction);
    const userInput: string = this.buildUserInput(request.chapterTitle, request.inputText,
      request.referenceText);
    const contentHash: string = request.artifactContentHash !== null
      ? request.artifactContentHash : md5Encode(userInput);
    const promptHash: string = md5Encode(systemPrompt + CACHE_PROMPT_VERSION);

    if (!request.skipCache) {
      const cached: AiArtifact | null = await this.aiArtifactGateway.getCachedArtifact(
        request.bookUrl, request.chapterIndex, request.taskType, contentHash, promptHash,
        preset.model.id);
      if (cached !== null && cached.output !== null) {
        const cachedOutput: string = cached.output;
        onEvent(new AiTextFactoryStreamContent(cachedOutput));
        onEvent(new AiTextFactoryStreamDone(cachedOutput, ''));
        return;
      }
    }

    const chunks: TextChunk[] = ContentChunker.chunk(request.inputText,
      request.maxCharsPerChunk >= 1000 ? request.maxCharsPerChunk : 1000);
    if (chunks.length === 0) {
      throw new Error('Failed to chunk input text');
    }

    const builders: AiTextFactoryStreamBuilders = new AiTextFactoryStreamBuilders();
    const toolContext: AiToolContext = request.toToolContext();
    if (chunks.length === 1) {
      await this.collectGenerateStream(preset, systemPrompt, userInput, toolContext, builders,
        onEvent, request.reasoningLevel);
    } else {
      const partialOutputs: string[] = [];
      for (const chunk of chunks) {
        partialOutputs.push(await this.generate(preset, systemPrompt,
          this.buildUserInput(request.chapterTitle, chunk.content, request.referenceText),
          toolContext, request.reasoningLevel));
      }
      const merged: string = await this.generate(preset, systemPrompt,
        this.buildMergeUserInput(partialOutputs), toolContext, request.reasoningLevel);
      builders.appendOutput(merged);
      onEvent(new AiTextFactoryStreamContent(merged));
    }

    const output: string = builders.output.trim();
    if (output.length === 0) {
      throw new Error('AI returned empty text');
    }
    const reasoning: string = builders.reasoning;
    const now: number = Date.now();
    const artifact: AiArtifact = new AiArtifact();
    artifact.id = request.buildArtifactId(contentHash, preset.model.id, now);
    artifact.taskType = request.taskType;
    artifact.bookUrl = request.bookUrl;
    artifact.chapterIndex = request.chapterIndex;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = preset.model.id;
    artifact.status = AiTextFactoryUseCase.ARTIFACT_STATUS_SUCCESS;
    artifact.output = output;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    await this.aiArtifactGateway.upsertArtifact(artifact);
    onEvent(new AiTextFactoryStreamDone(output, reasoning));
  }

  private async resolvePreset(taskType: string): Promise<AiTaskPresetConfig | null> {
    let preset: AiTaskPresetConfig | null = await this.aiProfileGateway.getTaskPreset(taskType);
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.TEXT_FACTORY);
    }
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.CHAT);
    }
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.SUMMARIZE_CHAPTER);
    }
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.TRANSLATE_CHAPTER);
    }
    return preset;
  }

  private buildSystemPrompt(preset: AiTaskPresetConfig, userInstruction: string): string {
    const basePrompt: string = preset.promptTemplate.trim().length === 0
      ? AiPromptTemplate.DEFAULT_TEXT_FACTORY : preset.promptTemplate;
    let out: string = basePrompt.trim();
    out += '\n\nOutput contract:\n';
    out += '- Return only the final text that should replace the original "Text to process".\n';
    out += '- Do not output the chapter title, book title, headings, subtitles, labels, or section names unless they already appear inside "Text to process" and must remain part of the body.\n';
    out += '- Treat "Chapter title" and reference excerpts as context metadata, not as content to copy into the result.\n';
    out += '- Do not add Markdown fences, bullet labels, explanations, summaries, notes, or prefaces.\n';
    out += '- Preserve intentional paragraph breaks and ordinary prose formatting. Do not wrap the whole result in quotes.\n\n';
    out += 'User instruction:\n';
    out += userInstruction;
    return out;
  }

  private buildUserInput(chapterTitle: string, text: string, referenceText: string): string {
    let out: string = '';
    if (chapterTitle.trim().length > 0) {
      out += 'Chapter title: ' + chapterTitle + '\n\n';
    }
    if (referenceText.trim().length > 0) {
      out += 'Reference excerpts from other chapters. Use them only for continuity, names, relationships, timeline, and tone. Do not rewrite or summarize these excerpts:\n';
      out += referenceText + '\n\n';
    }
    out += 'Text to process:\n';
    out += text;
    return out;
  }

  private buildMergeUserInput(partialOutputs: string[]): string {
    return 'Merge these processed text chunks into one coherent replacement text. '
      + 'Return only the merged body text; do not add a chapter title, heading, label, or explanation.\n\n'
      + partialOutputs.join('\n\n');
  }

  private async generate(preset: AiTaskPresetConfig, systemPrompt: string, userContent: string,
    toolContext: AiToolContext | null, reasoningLevel: string): Promise<string> {
    const request: AiGenerateRequest = AiTextFactoryUseCase.buildGenerateRequest(preset,
      systemPrompt, userContent, toolContext, reasoningLevel);
    return await this.aiToolAwareGenerationUseCase.generate(request);
  }

  private static buildGenerateRequest(preset: AiTaskPresetConfig, systemPrompt: string,
    userContent: string, toolContext: AiToolContext | null, reasoningLevel: string): AiGenerateRequest {
    const effectiveReasoningLevel: string = reasoningLevel !== AiReasoningLevel.AUTO
      ? reasoningLevel : preset.params.reasoningLevel;
    const params = preset.params.withReasoningLevel(effectiveReasoningLevel);
    return new AiGenerateRequest(preset.model,
      [
        new AiMessage(AiMessageRole.SYSTEM, systemPrompt),
        new AiMessage(AiMessageRole.USER, userContent),
      ], params, [], toolContext);
  }

  private async collectGenerateStream(preset: AiTaskPresetConfig, systemPrompt: string,
    userContent: string, toolContext: AiToolContext | null, builders: AiTextFactoryStreamBuilders,
    emitEvent: (event: AiTextFactoryStreamEvent) => void, reasoningLevel: string): Promise<void> {
    const request: AiGenerateRequest = AiTextFactoryUseCase.buildGenerateRequest(preset,
      systemPrompt, userContent, toolContext, reasoningLevel);
    await this.aiToolAwareGenerationUseCase.generateStream(request, (event: AiStreamEvent): void => {
      if (event instanceof AiStreamEventContent) {
        const text: string = (event as AiStreamEventContent).text;
        builders.appendOutput(text);
        emitEvent(new AiTextFactoryStreamContent(text));
      } else if (event instanceof AiStreamEventReasoning) {
        const text: string = (event as AiStreamEventReasoning).text;
        builders.appendReasoning(text);
        emitEvent(new AiTextFactoryStreamReasoning(text));
      }
      // AiStreamEventToolCallDelta → Unit（上游忽略）
    });
  }
}
