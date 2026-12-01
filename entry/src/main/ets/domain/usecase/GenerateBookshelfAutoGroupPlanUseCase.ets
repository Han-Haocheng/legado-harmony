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
import { BookshelfAutoGroupGateway } from '../gateway/BookshelfAutoGroupGateway';
import { BookshelfAutoGroupPromptGateway } from '../gateway/BookshelfAutoGroupPromptGateway';
import { AiTextGateway } from '../gateway/AiTextGateway';
import { AiProfileGateway } from './GenerateChapterSummaryUseCase';
import { BookshelfAutoGroupPlanParser } from './BookshelfAutoGroupPlanParser';

/**
 * 上游 domain/usecase/GenerateBookshelfAutoGroupPlanUseCase.kt（487 行）的 1:1 落地。
 *
 * 「AI 书架自动分组」：书单 + 现有分组 → 按输入预算切批 → 逐批拼提示词调模型 →
 * 解析成 Plan → 合并各批结果（同组名合并、一本书只进一个组、未覆盖的书进 ignored）→ 返回整份计划。
 *
 * 预算模型（重点，别简化）：
 *  - InputBudget 同时约束字符数与 UTF-8 字节数（fits 两个都要过）；
 *  - 切批前先扣掉共享组名预留（640 字符 / 640 字节），再以 MIN_INPUT_CHARS=512 兜底；
 *  - 单本书都放不进 → CapacityTooSmall；上下文窗口扣掉输出预留后小于 512 → 同样 CapacityTooSmall。
 *
 * TODO(接入)：
 *  1. 上游 preset.runtimeOptions.maxInputChars 产品 AiTaskPresetConfig 没有 runtimeOptions
 *     → AutoGroupRuntimePort（maxInputChars()），缺省走 DEFAULT_MAX_INPUT_CHARS；
 *  2. GSON.toJson → 手写 JSON（Map 直接 stringify 会变 {}，见 RefineSpeechWithAi 的同款坑）；
 *  3. copy(...) / 位置构造 → 私有 make 助手（规范模型只有字段+默认值）；
 *  4. Flow→回调（onProgress）、suspend→async。
 */
export class PromptBook {
  id: string;
  book: BookshelfAutoGroupBook;

  constructor(id: string, book: BookshelfAutoGroupBook) {
    this.id = id;
    this.book = book;
  }
}

/** 上游 private data class InputBudget。 */
export class InputBudget {
  readonly maxChars: number;
  readonly maxUtf8Bytes: number;

  constructor(maxChars: number, maxUtf8Bytes: number) {
    this.maxChars = maxChars;
    this.maxUtf8Bytes = maxUtf8Bytes;
  }

  get effectiveCharLimit(): number {
    return Math.min(this.maxChars, this.maxUtf8Bytes);
  }

  fits(systemPrompt: string, userPrompt: string): boolean {
    const charCount: number = systemPrompt.length + userPrompt.length;
    if (charCount > this.maxChars) {
      return false;
    }
    const utf8Bytes: number = GenerateBookshelfAutoGroupPlanUseCase.utf8Length(systemPrompt)
      + GenerateBookshelfAutoGroupPlanUseCase.utf8Length(userPrompt);
    return utf8Bytes <= this.maxUtf8Bytes;
  }
}

/** 上游 preset.runtimeOptions.maxInputChars（产品无 runtimeOptions，见 TODO 1）。 */
export interface AutoGroupRuntimePort {
  maxInputChars(): number;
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
  private readonly runtime: AutoGroupRuntimePort;
  private readonly parser: BookshelfAutoGroupPlanParser = new BookshelfAutoGroupPlanParser();

  constructor(gateway: BookshelfAutoGroupGateway, promptGateway: BookshelfAutoGroupPromptGateway,
    aiProfileGateway: AiProfileGateway, aiTextGateway: AiTextGateway, runtime: AutoGroupRuntimePort) {
    this.gateway = gateway;
    this.promptGateway = promptGateway;
    this.aiProfileGateway = aiProfileGateway;
    this.aiTextGateway = aiTextGateway;
    this.runtime = runtime;
  }

  async loadSource(): Promise<BookshelfAutoGroupSource> {
    return this.gateway.loadSource();
  }

  async preflight(source: BookshelfAutoGroupSource, groupingInstruction: string = '',
    options: BookshelfAutoGroupOptions = new BookshelfAutoGroupOptions()): Promise<BookshelfAutoGroupPreflight> {
    this.validateSource(source);
    const analysisSource: BookshelfAutoGroupSource =
      GenerateBookshelfAutoGroupPlanUseCase.forAnalysis(source, options);
    if (analysisSource.books.length === 0) {
      const empty: BookshelfAutoGroupPreflight = new BookshelfAutoGroupPreflight();
      empty.analyzedBookCount = 0;
      empty.effectiveInputCharLimit = 0;
      empty.estimatedRequestCount = 0;
      return empty;
    }
    const promptText: BookshelfAutoGroupPromptText = await this.promptGateway.getPromptText();
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    const systemPrompt: string = this.resolveSystemPrompt(preset, promptText);
    const inputBudget: InputBudget = this.effectiveInputBudget(preset);
    const batches: PromptBook[][] = this.createBatches(analysisSource,
      this.batchInputBudget(inputBudget), systemPrompt,
      (books: PromptBook[]): string => this.buildGeneratePrompt(analysisSource, books, groupingInstruction,
        [], options, promptText));
    const preflight: BookshelfAutoGroupPreflight = new BookshelfAutoGroupPreflight();
    preflight.analyzedBookCount = analysisSource.books.length;
    preflight.effectiveInputCharLimit = inputBudget.effectiveCharLimit;
    preflight.estimatedRequestCount = batches.length;
    return preflight;
  }

  async generate(source: BookshelfAutoGroupSource, groupingInstruction: string,
    options: BookshelfAutoGroupOptions = new BookshelfAutoGroupOptions(),
    onProgress: (progress: BookshelfAutoGroupProgress) => void): Promise<BookshelfAutoGroupPlan> {
    this.validateSource(source);
    const analysisSource: BookshelfAutoGroupSource =
      GenerateBookshelfAutoGroupPlanUseCase.forAnalysis(source, options);
    if (analysisSource.books.length === 0) {
      return GenerateBookshelfAutoGroupPlanUseCase.makePlan([], []);
    }
    const promptText: BookshelfAutoGroupPromptText = await this.promptGateway.getPromptText();
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    const systemPrompt: string = this.resolveSystemPrompt(preset, promptText);
    const inputBudget: InputBudget = this.effectiveInputBudget(preset);
    const batches: PromptBook[][] = this.createBatches(analysisSource,
      this.batchInputBudget(inputBudget), systemPrompt,
      (books: PromptBook[]): string => this.buildGeneratePrompt(analysisSource, books, groupingInstruction,
        [], options, promptText));
    const plans: BookshelfAutoGroupPlan[] = [];
    const proposedGroupNames: Set<string> = new Set<string>();
    for (let index: number = 0; index < batches.length; index++) {
      const batch: PromptBook[] = batches[index];
      const progress: BookshelfAutoGroupProgress = new BookshelfAutoGroupProgress();
      progress.currentBatch = index + 1;
      progress.totalBatches = batches.length;
      onProgress(progress);
      const sharedGroupNames: string[] = this.fitSharedGroupNames(Array.from(proposedGroupNames), inputBudget,
        systemPrompt, (names: string[]): string => this.buildGeneratePrompt(analysisSource, batch,
          groupingInstruction, names, options, promptText));
      const plan: BookshelfAutoGroupPlan = await this.generateBatch(preset, systemPrompt,
        this.buildGeneratePrompt(analysisSource, batch, groupingInstruction, sharedGroupNames, options,
          promptText), batch,
        GenerateBookshelfAutoGroupPlanUseCase.namesToSet(analysisSource.existingGroupNames), options);
      plans.push(plan);
      for (const group of plan.groups) {
        proposedGroupNames.add(group.name);
      }
    }
    return this.mergePlans(plans, analysisSource);
  }

  async revise(source: BookshelfAutoGroupSource, currentPlan: BookshelfAutoGroupPlan, instruction: string,
    options: BookshelfAutoGroupOptions = new BookshelfAutoGroupOptions(),
    onProgress: (progress: BookshelfAutoGroupProgress) => void): Promise<BookshelfAutoGroupPlan> {
    if (instruction.trim().length === 0) {
      throw new Error('Revision instruction is required');
    }
    this.validateSource(source);
    const analysisSource: BookshelfAutoGroupSource =
      GenerateBookshelfAutoGroupPlanUseCase.forAnalysis(source, options);
    if (analysisSource.books.length === 0) {
      return GenerateBookshelfAutoGroupPlanUseCase.makePlan([], []);
    }
    const promptText: BookshelfAutoGroupPromptText = await this.promptGateway.getPromptText();
    const preset: AiTaskPresetConfig = await this.resolvePreset();
    const systemPrompt: string = this.resolveSystemPrompt(preset, promptText);
    const inputBudget: InputBudget = this.effectiveInputBudget(preset);
    const batches: PromptBook[][] = this.createBatches(analysisSource,
      this.batchInputBudget(inputBudget), systemPrompt,
      (books: PromptBook[]): string => this.buildRevisePrompt(analysisSource, currentPlan, books, instruction,
        [], options, promptText));
    const plans: BookshelfAutoGroupPlan[] = [];
    const proposedGroupNames: Set<string> = new Set<string>();
    for (const group of currentPlan.groups) {
      proposedGroupNames.add(group.name);
    }
    for (let index: number = 0; index < batches.length; index++) {
      const batch: PromptBook[] = batches[index];
      const progress: BookshelfAutoGroupProgress = new BookshelfAutoGroupProgress();
      progress.currentBatch = index + 1;
      progress.totalBatches = batches.length;
      onProgress(progress);
      const sharedGroupNames: string[] = this.fitSharedGroupNames(Array.from(proposedGroupNames), inputBudget,
        systemPrompt, (names: string[]): string => this.buildRevisePrompt(analysisSource, currentPlan, batch,
          instruction, names, options, promptText));
      const plan: BookshelfAutoGroupPlan = await this.generateBatch(preset, systemPrompt,
        this.buildRevisePrompt(analysisSource, currentPlan, batch, instruction, sharedGroupNames, options,
          promptText), batch,
        GenerateBookshelfAutoGroupPlanUseCase.namesToSet(analysisSource.existingGroupNames), options);
      plans.push(plan);
      for (const group of plan.groups) {
        proposedGroupNames.add(group.name);
      }
    }
    return this.mergePlans(plans, analysisSource);
  }

  private async generateBatch(preset: AiTaskPresetConfig, systemPrompt: string, prompt: string,
    books: PromptBook[], existingGroupNames: Set<string>,
    options: BookshelfAutoGroupOptions): Promise<BookshelfAutoGroupPlan> {
    const messages: AiMessage[] = [
      new AiMessage(AiMessageRole.SYSTEM, systemPrompt),
      new AiMessage(AiMessageRole.USER, prompt),
    ];
    const request: AiGenerateRequest = new AiGenerateRequest(preset.model, messages,
      this.autoGroupParams(preset, options), [], null, null, null);
    const response: string = (await this.aiTextGateway.generate(request)).text;
    const booksByPromptId: Map<string, BookshelfAutoGroupBook> = new Map<string, BookshelfAutoGroupBook>();
    for (const book of books) {
      booksByPromptId.set(book.id, book.book);
    }
    return this.parser.parse(response, booksByPromptId, existingGroupNames);
  }

  private async resolvePreset(): Promise<AiTaskPresetConfig> {
    const candidates: string[] = [AiTaskType.BOOKSHELF_AUTO_GROUP, AiTaskType.CHAT, AiTaskType.TEXT_FACTORY,
      AiTaskType.SUMMARIZE_BOOK, AiTaskType.SUMMARIZE_CHAPTER];
    for (const taskType of candidates) {
      const preset: AiTaskPresetConfig | null = await this.aiProfileGateway.getTaskPreset(taskType);
      if (preset !== null) {
        return preset;
      }
    }
    throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.MissingModel, '');
  }

  private resolveSystemPrompt(preset: AiTaskPresetConfig,
    promptText: BookshelfAutoGroupPromptText): string {
    let taskPrompt: string = promptText.defaultSystemPrompt;
    if (preset.taskType === AiTaskType.BOOKSHELF_AUTO_GROUP && preset.promptTemplate.trim().length > 0) {
      taskPrompt = preset.promptTemplate;
    }
    return taskPrompt + '\n\n' + promptText.mandatoryRules;
  }

  private validateSource(source: BookshelfAutoGroupSource): void {
    if (source.books.length === 0) {
      throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.EmptyBookshelf, '');
    }
  }

  private static forAnalysis(source: BookshelfAutoGroupSource,
    options: BookshelfAutoGroupOptions): BookshelfAutoGroupSource {
    if (!options.incrementalOnly) {
      return source;
    }
    // 保留现有组名供复用，同时把「已归组」的书从 AI 输入里剔掉。
    const filtered: BookshelfAutoGroupBook[] = [];
    for (const book of source.books) {
      if (book.currentGroupNames.length === 0) {
        filtered.push(book);
      }
    }
    const analysisSource: BookshelfAutoGroupSource = new BookshelfAutoGroupSource();
    analysisSource.books = filtered;
    analysisSource.existingGroupNames = source.existingGroupNames;
    return analysisSource;
  }

  private effectiveInputBudget(preset: AiTaskPresetConfig): InputBudget {
    const configured: number = this.runtime.maxInputChars();
    const configuredLimit: number = configured > 0 ? configured
      : GenerateBookshelfAutoGroupPlanUseCase.DEFAULT_MAX_INPUT_CHARS;
    let outputReserve: number = GenerateBookshelfAutoGroupPlanUseCase.DEFAULT_OUTPUT_RESERVE;
    if (preset.params.maxOutputTokens !== null && preset.params.maxOutputTokens > 0) {
      outputReserve = preset.params.maxOutputTokens;
    } else if (preset.model.maxOutputTokens > 0) {
      outputReserve = Math.min(preset.model.maxOutputTokens,
        GenerateBookshelfAutoGroupPlanUseCase.DEFAULT_OUTPUT_RESERVE);
    }
    let contextTokenLimit: number = Number.MAX_SAFE_INTEGER;
    if (preset.model.contextWindow > 0) {
      contextTokenLimit = preset.model.contextWindow - outputReserve;
    }
    if (contextTokenLimit < GenerateBookshelfAutoGroupPlanUseCase.MIN_INPUT_CHARS) {
      throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.CapacityTooSmall, '');
    }
    // 上游：maxChars = 配置上限；maxUtf8Bytes = 上下文窗口剩余（字节级保守上界）
    return new InputBudget(configuredLimit, contextTokenLimit);
  }

  private autoGroupParams(preset: AiTaskPresetConfig,
    options: BookshelfAutoGroupOptions): AiGenerationParams {
    const level: string = options.enableDeepThinking ? AiReasoningLevel.HIGH : AiReasoningLevel.OFF;
    const params: AiGenerationParams = preset.params.withReasoningLevel(level);
    // 上游：temperature = AUTO_GROUP_TEMPERATURE.takeUnless { enableDeepThinking } → 深思考时置 null
    return options.enableDeepThinking ? params.withTemperature(null)
      : params.withTemperature(GenerateBookshelfAutoGroupPlanUseCase.AUTO_GROUP_TEMPERATURE);
  }

  private createBatches(source: BookshelfAutoGroupSource, inputBudget: InputBudget, systemPrompt: string,
    promptBuilder: (books: PromptBook[]) => string): PromptBook[][] {
    const promptBooks: PromptBook[] = [];
    for (let index: number = 0; index < source.books.length; index++) {
      promptBooks.push(new PromptBook('b' + (index + 1), source.books[index]));
    }
    const batches: PromptBook[][] = [];
    let current: PromptBook[] = [];
    for (const book of promptBooks) {
      const candidate: PromptBook[] = current.slice();
      candidate.push(book);
      const fits: boolean = candidate.length <= GenerateBookshelfAutoGroupPlanUseCase.MAX_BOOKS_PER_BATCH
        && inputBudget.fits(systemPrompt, promptBuilder(candidate));
      if (fits) {
        current = candidate;
      } else {
        if (current.length > 0) {
          batches.push(current);
        }
        const alone: PromptBook[] = [book];
        if (!inputBudget.fits(systemPrompt, promptBuilder(alone))) {
          throw new BookshelfAutoGroupException(BookshelfAutoGroupErrorReason.CapacityTooSmall, '');
        }
        current = alone;
      }
    }
    if (current.length > 0) {
      batches.push(current);
    }
    return batches;
  }

  private batchInputBudget(inputBudget: InputBudget): InputBudget {
    const maxChars: number = Math.max(
      inputBudget.maxChars - GenerateBookshelfAutoGroupPlanUseCase.SHARED_GROUP_NAMES_RESERVE_CHARS,
      Math.min(GenerateBookshelfAutoGroupPlanUseCase.MIN_INPUT_CHARS, inputBudget.maxChars));
    const maxUtf8Bytes: number = Math.max(
      inputBudget.maxUtf8Bytes - GenerateBookshelfAutoGroupPlanUseCase.SHARED_GROUP_NAMES_RESERVE_UTF8_BYTES,
      Math.min(GenerateBookshelfAutoGroupPlanUseCase.MIN_INPUT_CHARS, inputBudget.maxUtf8Bytes));
    return new InputBudget(maxChars, maxUtf8Bytes);
  }

  private fitSharedGroupNames(candidates: string[], inputBudget: InputBudget, systemPrompt: string,
    promptBuilder: (names: string[]) => string): string[] {
    const included: string[] = [];
    for (const name of candidates) {
      const candidate: string[] = included.slice();
      candidate.push(name);
      if (inputBudget.fits(systemPrompt, promptBuilder(candidate))) {
        included.push(name);
      }
    }
    return included;
  }

  private buildGeneratePrompt(source: BookshelfAutoGroupSource, books: PromptBook[],
    groupingInstruction: string, proposedGroupNames: string[], options: BookshelfAutoGroupOptions,
    promptText: BookshelfAutoGroupPromptText): string {
    let prompt: string = promptText.generateTask + '\n' + promptText.existingGroups + ': ';
    prompt += source.existingGroupNames.length === 0 ? promptText.noExistingGroups
      : source.existingGroupNames.join(', ');
    const instruction: string = groupingInstruction.trim();
    if (instruction.length > 0) {
      prompt += '\n' + promptText.userRequirements + ':\n' + instruction;
    }
    prompt += GenerateBookshelfAutoGroupPlanUseCase.sharedGroupNamesText(proposedGroupNames, promptText);
    prompt += '\n' + promptText.reasonRule;
    prompt += '\n' + promptText.outputSchemaLabel + ':\n' + promptText.outputSchema;
    prompt += '\n' + promptText.books + ':\n'
      + GenerateBookshelfAutoGroupPlanUseCase.booksJson(books, options.includeBookIntro);
    return prompt;
  }

  private buildRevisePrompt(source: BookshelfAutoGroupSource, currentPlan: BookshelfAutoGroupPlan,
    books: PromptBook[], instruction: string, proposedGroupNames: string[],
    options: BookshelfAutoGroupOptions, promptText: BookshelfAutoGroupPromptText): string {
    let prompt: string = promptText.reviseTask + '\n' + promptText.userRequirements + ': '
      + instruction.trim();
    prompt += '\n' + promptText.existingGroups + ': ';
    prompt += source.existingGroupNames.length === 0 ? promptText.noExistingGroups
      : source.existingGroupNames.join(', ');
    prompt += GenerateBookshelfAutoGroupPlanUseCase.sharedGroupNamesText(proposedGroupNames, promptText);
    prompt += '\n' + promptText.reasonRule;
    prompt += '\n' + promptText.currentPlan + ':\n'
      + GenerateBookshelfAutoGroupPlanUseCase.planJson(currentPlan, books);
    prompt += '\n' + promptText.books + ':\n'
      + GenerateBookshelfAutoGroupPlanUseCase.booksJson(books, options.includeBookIntro);
    prompt += '\n' + promptText.outputSchemaLabel + ':\n' + promptText.outputSchema;
    return prompt;
  }

  /** 上游 StringBuilder.appendSharedGroupNames（空则整段不加）。 */
  private static sharedGroupNamesText(names: string[], promptText: BookshelfAutoGroupPromptText): string {
    if (names.length === 0) {
      return '';
    }
    const quoted: string[] = [];
    for (const name of names) {
      quoted.push(JSON.stringify(name));
    }
    return '\n' + promptText.previouslyProposedGroups + ': [' + quoted.join(',') + ']\n'
      + promptText.reuseGroupNamesRule;
  }

  private mergePlans(plans: BookshelfAutoGroupPlan[], source: BookshelfAutoGroupSource): BookshelfAutoGroupPlan {
    const existingNames: Set<string> = GenerateBookshelfAutoGroupPlanUseCase.namesToSet(source.existingGroupNames);
    const assignedUrls: Set<string> = new Set<string>();
    const order: string[] = [];
    const groupsByName: Map<string, BookshelfAutoGroupPlanGroup> = new Map<string, BookshelfAutoGroupPlanGroup>();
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
          groupsByName.set(group.name, GenerateBookshelfAutoGroupPlanUseCase.makeGroup(group.key, group.name,
            group.description, existingNames.has(group.name), books));
          order.push(group.name);
        } else {
          const merged: BookshelfAutoGroupPlanBook[] = existing.books.slice();
          for (const book of books) {
            merged.push(book);
          }
          groupsByName.set(group.name, GenerateBookshelfAutoGroupPlanUseCase.makeGroup(existing.key,
            existing.name, existing.description, existing.reuseExisting, merged));
        }
      }
    }
    const ignoredUrls: Set<string> = new Set<string>();
    const ignored: BookshelfAutoGroupIgnoredBook[] = [];
    for (const plan of plans) {
      for (const book of plan.ignoredBooks) {
        if (!assignedUrls.has(book.bookUrl) && !ignoredUrls.has(book.bookUrl)) {
          ignoredUrls.add(book.bookUrl);
          ignored.push(book);
        }
      }
    }
    for (const book of source.books) {
      if (!assignedUrls.has(book.bookUrl) && !ignoredUrls.has(book.bookUrl)) {
        ignoredUrls.add(book.bookUrl);
        ignored.push(GenerateBookshelfAutoGroupPlanUseCase.makeIgnoredBook(book.bookUrl, book.name,
          book.author, ''));
      }
    }
    const mergedGroups: BookshelfAutoGroupPlanGroup[] = [];
    for (const name of order) {
      const group: BookshelfAutoGroupPlanGroup | undefined = groupsByName.get(name);
      if (group !== undefined) {
        mergedGroups.push(group);
      }
    }
    return GenerateBookshelfAutoGroupPlanUseCase.makePlan(mergedGroups, ignored);
  }

  // ---- 私有构造助手（规范模型只有字段+默认值） ----

  private static makePlan(groups: BookshelfAutoGroupPlanGroup[],
    ignoredBooks: BookshelfAutoGroupIgnoredBook[]): BookshelfAutoGroupPlan {
    const plan: BookshelfAutoGroupPlan = new BookshelfAutoGroupPlan();
    plan.groups = groups;
    plan.ignoredBooks = ignoredBooks;
    return plan;
  }

  private static makeGroup(key: string, name: string, description: string, reuseExisting: boolean,
    books: BookshelfAutoGroupPlanBook[]): BookshelfAutoGroupPlanGroup {
    const group: BookshelfAutoGroupPlanGroup = new BookshelfAutoGroupPlanGroup();
    group.key = key;
    group.name = name;
    group.description = description;
    group.reuseExisting = reuseExisting;
    group.books = books;
    return group;
  }

  private static makeIgnoredBook(bookUrl: string, name: string, author: string,
    reason: string): BookshelfAutoGroupIgnoredBook {
    const book: BookshelfAutoGroupIgnoredBook = new BookshelfAutoGroupIgnoredBook();
    book.bookUrl = bookUrl;
    book.name = name;
    book.author = author;
    book.reason = reason;
    return book;
  }

  private static namesToSet(names: string[]): Set<string> {
    const set: Set<string> = new Set<string>();
    for (const name of names) {
      set.add(name);
    }
    return set;
  }

  /** 上游 PromptBook.toPromptMap(includeBookIntro) → 手写 JSON（见 TODO 2）。 */
  private static booksJson(books: PromptBook[], includeBookIntro: boolean): string {
    const items: string[] = [];
    for (const promptBook of books) {
      const book: BookshelfAutoGroupBook = promptBook.book;
      let item: string = '{"id":' + JSON.stringify(promptBook.id)
        + ',"name":' + JSON.stringify(book.name);
      if (book.author.trim().length > 0) {
        item += ',"author":' + JSON.stringify(book.author);
      }
      if (book.kind.trim().length > 0) {
        item += ',"kind":' + JSON.stringify(book.kind);
      }
      if (includeBookIntro && book.intro.trim().length > 0) {
        item += ',"intro":' + JSON.stringify(book.intro);
      }
      if (book.currentGroupNames.length > 0) {
        const names: string[] = [];
        for (const name of book.currentGroupNames) {
          names.push(JSON.stringify(name));
        }
        item += ',"currentGroups":[' + names.join(',') + ']';
      }
      items.push(item + '}');
    }
    return '[' + items.join(',') + ']';
  }

  /** 上游 BookshelfAutoGroupPlan.toPromptJson(books)：只保留本批书，未知书丢弃。 */
  private static planJson(plan: BookshelfAutoGroupPlan, books: PromptBook[]): string {
    const idsByUrl: Map<string, string> = new Map<string, string>();
    for (const promptBook of books) {
      idsByUrl.set(promptBook.book.bookUrl, promptBook.id);
    }
    const groups: string[] = [];
    for (const group of plan.groups) {
      const promptBooks: string[] = [];
      for (const book of group.books) {
        const id: string | undefined = idsByUrl.get(book.bookUrl);
        if (id !== undefined) {
          promptBooks.push('{"id":' + JSON.stringify(id) + ',"reason":' + JSON.stringify(book.reason) + '}');
        }
      }
      if (promptBooks.length > 0) {
        groups.push('{"name":' + JSON.stringify(group.name)
          + ',"description":' + JSON.stringify(group.description)
          + ',"books":[' + promptBooks.join(',') + ']}');
      }
    }
    const ignored: string[] = [];
    for (const book of plan.ignoredBooks) {
      const id: string | undefined = idsByUrl.get(book.bookUrl);
      if (id !== undefined) {
        ignored.push('{"id":' + JSON.stringify(id) + ',"reason":' + JSON.stringify(book.reason) + '}');
      }
    }
    return '{"groups":[' + groups.join(',') + '],"ignoredBooks":[' + ignored.join(',') + ']}';
  }

  /** 上游 toByteArray(UTF_8).size：代理对按 4 字节、其余按 1/2/3 字节累加。 */
  static utf8Length(text: string): number {
    let bytes: number = 0;
    for (let index: number = 0; index < text.length; index++) {
      const code: number = text.charCodeAt(index);
      if (code < 0x80) {
        bytes += 1;
      } else if (code < 0x800) {
        bytes += 2;
      } else if (code >= 0xD800 && code <= 0xDBFF && index + 1 < text.length) {
        bytes += 4;
        index++;
      } else {
        bytes += 3;
      }
    }
    return bytes;
  }
}
