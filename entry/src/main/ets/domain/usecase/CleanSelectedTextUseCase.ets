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
  AiGenerationParams,
  AiMessage,
  AiMessageRole,
  AiPromptTemplate,
  AiReasoningLevel,
  AiTaskPresetConfig,
  AiTaskType,
  AiToolContext,
} from '../model/AiModels';
import { md5Encode } from '../../utils/MD5Utils';
import { AiToolAwareGenerationUseCase, CACHE_PROMPT_VERSION } from './AiToolAwareGenerationUseCase';
import { AiTaskManager, AiTaskReporter, AiTaskSnapshot } from './AiTaskManager';

/**
 * 上游 domain/usecase/CleanSelectedTextUseCase.kt（346 行）的 1:1 落地。
 *
 * 形态差异（本仓既有口径）：
 *  - suspend → async；Flow<StreamEvent> → 回调式 onEvent（executeStream 追加尾参 onEvent）；
 *  - sealed interface StreamEvent（Content/Reasoning/Done）→ 抽象基类
 *    CleanSelectedTextStreamEvent + 子类，kind 保留上游变体名，判型用 instanceof；
 *  - Gson JsonObject / JsonParser → buildUserContent 直接按字段顺序拼 JSON 串、
 *    parseCleanReplacement 用 JSON.parse + 字段类型校验（结构等价，差异范围见 README）；
 *  - AiArtifact.STATUS_SUCCESS → ARTIFACT_STATUS_SUCCESS = 1（产品实体无常量，与 AiTaskManager 同口径；
 *    上游值为 2，数字差异在 case 中按语义 SUCCESS 对比并登记）；
 *  - Flow 观察（observeTask / observeTaskById）→ 转发 AiTaskManager 的「回调 + 退订函数」；
 *  - Result<String>（execute）→ Promise resolve/reject。
 */
export abstract class CleanSelectedTextStreamEvent {
  readonly kind: string;

  constructor(kind: string) {
    this.kind = kind;
  }
}

export class CleanSelectedTextStreamContent extends CleanSelectedTextStreamEvent {
  readonly text: string;

  constructor(text: string) {
    super('Content');
    this.text = text;
  }
}

export class CleanSelectedTextStreamReasoning extends CleanSelectedTextStreamEvent {
  readonly text: string;

  constructor(text: string) {
    super('Reasoning');
    this.text = text;
  }
}

export class CleanSelectedTextStreamDone extends CleanSelectedTextStreamEvent {
  readonly replacement: string;
  readonly rawText: string;
  readonly reasoning: string;

  constructor(replacement: string, rawText: string, reasoning: string) {
    super('Done');
    this.replacement = replacement;
    this.rawText = rawText;
    this.reasoning = reasoning;
  }
}

interface RawCleanReplacement {
  replacement?: Object | null;
}

export class CleanSelectedTextUseCase {
  static readonly MAX_SELECTED_TEXT_CHARS: number = 6000;
  static readonly MAX_CONTEXT_CHARS: number = 1000;
  static readonly MAX_OUTPUT_TOKENS: number = 1200;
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

  /** 上游 observeTask(bookUrl, chapterIndex)：固定 CLEAN_SELECTION 任务类型 → 回调 + 退订函数 */
  observeTask(bookUrl: string, chapterIndex: number,
    listener: (snapshot: AiTaskSnapshot | null) => void): () => void {
    return this.aiTaskManager.observeBookTask(bookUrl, AiTaskType.CLEAN_SELECTION, chapterIndex,
      listener);
  }

  /** 上游 observeTaskById(taskId): Flow<AiTaskSnapshot?> → 回调 + 退订函数 */
  observeTaskById(taskId: string, listener: (snapshot: AiTaskSnapshot | null) => void): () => void {
    return this.aiTaskManager.observeTask(taskId, listener);
  }

  async start(bookUrl: string, chapterIndex: number, chapterTitle: string, selectedText: string,
    contextBefore: string, contextAfter: string,
    reasoningLevel: string = AiReasoningLevel.AUTO): Promise<string> {
    const preset: AiTaskPresetConfig | null = await this.resolvePreset();
    if (preset === null) {
      throw new Error('No AI model configured');
    }
    const input: string = this.buildUserContent(chapterTitle, selectedText,
      CleanSelectedTextUseCase.takeLast(contextBefore, CleanSelectedTextUseCase.MAX_CONTEXT_CHARS),
      CleanSelectedTextUseCase.takeLast(contextAfter, CleanSelectedTextUseCase.MAX_CONTEXT_CHARS));
    const contentHash: string = md5Encode(input);
    const promptHash: string = md5Encode(
      AiPromptTemplate.DEFAULT_CLEAN_SELECTION + CACHE_PROMPT_VERSION);
    const now: number = Date.now();
    const artifact: AiArtifact = new AiArtifact();
    artifact.id = bookUrl + '_' + chapterIndex + '_' + AiTaskType.CLEAN_SELECTION + '_'
      + contentHash + '_' + preset.model.id;
    artifact.taskType = AiTaskType.CLEAN_SELECTION;
    artifact.bookUrl = bookUrl;
    artifact.chapterIndex = chapterIndex;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = preset.model.id;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    return this.aiTaskManager.submit(artifact, async (reporter: AiTaskReporter): Promise<string> => {
      let replacement: string = '';
      await this.executeStream(bookUrl, chapterIndex, chapterTitle, selectedText, contextBefore,
        contextAfter, reasoningLevel, (event: CleanSelectedTextStreamEvent): void => {
          if (event instanceof CleanSelectedTextStreamContent) {
            reporter.appendContent((event as CleanSelectedTextStreamContent).text);
          } else if (event instanceof CleanSelectedTextStreamReasoning) {
            reporter.appendReasoning((event as CleanSelectedTextStreamReasoning).text);
          } else if (event instanceof CleanSelectedTextStreamDone) {
            replacement = (event as CleanSelectedTextStreamDone).replacement;
          }
        });
      return replacement;
    });
  }

  /** 上游 execute(...): Result<String> → Promise resolve/reject */
  async execute(bookUrl: string, chapterIndex: number, chapterTitle: string, selectedText: string,
    contextBefore: string, contextAfter: string,
    reasoningLevel: string = AiReasoningLevel.AUTO): Promise<string> {
    if (selectedText.trim().length === 0) {
      throw new Error('Selected text is empty');
    }
    if (selectedText.length > CleanSelectedTextUseCase.MAX_SELECTED_TEXT_CHARS) {
      throw new Error('Selected text is too long');
    }
    const preset: AiTaskPresetConfig | null = await this.resolvePreset();
    if (preset === null) {
      throw new Error('No AI model configured');
    }
    const prompt: string = preset.promptTemplate.trim().length === 0
      ? AiPromptTemplate.DEFAULT_CLEAN_SELECTION : preset.promptTemplate;
    const input: string = this.buildUserContent(chapterTitle, selectedText,
      CleanSelectedTextUseCase.takeLast(contextBefore, CleanSelectedTextUseCase.MAX_CONTEXT_CHARS),
      CleanSelectedTextUseCase.takeLast(contextAfter, CleanSelectedTextUseCase.MAX_CONTEXT_CHARS));
    const contentHash: string = md5Encode(input);
    const promptHash: string = md5Encode(prompt + CACHE_PROMPT_VERSION);

    const cached: AiArtifact | null = await this.aiArtifactGateway.getCachedArtifact(bookUrl,
      chapterIndex, AiTaskType.CLEAN_SELECTION, contentHash, promptHash, preset.model.id);
    if (cached !== null && cached.output !== null) {
      return cached.output;
    }

    const params: AiGenerationParams = this.cleanParams(preset, reasoningLevel);
    const request: AiGenerateRequest = new AiGenerateRequest(preset.model,
      [
        new AiMessage(AiMessageRole.SYSTEM, prompt),
        new AiMessage(AiMessageRole.USER, input),
      ], params, [], new AiToolContext(bookUrl, null, chapterIndex, chapterTitle));
    const responseText: string = await this.aiToolAwareGenerationUseCase.generate(request);
    const replacement: string = parseCleanReplacement(responseText);
    const now: number = Date.now();
    const artifact: AiArtifact = new AiArtifact();
    artifact.id = bookUrl + '_' + chapterIndex + '_' + AiTaskType.CLEAN_SELECTION + '_'
      + contentHash + '_' + preset.model.id;
    artifact.taskType = AiTaskType.CLEAN_SELECTION;
    artifact.bookUrl = bookUrl;
    artifact.chapterIndex = chapterIndex;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = preset.model.id;
    artifact.status = CleanSelectedTextUseCase.ARTIFACT_STATUS_SUCCESS;
    artifact.output = replacement;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    await this.aiArtifactGateway.upsertArtifact(artifact);
    return replacement;
  }

  /** 上游 executeStream(...): Flow<StreamEvent> → 回调式（追加尾参 onEvent）。 */
  async executeStream(bookUrl: string, chapterIndex: number, chapterTitle: string,
    selectedText: string, contextBefore: string, contextAfter: string, reasoningLevel: string,
    onEvent: (event: CleanSelectedTextStreamEvent) => void): Promise<void> {
    if (selectedText.trim().length === 0) {
      throw new Error('Selected text is empty');
    }
    if (selectedText.length > CleanSelectedTextUseCase.MAX_SELECTED_TEXT_CHARS) {
      throw new Error('Selected text is too long');
    }
    const preset: AiTaskPresetConfig | null = await this.resolvePreset();
    if (preset === null) {
      throw new Error('No AI model configured');
    }
    const prompt: string = AiPromptTemplate.DEFAULT_CLEAN_SELECTION;
    const input: string = this.buildUserContent(chapterTitle, selectedText,
      CleanSelectedTextUseCase.takeLast(contextBefore, CleanSelectedTextUseCase.MAX_CONTEXT_CHARS),
      CleanSelectedTextUseCase.takeLast(contextAfter, CleanSelectedTextUseCase.MAX_CONTEXT_CHARS));
    const contentHash: string = md5Encode(input);
    const promptHash: string = md5Encode(prompt + CACHE_PROMPT_VERSION);

    const cached: AiArtifact | null = await this.aiArtifactGateway.getCachedArtifact(bookUrl,
      chapterIndex, AiTaskType.CLEAN_SELECTION, contentHash, promptHash, preset.model.id);
    if (cached !== null && cached.output !== null) {
      const cachedOutput: string = cached.output;
      onEvent(new CleanSelectedTextStreamContent(cachedOutput));
      onEvent(new CleanSelectedTextStreamDone(cachedOutput, cachedOutput, ''));
      return;
    }

    let rawBuilder: string = '';
    let reasoningBuilder: string = '';
    const params: AiGenerationParams = this.cleanParams(preset, reasoningLevel);
    const request: AiGenerateRequest = new AiGenerateRequest(preset.model,
      [
        new AiMessage(AiMessageRole.SYSTEM, prompt),
        new AiMessage(AiMessageRole.USER, input),
      ], params, [], new AiToolContext(bookUrl, null, chapterIndex, chapterTitle));
    await this.aiToolAwareGenerationUseCase.generateStream(request,
      (event: AiStreamEvent): void => {
        if (event instanceof AiStreamEventContent) {
          const text: string = (event as AiStreamEventContent).text;
          rawBuilder += text;
          onEvent(new CleanSelectedTextStreamContent(text));
        } else if (event instanceof AiStreamEventReasoning) {
          const text: string = (event as AiStreamEventReasoning).text;
          reasoningBuilder += text;
          onEvent(new CleanSelectedTextStreamReasoning(text));
        }
        // AiStreamEventToolCallDelta → Unit（上游忽略）
      });

    const rawText: string = rawBuilder;
    const replacement: string = parseCleanReplacement(rawText);
    const now: number = Date.now();
    const artifact: AiArtifact = new AiArtifact();
    artifact.id = bookUrl + '_' + chapterIndex + '_' + AiTaskType.CLEAN_SELECTION + '_'
      + contentHash + '_' + preset.model.id;
    artifact.taskType = AiTaskType.CLEAN_SELECTION;
    artifact.bookUrl = bookUrl;
    artifact.chapterIndex = chapterIndex;
    artifact.contentHash = contentHash;
    artifact.promptHash = promptHash;
    artifact.modelProfileId = preset.model.id;
    artifact.status = CleanSelectedTextUseCase.ARTIFACT_STATUS_SUCCESS;
    artifact.output = replacement;
    artifact.createdAt = now;
    artifact.updatedAt = now;
    await this.aiArtifactGateway.upsertArtifact(artifact);
    onEvent(new CleanSelectedTextStreamDone(replacement, rawText, reasoningBuilder));
  }

  private async resolvePreset(): Promise<AiTaskPresetConfig | null> {
    let preset: AiTaskPresetConfig | null =
      await this.aiProfileGateway.getTaskPreset(AiTaskType.CLEAN_SELECTION);
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.SUMMARIZE_CHAPTER);
    }
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.CHAT);
    }
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.TRANSLATE_CHAPTER);
    }
    return preset;
  }

  /** 上游 preset.params.copy(maxOutputTokens = ..., reasoningLevel = ...) 的等价物 */
  private cleanParams(preset: AiTaskPresetConfig, reasoningLevel: string): AiGenerationParams {
    const maxOutputTokens: number = preset.params.maxOutputTokens !== null
      ? Math.min(preset.params.maxOutputTokens, CleanSelectedTextUseCase.MAX_OUTPUT_TOKENS)
      : CleanSelectedTextUseCase.MAX_OUTPUT_TOKENS;
    const effectiveReasoningLevel: string = reasoningLevel !== AiReasoningLevel.AUTO
      ? reasoningLevel : preset.params.reasoningLevel;
    return preset.params.withMaxOutputTokens(maxOutputTokens)
      .withReasoningLevel(effectiveReasoningLevel);
  }

  private buildUserContent(chapterTitle: string, selectedText: string, contextBefore: string,
    contextAfter: string): string {
    return '{"chapter_title":' + JSON.stringify(chapterTitle)
      + ',"context_before":' + JSON.stringify(contextBefore)
      + ',"selected_text":' + JSON.stringify(selectedText)
      + ',"context_after":' + JSON.stringify(contextAfter) + '}';
  }

  private static takeLast(text: string, maxChars: number): string {
    return text.length > maxChars ? text.substring(text.length - maxChars) : text;
  }
}

/**
 * 上游 internal fun parseCleanReplacement(rawResponse: String): String。
 * 去首尾空白 → 去三反引号围栏 → 取第一个 { 到最后一个 } → JSON 解析 → replacement 必须是非 null 字符串。
 */
export function parseCleanReplacement(rawResponse: string): string {
  const trimmed: string = rawResponse.trim();
  let withoutFence: string = trimmed;
  if (trimmed.startsWith('```')) {
    const newlineIndex: number = trimmed.indexOf('\n');
    const afterNewline: string = newlineIndex >= 0
      ? trimmed.substring(newlineIndex + 1) : trimmed.substring(3);
    const lastFence: number = afterNewline.lastIndexOf('```');
    const beforeFence: string = lastFence >= 0 ? afterNewline.substring(0, lastFence) : afterNewline;
    withoutFence = beforeFence.trim();
  }
  const objectStart: number = withoutFence.indexOf('{');
  const objectEnd: number = withoutFence.lastIndexOf('}');
  if (objectStart < 0 || objectEnd <= objectStart) {
    throw new Error('AI returned an invalid replacement');
  }
  let root: RawCleanReplacement;
  try {
    root = JSON.parse(withoutFence.substring(objectStart, objectEnd + 1)) as RawCleanReplacement;
  } catch (err) {
    throw new Error('AI returned an invalid replacement');
  }
  if (root === null || typeof root !== 'object') {
    throw new Error('AI returned an invalid replacement');
  }
  const replacement: Object | null | undefined = root.replacement;
  if (replacement === undefined || replacement === null || typeof replacement !== 'string') {
    throw new Error('AI returned an invalid replacement');
  }
  return replacement as string;
}
