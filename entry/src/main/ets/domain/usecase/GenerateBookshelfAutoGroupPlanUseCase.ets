import { AiProfileGateway } from '../gateway/AiProfileGateway';
import { AiTextGateway } from '../gateway/AiTextGateway';
import { BookshelfAutoGroupGateway } from '../gateway/BookshelfAutoGroupGateway';
import { BookshelfAutoGroupPromptGateway } from '../gateway/BookshelfAutoGroupPromptGateway';
import {
  AiGenerateRequest,
  AiGenerationParams,
  AiMessage,
  AiMessageRole,
  AiReasoningLevel,
  AiTaskPresetConfig,
  AiTaskType,
} from '../model/AiModels';
import {
  BookshelfAutoGroupBook,
  BookshelfAutoGroupErrorReason,
  BookshelfAutoGroupException,
  BookshelfAutoGroupIgnoredBook,
  BookshelfAutoGroupOptions,
  BookshelfAutoGroupPlan,
  BookshelfAutoGroupPlanBook,
  BookshelfAutoGroupPlanGroup,
  BookshelfAutoGroupPreflight,
  BookshelfAutoGroupProgress,
  BookshelfAutoGroupSource,
} from '../model/BookshelfAutoGroup';
import { BookshelfAutoGroupPromptText } from '../model/BookshelfAutoGroupPromptText';
import { BookshelfAutoGroupPlanParser } from './BookshelfAutoGroupPlanParser';

/**
 * 上游 domain/usecase/GenerateBookshelfAutoGroupPlanUseCase.kt（487 行）的 1:1 落地。
 *
 * 形态差异（本仓既有口径）：
 *  - suspend → async；Flow → 回调式分页（onProgress）；
 *  - 私有 data class PromptBook / InputBudget → 文件内私有类 AutoGroupPromptBook / AutoGroupInputBudget；
 *  - Gson 序列化（Gson() 默认：紧凑 JSON、不转义 HTML、serializeNulls=false）→ JSON.stringify
 *    的 DTO 接口对象（字段按上游 toPromptMap / toPromptJson 的插入顺序，空 optional 字段不赋值）；
 *  - BookshelfAutoGroupPlan.copy(...) / Group.copy(...) → 逐字段复制（copyPlanGroup / 新对象）；
 *  - StringBuilder.appendXxx 扩展 → 静态方法拼串；
 *  - UTF-8 字节数按 Java String.getBytes(UTF_8) 口径手算（utf8ByteLength，含代理对）；
 *  - preset.runtimeOptions 依赖 AiModels.ets 本批补齐的 runtimeOptions 字段（上游 AiTaskPresetConfig 第 7 字段）；
 *  - 异常 BookshelfAutoGroupException(reason) 语义不变（产品异常继承 Error，message 为空串）。
 */
interface AutoGroupPromptBookDto {
  id: string;
  name: string;
  author?: string;
  kind?: string;
  intro?: string;
  currentGroups?: string[];
}

interface AutoGroupPromptBookRefDto {
  id: string;
  reason: string;
}

interface AutoGroupPromptGroupDto {
  name: string;
  description: string;
  books: AutoGroupPromptBookRefDto[];
}

interface AutoGroupPromptPlanDto {
  groups: AutoGroupPromptGroupDto[];
  ignoredBooks: AutoGroupPromptBookRefDto[];
}

/** 上游私有 data class PromptBook(id: String, book: BookshelfAutoGroupBook) */
class AutoGroupPromptBook {
  readonly id: string;
  readonly book: BookshelfAutoGroupBook;

  constructor(id: string, book: BookshelfAutoGroupBook) {
    this.id = id;
    this.book = book;
  }
}

/** 上游私有 data class InputBudget(maxChars, maxUtf8Bytes) */
class AutoGroupInputBudget {
  readonly maxChars: number;
  readonly maxUtf8Bytes: number;

  constructor(maxChars: number, maxUtf8Bytes: number) {
    this.maxChars = maxChars;
    this.maxUtf8Bytes = maxUtf8Bytes;
  }

  /** 上游 val effectiveCharLimit: Int get() = minOf(maxChars, maxUtf8Bytes) */
  get effectiveCharLimit(): number {
    return Math.min(this.maxChars, this.maxUtf8Bytes);
  }

  /** 上游 fun fits(systemPrompt, userPrompt)：字符数与 UTF-8 字节数双上限 */
  fits(systemPrompt: string, userPrompt: string): boolean {
    const charCount: number = systemPrompt.length + userPrompt.length;
    if (charCount > this.maxChars) {
      return false;
    }
    const utf8Bytes: number = GenerateBookshelfAutoGroupPlanUseCase.utf8ByteLength(systemPrompt)
      + GenerateBookshelfAutoGroupPlanUseCase.utf8ByteLength(userPrompt);
    return utf8Bytes <= this.maxUtf8Bytes;
  }
}

export class GenerateBookshelfAutoGroupPlanUseCase {
  static readonly DEFAULT_MAX_INPUT_CHARS: number = 10000;
  static readonly DEFAULT_OUTPUT_RESERVE: number = 4096;
  static readonly MIN_INPUT_CHARS: number = 512;
  static readonly MAX_BOOKS_PER_BATCH: number = 30;
  static readonly SHARED_GROUP_NAMES_RESERVE_CHARS: number = 640;
  static readonly SHARED_GROUP_NAMES_RESERVE_UTF8_BYTES: number = 640;
  static readonly AUTO_GROUP_TEMPERATURE: number = 0.3;

  private readonly gateway: BookshelfAutoGroupGateway;
  private readonly promptGateway: BookshelfAutoGroupPromptGateway;
  private readonly aiProfileGateway: AiProfileGateway;
  private readonly aiTextGateway: AiTextGateway;
  private readonly parser: BookshelfAutoGroupPlanParser = new BookshelfAutoGroupPlanParser();

  constructor(gateway: BookshelfAutoGroupGateway, promptGateway: BookshelfAutoGroupPromptGateway,
    aiProfileGateway: AiProfileGateway, aiTextGateway: AiTextGateway) {
    this.gateway = gateway;
    this.promptGateway = promptGateway;
    this.aiProfileGateway = aiProfileGateway;
    this.aiTextGateway = aiTextGateway;
  }

  async loadSource(): Promise<BookshelfAutoGroupSource> {
    return await this.gateway.loadSource();
  }

  async preflight(source: BookshelfAutoGroupSource, groupingInstruction: string = '',
    options: BookshelfAutoGroupOptions = new BookshelfAutoGroupOptions()):
    Promise<BookshelfAutoGroupPreflight> {
    this.validateSource(source);
    const analysisSource: BookshelfAutoGroupSource = this.forAnalysis(source, options);
    if (analysisSource.books.length === 0) {
      const empty: BookshelfAutoGroupPreflight = new BookshelfAutoGroupPreflight();
      empty.analyzedBookCount = 0;
      empty.effectiveInputCharLimit = 0;
      empty.estimatedRequestCount = 0;
      return empty;
    }
    const promptText: BookshelfAutoGroupPromptText = this.promptGateway.getPromptText();
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    const systemPrompt: string = this.resolveSystemPrompt(preset, promptText);
    const inputBudget: AutoGroupInputBudget = this.effectiveInputBudget(preset);
    const batches: AutoGroupPromptBook[][] = this.createBatches(analysisSource,
      this.batchInputBudget(inputBudget), systemPrompt,
      (books: AutoGroupPromptBook[]): string =>
        this.buildGeneratePrompt(analysisSource, books, groupingInstruction, [], options, promptText));
    const result: BookshelfAutoGroupPreflight = new BookshelfAutoGroupPreflight();
    result.analyzedBookCount = analysisSource.bookCount;
    result.effectiveInputCharLimit = inputBudget.effectiveCharLimit;
    result.estimatedRequestCount = batches.length;
    return result;
  }

  async generate(source: BookshelfAutoGroupSource, groupingInstruction: string,
    options: BookshelfAutoGroupOptions = new BookshelfAutoGroupOptions(),
    onProgress: (progress: BookshelfAutoGroupProgress) => void = (progress: BookshelfAutoGroupProgress): void => {}):
    Promise<BookshelfAutoGroupPlan> {
    this.validateSource(source);
    const analysisSource: BookshelfAutoGroupSource = this.forAnalysis(source, options);
    if (analysisSource.books.length === 0) {
      return GenerateBookshelfAutoGroupPlanUseCase.emptyPlan();
    }
    const promptText: BookshelfAutoGroupPromptText = this.promptGateway.getPromptText();
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    const systemPrompt: string = this.resolveSystemPrompt(preset, promptText);
    const inputBudget: AutoGroupInputBudget = this.effectiveInputBudget(preset);
    const batches: AutoGroupPromptBook[][] = this.createBatches(analysisSource,
      this.batchInputBudget(inputBudget), systemPrompt,
      (books: AutoGroupPromptBook[]): string =>
        this.buildGeneratePrompt(analysisSource, books, groupingInstruction, [], options, promptText));
    const plans: BookshelfAutoGroupPlan[] = [];
    const proposedGroupNames: Set<string> = new Set<string>();
    for (let index = 0; index < batches.length; index++) {
      const batch: AutoGroupPromptBook[] = batches[index];
      const progress: BookshelfAutoGroupProgress = new BookshelfAutoGroupProgress();
      progress.currentBatch = index + 1;
      progress.totalBatches = batches.length;
      onProgress(progress);
      const sharedGroupNames: string[] = this.fitSharedGroupNames(
        Array.from(proposedGroupNames), inputBudget, systemPrompt,
        (names: string[]): string => this.buildGeneratePrompt(analysisSource, batch,
          groupingInstruction, names, options, promptText));
      const plan: BookshelfAutoGroupPlan = await this.generateBatch(preset, systemPrompt,
        this.buildGeneratePrompt(analysisSource, batch, groupingInstruction, sharedGroupNames,
          options, promptText), batch,
        new Set<string>(analysisSource.existingGroupNames), options);
      plans.push(plan);
      for (const group of plan.groups) {
        proposedGroupNames.add(group.name);
      }
    }
    return this.mergePlans(plans, analysisSource);
  }

  async revise(source: BookshelfAutoGroupSource, currentPlan: BookshelfAutoGroupPlan,
    instruction: string, options: BookshelfAutoGroupOptions = new BookshelfAutoGroupOptions(),
    onProgress: (progress: BookshelfAutoGroupProgress) => void = (progress: BookshelfAutoGroupProgress): void => {}):
    Promise<BookshelfAutoGroupPlan> {
    if (instruction.trim().length === 0) {
      throw new Error('Revision instruction is required');
    }
    this.validateSource(source);
    const analysisSource: BookshelfAutoGroupSource = this.forAnalysis(source, options);
    if (analysisSource.books.length === 0) {
      return GenerateBookshelfAutoGroupPlanUseCase.emptyPlan();
    }
    const promptText: BookshelfAutoGroupPromptText = this.promptGateway.getPromptText();
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    const systemPrompt: string = this.resolveSystemPrompt(preset, promptText);
    const inputBudget: AutoGroupInputBudget = this.effectiveInputBudget(preset);
    const batches: AutoGroupPromptBook[][] = this.createBatches(analysisSource,
      this.batchInputBudget(inputBudget), systemPrompt,
      (books: AutoGroupPromptBook[]): string => this.buildRevisePrompt(analysisSource, currentPlan,
        books, instruction, [], options, promptText));
    const plans: BookshelfAutoGroupPlan[] = [];
    const proposedGroupNames: Set<string> = new Set<string>();
    for (const group of currentPlan.groups) {
      proposedGroupNames.add(group.name);
    }
    for (let index = 0; index < batches.length; index++) {
      const batch: AutoGroupPromptBook[] = batches[index];
      const progress: BookshelfAutoGroupProgress = new BookshelfAutoGroupProgress();
      progress.currentBatch = index + 1;
      progress.totalBatches = batches.length;
      onProgress(progress);
      const sharedGroupNames: string[] = this.fitSharedGroupNames(
        Array.from(proposedGroupNames), inputBudget, systemPrompt,
        (names: string[]): string => this.buildRevisePrompt(analysisSource, currentPlan, batch,
          instruction, names, options, promptText));
      const plan: BookshelfAutoGroupPlan = await this.generateBatch(preset, systemPrompt,
        this.buildRevisePrompt(analysisSource, currentPlan, batch, instruction, sharedGroupNames,
          options, promptText), batch,
        new Set<string>(analysisSource.existingGroupNames), options);
      plans.push(plan);
      for (const group of plan.groups) {
        proposedGroupNames.add(group.name);
      }
    }
    return this.mergePlans(plans, analysisSource);
  }

  private async generateBatch(preset: AiTaskPresetConfig, systemPrompt: string, prompt: string,
    books: AutoGroupPromptBook[], existingGroupNames: Set<string>,
    options: BookshelfAutoGroupOptions): Promise<BookshelfAutoGroupPlan> {
    const request: AiGenerateRequest = new AiGenerateRequest(preset.model,
      [
        new AiMessage(AiMessageRole.SYSTEM, systemPrompt),
        new AiMessage(AiMessageRole.USER, prompt),
      ], this.autoGroupParams(preset, options));
    const response: string = (await this.aiTextGateway.generate(request)).text;
    const booksByPromptId: Map<string, BookshelfAutoGroupBook> =
      new Map<string, BookshelfAutoGroupBook>();
    for (const promptBook of books) {
      booksByPromptId.set(promptBook.id, promptBook.book);
    }
    return this.parser.parse(response, booksByPromptId, existingGroupNames);
  }

  private async resolvePreset(): Promise<AiTaskPresetConfig> {
    let preset: AiTaskPresetConfig | null =
      await this.aiProfileGateway.getTaskPreset(AiTaskType.BOOKSHELF_AUTO_GROUP);
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.CHAT);
    }
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.TEXT_FACTORY);
    }
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.SUMMARIZE_BOOK);
    }
    if (preset === null) {
      preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.SUMMARIZE_CHAPTER);
    }
    if (preset === null) {
      throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.MissingModel);
    }
    return preset;
  }

  private resolveSystemPrompt(preset: AiTaskPresetConfig,
    promptText: BookshelfAutoGroupPromptText): string {
    let taskPrompt: string | null = null;
    if (preset.taskType === AiTaskType.BOOKSHELF_AUTO_GROUP
      && preset.promptTemplate.trim().length > 0) {
      taskPrompt = preset.promptTemplate;
    }
    const base: string = taskPrompt !== null ? taskPrompt : promptText.defaultSystemPrompt;
    return base + '\n\n' + promptText.mandatoryRules;
  }

  private validateSource(source: BookshelfAutoGroupSource): void {
    if (source.books.length === 0) {
      throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.EmptyBookshelf);
    }
  }

  /** 上游 BookshelfAutoGroupSource.forAnalysis(options)：增量模式下只分析未分组书 */
  private forAnalysis(source: BookshelfAutoGroupSource,
    options: BookshelfAutoGroupOptions): BookshelfAutoGroupSource {
    if (!options.incrementalOnly) {
      return source;
    }
    const filtered: BookshelfAutoGroupSource = new BookshelfAutoGroupSource();
    filtered.existingGroupNames = source.existingGroupNames;
    filtered.books = source.books.filter(
      (book: BookshelfAutoGroupBook) => book.currentGroupNames.length === 0);
    return filtered;
  }

  private effectiveInputBudget(preset: AiTaskPresetConfig): AutoGroupInputBudget {
    const configured: number = preset.runtimeOptions.maxInputChars;
    const configuredLimit: number = configured > 0
      ? configured : GenerateBookshelfAutoGroupPlanUseCase.DEFAULT_MAX_INPUT_CHARS;
    let outputReserve: number;
    const presetMaxTokens: number | null = preset.params.maxOutputTokens;
    if (presetMaxTokens !== null && presetMaxTokens > 0) {
      outputReserve = presetMaxTokens;
    } else if (preset.model.maxOutputTokens > 0) {
      outputReserve = Math.min(preset.model.maxOutputTokens,
        GenerateBookshelfAutoGroupPlanUseCase.DEFAULT_OUTPUT_RESERVE);
    } else {
      outputReserve = GenerateBookshelfAutoGroupPlanUseCase.DEFAULT_OUTPUT_RESERVE;
    }
    const contextTokenLimit: number = preset.model.contextWindow > 0
      ? preset.model.contextWindow - outputReserve : 2147483647;
    if (contextTokenLimit < GenerateBookshelfAutoGroupPlanUseCase.MIN_INPUT_CHARS) {
      throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.CapacityTooSmall);
    }
    return new AutoGroupInputBudget(configuredLimit, contextTokenLimit);
  }

  private autoGroupParams(preset: AiTaskPresetConfig,
    options: BookshelfAutoGroupOptions): AiGenerationParams {
    const temperature: number | null = options.enableDeepThinking
      ? null : GenerateBookshelfAutoGroupPlanUseCase.AUTO_GROUP_TEMPERATURE;
    const reasoningLevel: string = options.enableDeepThinking
      ? AiReasoningLevel.HIGH : AiReasoningLevel.OFF;
    return preset.params.withTemperature(temperature).withReasoningLevel(reasoningLevel);
  }

  private createBatches(source: BookshelfAutoGroupSource, inputBudget: AutoGroupInputBudget,
    systemPrompt: string, promptBuilder: (books: AutoGroupPromptBook[]) => string):
    AutoGroupPromptBook[][] {
    const promptBooks: AutoGroupPromptBook[] = [];
    for (let index = 0; index < source.books.length; index++) {
      promptBooks.push(new AutoGroupPromptBook('b' + (index + 1), source.books[index]));
    }
    const batches: AutoGroupPromptBook[][] = [];
    let current: AutoGroupPromptBook[] = [];
    for (const book of promptBooks) {
      const candidate: AutoGroupPromptBook[] = current.concat([book]);
      const fits: boolean = candidate.length <= GenerateBookshelfAutoGroupPlanUseCase.MAX_BOOKS_PER_BATCH
        && inputBudget.fits(systemPrompt, promptBuilder(candidate));
      if (fits) {
        current = candidate;
      } else {
        if (current.length > 0) {
          batches.push(current);
        }
        if (!inputBudget.fits(systemPrompt, promptBuilder([book]))) {
          throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.CapacityTooSmall);
        }
        current = [book];
      }
    }
    if (current.length > 0) {
      batches.push(current);
    }
    return batches;
  }

  private batchInputBudget(inputBudget: AutoGroupInputBudget): AutoGroupInputBudget {
    const maxChars: number = Math.max(
      inputBudget.maxChars - GenerateBookshelfAutoGroupPlanUseCase.SHARED_GROUP_NAMES_RESERVE_CHARS,
      Math.min(GenerateBookshelfAutoGroupPlanUseCase.MIN_INPUT_CHARS, inputBudget.maxChars));
    const maxUtf8Bytes: number = Math.max(
      inputBudget.maxUtf8Bytes - GenerateBookshelfAutoGroupPlanUseCase.SHARED_GROUP_NAMES_RESERVE_UTF8_BYTES,
      Math.min(GenerateBookshelfAutoGroupPlanUseCase.MIN_INPUT_CHARS, inputBudget.maxUtf8Bytes));
    return new AutoGroupInputBudget(maxChars, maxUtf8Bytes);
  }

  private fitSharedGroupNames(candidates: string[], inputBudget: AutoGroupInputBudget,
    systemPrompt: string, promptBuilder: (names: string[]) => string): string[] {
    const included: string[] = [];
    for (const name of candidates) {
      const candidate: string[] = included.concat([name]);
      if (inputBudget.fits(systemPrompt, promptBuilder(candidate))) {
        included.push(name);
      }
    }
    return included;
  }

  private buildGeneratePrompt(source: BookshelfAutoGroupSource, books: AutoGroupPromptBook[],
    groupingInstruction: string, proposedGroupNames: string[],
    options: BookshelfAutoGroupOptions, promptText: BookshelfAutoGroupPromptText): string {
    let out: string = promptText.generateTask + '\n';
    out += promptText.existingGroups + ': ';
    const joined: string = source.existingGroupNames.join(', ');
    out += joined.trim().length === 0 ? promptText.noExistingGroups : joined;
    const trimmedInstruction: string = groupingInstruction.trim();
    if (trimmedInstruction.length > 0) {
      out += '\n' + promptText.userRequirements + ':\n' + trimmedInstruction;
    }
    out += GenerateBookshelfAutoGroupPlanUseCase.appendSharedGroupNames(proposedGroupNames,
      promptText);
    out += GenerateBookshelfAutoGroupPlanUseCase.appendReasonRequirement(promptText);
    out += '\n';
    out += promptText.outputSchemaLabel + ':\n';
    out += promptText.outputSchema;
    out += '\n';
    out += promptText.books + ':\n';
    out += JSON.stringify(GenerateBookshelfAutoGroupPlanUseCase.toPromptMaps(books,
      options.includeBookIntro));
    return out;
  }

  private buildRevisePrompt(source: BookshelfAutoGroupSource,
    currentPlan: BookshelfAutoGroupPlan, books: AutoGroupPromptBook[], instruction: string,
    proposedGroupNames: string[], options: BookshelfAutoGroupOptions,
    promptText: BookshelfAutoGroupPromptText): string {
    let out: string = promptText.reviseTask + '\n';
    out += promptText.userRequirements + ': ' + instruction.trim() + '\n';
    out += promptText.existingGroups + ': ';
    const joined: string = source.existingGroupNames.join(', ');
    out += joined.trim().length === 0 ? promptText.noExistingGroups : joined;
    out += GenerateBookshelfAutoGroupPlanUseCase.appendSharedGroupNames(proposedGroupNames,
      promptText);
    out += GenerateBookshelfAutoGroupPlanUseCase.appendReasonRequirement(promptText);
    out += '\n';
    out += promptText.currentPlan + ':\n';
    out += GenerateBookshelfAutoGroupPlanUseCase.toPromptJson(currentPlan, books);
    out += '\n';
    out += promptText.books + ':\n';
    out += JSON.stringify(GenerateBookshelfAutoGroupPlanUseCase.toPromptMaps(books,
      options.includeBookIntro));
    out += '\n';
    out += promptText.outputSchemaLabel + ':\n';
    out += promptText.outputSchema;
    return out;
  }

  private static appendSharedGroupNames(names: string[],
    promptText: BookshelfAutoGroupPromptText): string {
    if (names.length === 0) {
      return '';
    }
    return '\n' + promptText.previouslyProposedGroups + ': ' + JSON.stringify(names) + '\n'
      + promptText.reuseGroupNamesRule;
  }

  private static appendReasonRequirement(promptText: BookshelfAutoGroupPromptText): string {
    return '\n' + promptText.reasonRule;
  }

  /** 上游 BookshelfAutoGroupPlan.toPromptJson(books: List<PromptBook>): String */
  private static toPromptJson(plan: BookshelfAutoGroupPlan,
    books: AutoGroupPromptBook[]): string {
    const idsByUrl: Map<string, string> = new Map<string, string>();
    for (const promptBook of books) {
      idsByUrl.set(promptBook.book.bookUrl, promptBook.id);
    }
    const groupDtos: AutoGroupPromptGroupDto[] = [];
    for (const group of plan.groups) {
      const promptBooks: AutoGroupPromptBookRefDto[] = [];
      for (const book of group.books) {
        const id: string | undefined = idsByUrl.get(book.bookUrl);
        if (id !== undefined) {
          const ref: AutoGroupPromptBookRefDto = { id: id, reason: book.reason };
          promptBooks.push(ref);
        }
      }
      if (promptBooks.length > 0) {
        const groupDto: AutoGroupPromptGroupDto = {
          name: group.name,
          description: group.description,
          books: promptBooks,
        };
        groupDtos.push(groupDto);
      }
    }
    const ignoredDtos: AutoGroupPromptBookRefDto[] = [];
    for (const book of plan.ignoredBooks) {
      const id: string | undefined = idsByUrl.get(book.bookUrl);
      if (id !== undefined) {
        const ref: AutoGroupPromptBookRefDto = { id: id, reason: book.reason };
        ignoredDtos.push(ref);
      }
    }
    const planDto: AutoGroupPromptPlanDto = { groups: groupDtos, ignoredBooks: ignoredDtos };
    return JSON.stringify(planDto);
  }

  private static toPromptMaps(books: AutoGroupPromptBook[],
    includeBookIntro: boolean): AutoGroupPromptBookDto[] {
    const result: AutoGroupPromptBookDto[] = [];
    for (const promptBook of books) {
      result.push(GenerateBookshelfAutoGroupPlanUseCase.toPromptMap(promptBook, includeBookIntro));
    }
    return result;
  }

  /** 上游 PromptBook.toPromptMap(includeBookIntro: Boolean): Map<String, Any> */
  private static toPromptMap(promptBook: AutoGroupPromptBook,
    includeBookIntro: boolean): AutoGroupPromptBookDto {
    const book: BookshelfAutoGroupBook = promptBook.book;
    const dto: AutoGroupPromptBookDto = { id: promptBook.id, name: book.name };
    if (book.author.trim().length > 0) {
      dto.author = book.author;
    }
    if (book.kind.trim().length > 0) {
      dto.kind = book.kind;
    }
    if (includeBookIntro && book.intro.trim().length > 0) {
      dto.intro = book.intro;
    }
    if (book.currentGroupNames.length > 0) {
      dto.currentGroups = book.currentGroupNames;
    }
    return dto;
  }

  private mergePlans(plans: BookshelfAutoGroupPlan[],
    source: BookshelfAutoGroupSource): BookshelfAutoGroupPlan {
    const existingNames: Set<string> = new Set<string>(source.existingGroupNames);
    const assignedUrls: Set<string> = new Set<string>();
    const groupsByName: Map<string, BookshelfAutoGroupPlanGroup> =
      new Map<string, BookshelfAutoGroupPlanGroup>();
    for (const plan of plans) {
      for (const group of plan.groups) {
        const books: BookshelfAutoGroupPlanBook[] = [];
        for (const book of group.books) {
          if (!assignedUrls.has(book.bookUrl)) {
            assignedUrls.add(book.bookUrl);
            books.push(book);
          }
        }
        if (books.length === 0) {
          continue;
        }
        const existing: BookshelfAutoGroupPlanGroup | undefined = groupsByName.get(group.name);
        if (existing === undefined) {
          groupsByName.set(group.name, GenerateBookshelfAutoGroupPlanUseCase.copyGroup(group,
            group.name, group.description, existingNames.has(group.name), books));
        } else {
          const mergedBooks: BookshelfAutoGroupPlanBook[] = existing.books.concat(books);
          groupsByName.set(group.name, GenerateBookshelfAutoGroupPlanUseCase.copyGroup(existing,
            existing.name, existing.description, existing.reuseExisting, mergedBooks));
        }
      }
    }
    const ignoredUrls: Set<string> = new Set<string>();
    const ignored: BookshelfAutoGroupIgnoredBook[] = [];
    for (const plan of plans) {
      for (const book of plan.ignoredBooks) {
        if (assignedUrls.has(book.bookUrl) || ignoredUrls.has(book.bookUrl)) {
          continue;
        }
        ignoredUrls.add(book.bookUrl);
        ignored.push(book);
      }
    }
    for (const book of source.books) {
      if (assignedUrls.has(book.bookUrl) || ignoredUrls.has(book.bookUrl)) {
        continue;
      }
      ignoredUrls.add(book.bookUrl);
      const ignoredBook: BookshelfAutoGroupIgnoredBook = new BookshelfAutoGroupIgnoredBook();
      ignoredBook.bookUrl = book.bookUrl;
      ignoredBook.name = book.name;
      ignoredBook.author = book.author;
      ignoredBook.reason = '';
      ignored.push(ignoredBook);
    }
    const result: BookshelfAutoGroupPlan = new BookshelfAutoGroupPlan();
    result.groups = Array.from(groupsByName.values());
    result.ignoredBooks = ignored;
    return result;
  }

  private static copyGroup(group: BookshelfAutoGroupPlanGroup, name: string, description: string,
    reuseExisting: boolean, books: BookshelfAutoGroupPlanBook[]): BookshelfAutoGroupPlanGroup {
    const copied: BookshelfAutoGroupPlanGroup = new BookshelfAutoGroupPlanGroup();
    copied.key = group.key;
    copied.name = name;
    copied.description = description;
    copied.reuseExisting = reuseExisting;
    copied.books = books;
    return copied;
  }

  private static emptyPlan(): BookshelfAutoGroupPlan {
    const plan: BookshelfAutoGroupPlan = new BookshelfAutoGroupPlan();
    plan.groups = [];
    plan.ignoredBooks = [];
    return plan;
  }

  /** 对齐 Java String.getBytes(UTF_8).length：代理对 4 字节，孤立代理项按替换字符 1 字节。 */
  private static utf8ByteLength(text: string): number {
    let bytes: number = 0;
    let i: number = 0;
    while (i < text.length) {
      const code: number = text.charCodeAt(i);
      if (code < 0x80) {
        bytes += 1;
        i += 1;
      } else if (code < 0x800) {
        bytes += 2;
        i += 1;
      } else if (code >= 0xD800 && code <= 0xDBFF) {
        if (i + 1 < text.length) {
          const next: number = text.charCodeAt(i + 1);
          if (next >= 0xDC00 && next <= 0xDFFF) {
            bytes += 4;
            i += 2;
            continue;
          }
        }
        bytes += 1;
        i += 1;
      } else if (code >= 0xDC00 && code <= 0xDFFF) {
        bytes += 1;
        i += 1;
      } else {
        bytes += 3;
        i += 1;
      }
    }
    return bytes;
  }
}
