// cases/domain-b5/src/scenarios.ts —— stages[1]：domain 批 5 的 8 场景重放。
// 驱动逻辑与 cases/domain-b5/harness/Main.kt 逐场景同构；被测面只 import .tmp/tree 下的产品真身 .ts
// （prepare.mjs 从 entry/src/main/ets/** 原样复制，只改 import 后缀 / 接口 import→import type / @ohos.util→stub）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];

function rec(scenario: string, row: string): void {
  let box = scenarios.find((s) => s.scenario === scenario);
  if (box === undefined) {
    box = { scenario, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: row });
}

function modUrl(rel: string): string {
  return pathToFileURL(join(ETS, rel)).href;
}

function md5(text: string): string {
  return createHash('md5').update(text, 'utf8').digest('hex');
}

function oneLine(s: string): string {
  return s.replace(/\n/g, '\\n');
}

function fmt(value: unknown): string {
  return value === null || value === undefined ? 'null' : String(value);
}

function describeCtx(ctx: any): string {
  if (ctx === null || ctx === undefined) return 'null';
  return 'url=' + fmt(ctx.bookUrl) + ',name=' + fmt(ctx.bookName) + ',idx=' + fmt(ctx.chapterIndex)
    + ',title=' + fmt(ctx.chapterTitle);
}

function describeParams(p: any): string {
  return 'temp:' + fmt(p.temperature) + ',maxTok:' + fmt(p.maxOutputTokens) + ',topP:' + fmt(p.topP)
    + ',reason:' + p.reasoningLevel;
}

function describeRequest(req: any): string {
  const msgs = req.messages.map((m: any) =>
    m.role + ':' + md5(m.content) + ':' + m.content.length + ':' + m.toolCalls.length).join('||');
  return 'model=' + req.model.id + '|params=' + describeParams(req.params) + '|ctx='
    + describeCtx(req.toolContext) + '|tools=' + req.tools.length + '|msgs=' + msgs;
}

function describeRequestFull(req: any): string {
  const sys = req.messages.length > 0 ? req.messages[0].content : '';
  const user = req.messages.length > 1 ? req.messages[1].content : '';
  return 'sys=' + oneLine(sys) + '|user=' + oneLine(user) + '|params=' + describeParams(req.params)
    + '|tools=' + req.tools.length + '|ctx=' + describeCtx(req.toolContext);
}

function statusLabel(status: number): string {
  if (status === 1) return 'SUCCESS';
  if (status === 0) return 'PENDING';
  if (status === 2) return 'FAILED';
  return 'UNKNOWN';
}

function normalizeTimestampedId(id: string): string {
  return id.replace(/_\d+$/, '_<ts>');
}

function describeArtifact(a: any, normalizeId = false): string {
  const id = normalizeId ? normalizeTimestampedId(a.id) : a.id;
  return 'id=' + id + '|status=' + statusLabel(a.status) + '|task=' + a.taskType + '|book=' + a.bookUrl
    + '|chapter=' + fmt(a.chapterIndex) + '|content=' + a.contentHash + '|prompt=' + a.promptHash
    + '|model=' + a.modelProfileId + '|output=' + fmt(a.output);
}

function describeError(e: unknown): string {
  const anyErr = e as any;
  if (anyErr !== null && anyErr !== undefined && typeof anyErr.reason === 'string') {
    return 'BookshelfAutoGroupException:' + anyErr.reason;
  }
  const err = e as Error;
  return 'Error:' + (err !== null && err !== undefined && err.message ? err.message : String(e));
}

async function capture(fn: () => Promise<unknown>): Promise<string> {
  try {
    await fn();
    return 'NO_ERROR';
  } catch (e) {
    return describeError(e);
  }
}

async function runOrError(fn: () => Promise<string>): Promise<string> {
  try {
    return await fn();
  } catch (e) {
    return describeError(e);
  }
}

async function outcomeString(fn: () => Promise<string>): Promise<string> {
  try {
    return 'ok:' + await fn();
  } catch (e) {
    return 'err:' + describeError(e);
  }
}

// ---------------- 共享 fake ----------------

function makePreset(
  AiModels: any,
  taskType: string,
  opts: { promptTemplate?: string; temperature?: number | null; maxOutputTokens?: number | null;
    reasoningLevel?: string; modelId?: string; contextWindow?: number; modelMaxOutput?: number;
    maxInputChars?: number } = {},
): any {
  const modelId = opts.modelId === undefined ? 'm1' : opts.modelId;
  const provider = new AiModels.AiProviderConfig('p1', 'P1', AiModels.AiProtocol.OPENAI_CHAT_COMPLETIONS,
    'http://example.invalid/v1', 'k');
  const model = new AiModels.AiModelConfig(modelId, provider, 'Model ' + modelId, 'mid-' + modelId,
    opts.contextWindow === undefined ? 0 : opts.contextWindow,
    opts.modelMaxOutput === undefined ? 0 : opts.modelMaxOutput, [], null);
  const params = new AiModels.AiGenerationParams(
    opts.temperature === undefined ? null : opts.temperature,
    opts.maxOutputTokens === undefined ? null : opts.maxOutputTokens, null,
    opts.reasoningLevel === undefined ? AiModels.AiReasoningLevel.AUTO : opts.reasoningLevel);
  const runtime = new AiModels.AiTaskRuntimeOptions('zh',
    opts.maxInputChars === undefined ? 10000 : opts.maxInputChars, 1, 2);
  return new AiModels.AiTaskPresetConfig('preset-' + taskType, taskType, 'Preset ' + taskType, model,
    opts.promptTemplate === undefined ? '' : opts.promptTemplate, params, runtime);
}

class FakeAiProfileGateway {
  presets: Map<string, any>;

  constructor(presets: Map<string, any>) {
    this.presets = new Map<string, any>(presets);
  }

  async getTaskPreset(taskType: string): Promise<any> {
    const preset = this.presets.get(taskType);
    return preset === undefined ? null : preset;
  }
}

class FakeAiArtifactGateway {
  cached: any = null;
  upserts: any[] = [];
  lookups: string[] = [];

  async getCachedArtifact(bookUrl: string, chapterIndex: number | null, taskType: string,
    contentHash: string, promptHash: string, modelProfileId: string): Promise<any> {
    this.lookups.push(bookUrl + '|' + fmt(chapterIndex) + '|' + taskType + '|' + contentHash + '|'
      + promptHash + '|' + modelProfileId);
    return this.cached;
  }

  async upsertArtifact(artifact: any): Promise<void> {
    this.upserts.push(artifact);
  }

  reset(): void {
    this.cached = null;
    this.upserts = [];
    this.lookups = [];
  }
}

class FakeAiToolGateway {
  async availableTools(): Promise<any[]> {
    return [];
  }

  async requiresConfirmation(_toolName: string): Promise<boolean> {
    return false;
  }

  async execute(_call: any): Promise<any> {
    throw new Error('no tools in domain-b5 harness');
  }
}

class FakeAiTextGateway {
  requests: any[] = [];
  generateResponses: string[] = [];
  streams: any[][] = [];
  failGenerate: string | null = null;
  failStream: string | null = null;

  AiModels: any;
  AiTextGateway: any;

  constructor(AiModels: any, AiTextGateway: any) {
    this.AiModels = AiModels;
    this.AiTextGateway = AiTextGateway;
  }

  async generate(request: any): Promise<any> {
    this.requests.push(request);
    if (this.failGenerate !== null) {
      throw new Error(this.failGenerate);
    }
    const text = this.generateResponses.length === 0 ? '' : this.generateResponses.shift();
    return new this.AiModels.AiGenerateResponse(text);
  }

  async generateStream(request: any, listener: any): Promise<void> {
    this.requests.push(request);
    if (this.failStream !== null) {
      throw new Error(this.failStream);
    }
    const events: any[] = this.streams.length === 0 ? [] : this.streams.shift();
    for (const event of events) {
      listener.onEvent(event);
    }
    if (typeof listener.onComplete === 'function') {
      listener.onComplete();
    }
  }

  async fetchModels(_provider: any): Promise<any[]> {
    throw new Error('no fetchModels');
  }

  reset(): void {
    this.requests = [];
    this.generateResponses = [];
    this.streams = [];
    this.failGenerate = null;
    this.failStream = null;
  }
}

function contentEvent(AiTextGateway: any, text: string): any {
  return new AiTextGateway.AiStreamEventContent(text);
}

function reasoningEvent(AiTextGateway: any, text: string): any {
  return new AiTextGateway.AiStreamEventReasoning(text);
}

// ---------------- s01 CacheBookChaptersUseCase ----------------

async function runCacheBookChapters(): Promise<void> {
  const CacheModels = await import(modUrl('model/cache/CacheDownloadModels.ts'));
  const useCaseMod = await import(modUrl('domain/usecase/CacheBookChaptersUseCase.ts'));
  const requests: any[] = [];
  const gateway = {
    async start(request: any): Promise<void> {
      requests.push(request);
    },
  };
  const useCase = new useCaseMod.CacheBookChaptersUseCase(gateway);
  const describe = (request: any): string => {
    const sel = request.selection;
    let selection: string;
    if (sel instanceof CacheModels.ChapterSelectionIndices) {
      selection = 'Indices[' + Array.from(sel.values).join(',') + ']';
    } else if (sel instanceof CacheModels.ChapterSelectionRange) {
      selection = 'Range(' + sel.start + '..' + sel.end + ')';
    } else {
      selection = 'Single(' + sel.index + ')';
    }
    return request.bookUrl + '|' + selection + '|' + request.source;
  };
  const lastOrNone = (): string => (requests.length === 0 ? 'none' : describe(requests[requests.length - 1]));
  const r1 = await useCase.execute('uA', [3, 1, 3, 2]);
  rec('s01_cache_book_chapters', 'c01_execute_distinct=ret:' + r1 + '|req:' + lastOrNone());
  const r2 = await useCase.execute('uA', []);
  rec('s01_cache_book_chapters', 'c02_execute_empty=ret:' + r2 + '|reqCount:' + requests.length);
  const r3 = await useCase.execute('uA', [5]);
  rec('s01_cache_book_chapters', 'c03_execute_single=ret:' + r3 + '|req:' + lastOrNone());
  const r4 = await useCase.executeRange('uB', 2, 5);
  rec('s01_cache_book_chapters', 'c04_range=ret:' + r4 + '|req:' + lastOrNone());
  const r5 = await useCase.executeRange('uB', 5, 4);
  rec('s01_cache_book_chapters', 'c05_range_inverted=ret:' + r5 + '|reqCount:' + requests.length);
  const r6 = await useCase.executeRange('uB', 3, 3);
  rec('s01_cache_book_chapters', 'c06_range_single=ret:' + r6 + '|req:' + lastOrNone());
}

// ---------------- s02 ExportBookshelfUseCase ----------------

async function runExportBookshelf(): Promise<void> {
  const ExportMod = await import(modUrl('domain/usecase/ExportBookshelfUseCase.ts'));
  const FU = await import(modUrl('utils/FileUtils.ts'));
  const bookMap = new Map<string, any>();
  const mkBook = (customIntro: string | null, intro: string | null): any => ({
    getDisplayIntro(): string | null {
      return customIntro === null || customIntro === '' ? intro : customIntro;
    },
  });
  bookMap.set('u1', mkBook('custom intro 1', 'raw intro 1'));
  bookMap.set('u2', mkBook('', 'raw intro 2'));
  bookMap.set('u4', mkBook('', null));
  const repo = {
    async getBook(bookUrl: string): Promise<any> {
      return bookMap.has(bookUrl) ? bookMap.get(bookUrl) : null;
    },
  };
  const items = [
    { bookUrl: 'u1', name: 'Book One', author: 'Author A' },
    { bookUrl: 'u2', name: 'Book Two', author: 'Author B' },
    { bookUrl: 'u3', name: 'Book Three', author: 'Author C' },
    { bookUrl: 'u4', name: 'Book Four', author: 'Author D' },
  ];
  let currentWriter: any = null;
  const makeWriter = (): any => ({
    text: '',
    closed: false,
    async write(t: string): Promise<void> {
      this.text += t;
    },
    async close(): Promise<void> {
      this.closed = true;
    },
  });
  const context = {
    filesDir(): string {
      return '/files';
    },
    async openOutputStream(uri: string): Promise<any> {
      return uri === 'content://ok' ? currentWriter : null;
    },
    async openFileOutputStream(_path: string): Promise<any> {
      return currentWriter;
    },
  };
  const useCase = new ExportMod.ExportBookshelfUseCase(context, repo);
  const json = await useCase.exportToJson(items);
  rec('s02_export_bookshelf', 'e01_export_to_json=' + oneLine(json));
  const emptyJson = await useCase.exportToJson([]);
  rec('s02_export_bookshelf', 'e02_export_to_json_empty=' + oneLine(emptyJson));

  currentWriter = makeWriter();
  await useCase.exportToUri('content://ok', items);
  rec('s02_export_bookshelf', 'e03_export_to_uri=closed:' + currentWriter.closed + '|json:'
    + oneLine(currentWriter.text));
  const bad = await outcomeString(async () => {
    await useCase.exportToUri('content://bad', items);
    return 'done';
  });
  rec('s02_export_bookshelf', 'e04_export_to_uri_bad=' + bad);

  FU.resetFileUtilsLog();
  currentWriter = makeWriter();
  const exported: string = await useCase.exportToFile(items);
  const name = exported.substring(exported.lastIndexOf('/') + 1);
  rec('s02_export_bookshelf', 'e05_export_to_file=name:' + name + '|log:'
    + FU.FileUtilsLogEntries.join(',') + '|json:' + oneLine(currentWriter.text));
}

// ---------------- s03/s04 AiTextFactoryUseCase ----------------

async function makeAiBundle(presets: Map<string, any>): Promise<any> {
  const AiModels = await import(modUrl('domain/model/AiModels.ts'));
  const AiTextGateway = await import(modUrl('domain/gateway/AiTextGateway.ts'));
  const AiToolAware = await import(modUrl('domain/usecase/AiToolAwareGenerationUseCase.ts'));
  const AiTextFactory = await import(modUrl('domain/usecase/AiTextFactoryUseCase.ts'));
  const CleanMod = await import(modUrl('domain/usecase/CleanSelectedTextUseCase.ts'));
  const TaskManagerMod = await import(modUrl('domain/usecase/AiTaskManager.ts'));
  const profile = new FakeAiProfileGateway(presets);
  const artifacts = new FakeAiArtifactGateway();
  const tasks = new TaskManagerMod.AiTaskManager();
  const text = new FakeAiTextGateway(AiModels, AiTextGateway);
  const toolGateway = new FakeAiToolGateway();
  const truncator = { truncate(content: string): string { return content; } };
  const toolAware = new AiToolAware.AiToolAwareGenerationUseCase(text, toolGateway, truncator);
  const factory = new AiTextFactory.AiTextFactoryUseCase(profile, toolAware, artifacts, tasks);
  const clean = new CleanMod.CleanSelectedTextUseCase(profile, toolAware, artifacts, tasks);
  return {
    AiModels, AiTextGateway, AiTaskType: AiModels.AiTaskType, AiReasoningLevel: AiModels.AiReasoningLevel,
    CleanMod, TaskManagerMod, profile, artifacts, tasks, text, toolAware, factory, clean,
    AiTaskManagerLog: TaskManagerMod.AiTaskManagerLog,
    resetRun(): void {
      TaskManagerMod.AiTaskManagerLog.reset();
      artifacts.reset();
      text.reset();
    },
  };
}

async function runAiTextFactoryExecute(): Promise<void> {
  const AiModels = await import(modUrl('domain/model/AiModels.ts'));
  const FactoryMod = await import(modUrl('domain/usecase/AiTextFactoryUseCase.ts'));
  const baseline = new Map<string, any>();
  baseline.set(AiModels.AiTaskType.TEXT_FACTORY, makePreset(AiModels, AiModels.AiTaskType.TEXT_FACTORY,
    { promptTemplate: '', reasoningLevel: AiModels.AiReasoningLevel.MEDIUM }));
  baseline.set(AiModels.AiTaskType.CHAT, makePreset(AiModels, AiModels.AiTaskType.CHAT,
    { promptTemplate: 'CHAT_PROMPT' }));
  const b = await makeAiBundle(baseline);
  const req = (opts: any): any => new FactoryMod.AiTextFactoryRequest(
    opts.bookUrl, opts.inputText, opts.userInstruction,
    opts.chapterIndex === undefined ? null : opts.chapterIndex,
    opts.chapterTitle === undefined ? '' : opts.chapterTitle,
    opts.taskType === undefined ? AiModels.AiTaskType.TEXT_FACTORY : opts.taskType,
    opts.referenceText === undefined ? '' : opts.referenceText,
    opts.maxCharsPerChunk === undefined ? FactoryMod.AiTextFactoryUseCase.DEFAULT_MAX_CHARS_PER_CHUNK : opts.maxCharsPerChunk,
    opts.skipCache === undefined ? false : opts.skipCache,
    opts.artifactContentHash === undefined ? null : opts.artifactContentHash,
    opts.reasoningLevel === undefined ? AiModels.AiReasoningLevel.AUTO : opts.reasoningLevel);

  // t01
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, ' Result A ')]);
  const req1 = req({ bookUrl: 'u1', inputText: 'Hello world', userInstruction: 'Make it short',
    chapterIndex: 2, chapterTitle: 'Ch 1', referenceText: 'Ref excerpt' });
  const res1 = await outcomeString(() => b.factory.execute(req1));
  rec('s03_ai_text_factory_execute', 't01_execute_single=result:' + res1 + '|reqs:'
    + b.text.requests.map((r: any) => describeRequest(r)).join('#') + '|lookups:'
    + b.artifacts.lookups.join('#') + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a)).join('#'));

  // t02
  b.resetRun();
  b.profile.presets.set(AiModels.AiTaskType.TEXT_FACTORY, makePreset(AiModels,
    AiModels.AiTaskType.TEXT_FACTORY, { promptTemplate: 'CUSTOM_PROMPT', temperature: 0.5,
      maxOutputTokens: 2000, reasoningLevel: AiModels.AiReasoningLevel.AUTO }));
  b.text.streams.push([contentEvent(b.AiTextGateway, 'X')]);
  const req2 = req({ bookUrl: 'u2', inputText: 'Plain input', userInstruction: 'Polish it',
    reasoningLevel: AiModels.AiReasoningLevel.HIGH, artifactContentHash: 'fixedhash' });
  const res2 = await outcomeString(() => b.factory.execute(req2));
  rec('s03_ai_text_factory_execute', 't02_reasoning_override=result:' + res2 + '|reqs:'
    + b.text.requests.map((r: any) => describeRequest(r)).join('#') + '|lookups:'
    + b.artifacts.lookups.join('#') + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a)).join('#'));

  // t03
  b.profile.presets.set(AiModels.AiTaskType.TEXT_FACTORY, makePreset(AiModels,
    AiModels.AiTaskType.TEXT_FACTORY));
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, 'should not be used')]);
  const cached = new (await import(modUrl('data/entities/AiArtifact.ts'))).AiArtifact();
  cached.id = 'cached-id'; cached.taskType = AiModels.AiTaskType.TEXT_FACTORY; cached.bookUrl = 'u1';
  cached.chapterIndex = 2; cached.contentHash = 'ch'; cached.promptHash = 'ph';
  cached.modelProfileId = 'm1'; cached.status = 1; cached.output = 'cached output';
  b.artifacts.cached = cached;
  const res3 = await outcomeString(() => b.factory.execute(req1));
  rec('s03_ai_text_factory_execute', 't03_execute_cached=result:' + res3 + '|reqCount:'
    + b.text.requests.length + '|lookups:' + b.artifacts.lookups.join('#') + '|upsertCount:'
    + b.artifacts.upserts.length);

  // t04
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, 'fresh output')]);
  const cached4 = new (await import(modUrl('data/entities/AiArtifact.ts'))).AiArtifact();
  cached4.id = 'cached-id'; cached4.taskType = AiModels.AiTaskType.TEXT_FACTORY; cached4.bookUrl = 'u1';
  cached4.chapterIndex = 2; cached4.contentHash = 'ch'; cached4.promptHash = 'ph';
  cached4.modelProfileId = 'm1'; cached4.status = 1; cached4.output = 'cached output';
  b.artifacts.cached = cached4;
  const req4 = req({ bookUrl: 'u1', inputText: 'Hello world', userInstruction: 'Make it short',
    chapterIndex: 2, chapterTitle: 'Ch 1', referenceText: 'Ref excerpt', skipCache: true });
  const res4 = await outcomeString(() => b.factory.execute(req4));
  rec('s03_ai_text_factory_execute', 't04_execute_skip_cache=result:' + res4 + '|reqCount:'
    + b.text.requests.length + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a, true)).join('#'));

  // t05
  b.resetRun();
  const e1 = await outcomeString(() => b.factory.execute(req({ bookUrl: 'u1', inputText: '   ', userInstruction: 'inst' })));
  const e2 = await outcomeString(() => b.factory.execute(req({ bookUrl: 'u1', inputText: 'text', userInstruction: '   ' })));
  const bNoPreset = await makeAiBundle(new Map<string, any>());
  const e3 = await outcomeString(() => bNoPreset.factory.execute(req({ bookUrl: 'u1', inputText: 'text', userInstruction: 'inst' })));
  rec('s03_ai_text_factory_execute', 't05_errors=blankInput:' + e1 + '|blankInstruction:' + e2 + '|noPreset:' + e3);

  // t06
  const fallbackPresets = new Map<string, any>();
  fallbackPresets.set(AiModels.AiTaskType.CHAT, makePreset(AiModels, AiModels.AiTaskType.CHAT,
    { promptTemplate: 'CHAT_PROMPT' }));
  const bFallback = await makeAiBundle(fallbackPresets);
  bFallback.text.streams.push([contentEvent(bFallback.AiTextGateway, 'F')]);
  const res6 = await outcomeString(() => bFallback.factory.execute(req({ bookUrl: 'u3', inputText: 'Text X',
    userInstruction: 'Instr Y', taskType: 'custom_task' })));
  rec('s03_ai_text_factory_execute', 't06_preset_fallback=result:' + res6 + '|reqs:'
    + bFallback.text.requests.map((r: any) => describeRequest(r)).join('#'));

  // t07
  b.resetRun();
  b.profile.presets.set(AiModels.AiTaskType.TEXT_FACTORY, makePreset(AiModels,
    AiModels.AiTaskType.TEXT_FACTORY));
  const longInput = 'a'.repeat(600) + '\n\n' + 'b'.repeat(600);
  b.text.streams.push([contentEvent(b.AiTextGateway, 'part1')]);
  b.text.streams.push([contentEvent(b.AiTextGateway, 'part2')]);
  b.text.streams.push([contentEvent(b.AiTextGateway, 'merged')]);
  const req7 = req({ bookUrl: 'u1', inputText: longInput, userInstruction: 'Go', maxCharsPerChunk: 500 });
  const res7 = await outcomeString(() => b.factory.execute(req7));
  rec('s03_ai_text_factory_execute', 't07_execute_multichunk=result:' + res7 + '|reqs:'
    + b.text.requests.map((r: any) => describeRequest(r)).join('#') + '|lookups:'
    + b.artifacts.lookups.join('#') + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a)).join('#'));
}

function factoryStreamEventText(event: any, FactoryMod: any): string {
  if (event.kind === 'Content') return 'C:' + event.text;
  if (event.kind === 'Reasoning') return 'R:' + event.text;
  return 'D:' + event.text + '/' + event.reasoning;
}

async function runAiTextFactoryStreamStart(): Promise<void> {
  const AiModels = await import(modUrl('domain/model/AiModels.ts'));
  const FactoryMod = await import(modUrl('domain/usecase/AiTextFactoryUseCase.ts'));
  const baseline = new Map<string, any>();
  baseline.set(AiModels.AiTaskType.TEXT_FACTORY, makePreset(AiModels, AiModels.AiTaskType.TEXT_FACTORY,
    { promptTemplate: '', reasoningLevel: AiModels.AiReasoningLevel.MEDIUM }));
  baseline.set(AiModels.AiTaskType.CHAT, makePreset(AiModels, AiModels.AiTaskType.CHAT,
    { promptTemplate: 'CHAT_PROMPT' }));
  const b = await makeAiBundle(baseline);
  const req = (opts: any): any => new FactoryMod.AiTextFactoryRequest(
    opts.bookUrl, opts.inputText, opts.userInstruction,
    opts.chapterIndex === undefined ? null : opts.chapterIndex,
    opts.chapterTitle === undefined ? '' : opts.chapterTitle,
    opts.taskType === undefined ? AiModels.AiTaskType.TEXT_FACTORY : opts.taskType,
    opts.referenceText === undefined ? '' : opts.referenceText,
    opts.maxCharsPerChunk === undefined ? FactoryMod.AiTextFactoryUseCase.DEFAULT_MAX_CHARS_PER_CHUNK : opts.maxCharsPerChunk,
    opts.skipCache === undefined ? false : opts.skipCache,
    opts.artifactContentHash === undefined ? null : opts.artifactContentHash,
    opts.reasoningLevel === undefined ? AiModels.AiReasoningLevel.AUTO : opts.reasoningLevel);
  const collect = async (request: any): Promise<string[]> => {
    const events: string[] = [];
    await b.factory.executeStream(request, (event: any): void => {
      events.push(factoryStreamEventText(event, FactoryMod));
    });
    return events;
  };

  // t08
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, 'He'), reasoningEvent(b.AiTextGateway, 'think-1'),
    contentEvent(b.AiTextGateway, 'llo'), reasoningEvent(b.AiTextGateway, '-2')]);
  const events8 = await collect(req({ bookUrl: 'u1', inputText: 'Hello world', userInstruction: 'Do it',
    chapterIndex: 1, chapterTitle: 'Ch S' }));
  rec('s04_ai_text_factory_stream_start', 't08_execute_stream=events:' + events8.join('§') + '|reqs:'
    + b.text.requests.map((r: any) => describeRequest(r)).join('#') + '|lookups:'
    + b.artifacts.lookups.join('#') + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a)).join('#'));

  // t09
  b.resetRun();
  const cached9 = new (await import(modUrl('data/entities/AiArtifact.ts'))).AiArtifact();
  cached9.id = 'cached-id'; cached9.taskType = AiModels.AiTaskType.TEXT_FACTORY; cached9.bookUrl = 'u1';
  cached9.chapterIndex = 1; cached9.contentHash = 'ch'; cached9.promptHash = 'ph';
  cached9.modelProfileId = 'm1'; cached9.status = 1; cached9.output = 'cached!';
  b.artifacts.cached = cached9;
  const events9 = await collect(req({ bookUrl: 'u1', inputText: 'Hello world', userInstruction: 'Do it',
    chapterIndex: 1, chapterTitle: 'Ch S' }));
  rec('s04_ai_text_factory_stream_start', 't09_execute_stream_cached=events:' + events9.join('§')
    + '|reqCount:' + b.text.requests.length + '|upsertCount:' + b.artifacts.upserts.length);

  // t10
  b.resetRun();
  b.text.streams.push([reasoningEvent(b.AiTextGateway, 'only thinking')]);
  const e10 = await runOrError(async () => (await collect(req({ bookUrl: 'u1', inputText: 'Hello world',
    userInstruction: 'Do it' }))).join('§'));
  rec('s04_ai_text_factory_stream_start', 't10_execute_stream_empty=' + e10);

  // t11
  b.resetRun();
  const longInput = 'a'.repeat(600) + '\n\n' + 'b'.repeat(600);
  b.text.streams.push([contentEvent(b.AiTextGateway, 'A1')]);
  b.text.streams.push([contentEvent(b.AiTextGateway, 'A2')]);
  b.text.streams.push([contentEvent(b.AiTextGateway, 'M1')]);
  const events11 = await collect(req({ bookUrl: 'u1', inputText: longInput, userInstruction: 'Go',
    maxCharsPerChunk: 500 }));
  rec('s04_ai_text_factory_stream_start', 't11_execute_stream_multichunk=events:' + events11.join('§')
    + '|reqs:' + b.text.requests.map((r: any) => describeRequest(r)).join('#') + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a)).join('#'));

  // t12
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, 'Hi '), contentEvent(b.AiTextGateway, 'there'),
    reasoningEvent(b.AiTextGateway, 'why')]);
  const id12 = await b.factory.start(req({ bookUrl: 'u1', inputText: 'Input text', userInstruction: 'Instr' }));
  if (b.AiTaskManagerLog.lastTask !== null) await b.AiTaskManagerLog.lastTask;
  rec('s04_ai_text_factory_stream_start', 't12_start=id:' + id12 + '|task:'
    + b.AiTaskManagerLog.describe() + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a)).join('#'));

  // t13
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, 'Z')]);
  const id13 = await b.factory.start(req({ bookUrl: 'u1', inputText: 'Input text', userInstruction: 'Instr',
    skipCache: true }));
  if (b.AiTaskManagerLog.lastTask !== null) await b.AiTaskManagerLog.lastTask;
  const normId13 = normalizeTimestampedId(id13);
  const task13 = b.AiTaskManagerLog.describe().replace(id13, normId13);
  rec('s04_ai_text_factory_stream_start', 't13_start_skip_cache=id:' + normId13 + '|task:' + task13
    + '|upserts:' + b.artifacts.upserts.map((a: any) => describeArtifact(a, true)).join('#'));

  // t14
  b.resetRun();
  b.factory.observeTask('u9', AiModels.AiTaskType.TEXT_FACTORY, 4, (_snapshot: any): void => {});
  b.factory.observeTaskById('task-7', (_snapshot: any): void => {});
  rec('s04_ai_text_factory_stream_start', 't14_observe=observed:' + b.AiTaskManagerLog.observed.join(';'));
}

// ---------------- s05/s06 CleanSelectedTextUseCase ----------------

async function runCleanExecute(): Promise<void> {
  const AiModels = await import(modUrl('domain/model/AiModels.ts'));
  const baseline = new Map<string, any>();
  baseline.set(AiModels.AiTaskType.CLEAN_SELECTION, makePreset(AiModels, AiModels.AiTaskType.CLEAN_SELECTION,
    { promptTemplate: '', maxOutputTokens: 5000, reasoningLevel: AiModels.AiReasoningLevel.MEDIUM }));
  baseline.set(AiModels.AiTaskType.CHAT, makePreset(AiModels, AiModels.AiTaskType.CHAT,
    { promptTemplate: 'CHAT_PROMPT' }));
  const b = await makeAiBundle(baseline);

  // c01
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, '{"replacement":"good text"}')]);
  const res1 = await outcomeString(() => b.clean.execute('u1', 2, 'Ch 1', 'bad text', 'ctx before', 'ctx after'));
  rec('s05_clean_selected_text_execute', 'c01_execute_default_prompt=result:' + res1 + '|reqs:'
    + b.text.requests.map((r: any) => describeRequest(r)).join('#') + '|lookups:'
    + b.artifacts.lookups.join('#') + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a)).join('#'));

  // c02
  b.resetRun();
  b.profile.presets.set(AiModels.AiTaskType.CLEAN_SELECTION, makePreset(AiModels,
    AiModels.AiTaskType.CLEAN_SELECTION, { promptTemplate: 'CUSTOM_CLEAN', maxOutputTokens: 800,
      reasoningLevel: AiModels.AiReasoningLevel.AUTO }));
  b.text.streams.push([contentEvent(b.AiTextGateway, '{"replacement":"r2"}')]);
  const res2 = await outcomeString(() => b.clean.execute('u1', 3, 'Ch 2', 'bad', 'b', 'a',
    AiModels.AiReasoningLevel.LOW));
  rec('s05_clean_selected_text_execute', 'c02_execute_custom_prompt=result:' + res2 + '|reqs:'
    + b.text.requests.map((r: any) => describeRequest(r)).join('#') + '|lookups:'
    + b.artifacts.lookups.join('#') + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a)).join('#'));

  // c03
  b.profile.presets.set(AiModels.AiTaskType.CLEAN_SELECTION, makePreset(AiModels,
    AiModels.AiTaskType.CLEAN_SELECTION, { promptTemplate: '', maxOutputTokens: 5000,
      reasoningLevel: AiModels.AiReasoningLevel.MEDIUM }));
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, '{"replacement":"unused"}')]);
  const cached = new (await import(modUrl('data/entities/AiArtifact.ts'))).AiArtifact();
  cached.id = 'cached-id'; cached.taskType = AiModels.AiTaskType.CLEAN_SELECTION; cached.bookUrl = 'u1';
  cached.chapterIndex = 2; cached.contentHash = 'ch'; cached.promptHash = 'ph';
  cached.modelProfileId = 'm1'; cached.status = 1; cached.output = 'cached repl';
  b.artifacts.cached = cached;
  const res3 = await outcomeString(() => b.clean.execute('u1', 2, 'Ch 1', 'bad text', 'ctx before', 'ctx after'));
  rec('s05_clean_selected_text_execute', 'c03_execute_cache_hit=result:' + res3 + '|reqCount:'
    + b.text.requests.length + '|lookups:' + b.artifacts.lookups.join('#') + '|upsertCount:'
    + b.artifacts.upserts.length);

  // c04
  b.resetRun();
  const e1 = await outcomeString(() => b.clean.execute('u1', 2, 'Ch', '   ', '', ''));
  const e2 = await outcomeString(() => b.clean.execute('u1', 2, 'Ch', 'x'.repeat(6001), '', ''));
  const bNoPreset = await makeAiBundle(new Map<string, any>());
  const e3 = await outcomeString(() => bNoPreset.clean.execute('u1', 2, 'Ch', 'sel', '', ''));
  rec('s05_clean_selected_text_execute', 'c04_errors=blankSelected:' + e1 + '|tooLong:' + e2 + '|noPreset:' + e3);

  // c05
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, '{"replacement":"ok"}')]);
  const before = 'P'.repeat(900) + 'Q'.repeat(300);
  const after = 'C'.repeat(1200);
  const res5 = await outcomeString(() => b.clean.execute('u1', 2, 'Ch 1', 'sel', before, after));
  rec('s05_clean_selected_text_execute', 'c05_context_truncation=result:' + res5 + '|reqs:'
    + b.text.requests.map((r: any) => describeRequest(r)).join('#') + '|lookups:'
    + b.artifacts.lookups.join('#'));

  // c06
  const parseCases: [string, string][] = [
    ['inner', 'prefix {"replacement":"inner"} suffix'],
    ['brace', '{"replacement":"a } b"}'],
    ['fenced', '\u0060\u0060\u0060json\n{"replacement":"fenced"}\n\u0060\u0060\u0060'],
    ['num', '{"replacement":123}'],
    ['null', '{"replacement":null}'],
    ['missing', '{"other":"x"}'],
    ['nobrace', 'no braces'],
  ];
  const parts: string[] = [];
  for (const [name, raw] of parseCases) {
    b.resetRun();
    b.text.streams.push([contentEvent(b.AiTextGateway, raw)]);
    parts.push(name + ':' + await outcomeString(() => b.clean.execute('u1', 1, 'Ch', 'sel', '', '')));
  }
  rec('s05_clean_selected_text_execute', 'c06_parse_replacement=' + parts.join('|'));
}

function cleanEventText(event: any): string {
  if (event.kind === 'Content') return 'C:' + event.text;
  if (event.kind === 'Reasoning') return 'R:' + event.text;
  return 'D:' + event.replacement + '|raw:' + event.rawText + '|reason:' + event.reasoning;
}

async function runCleanStreamStart(): Promise<void> {
  const AiModels = await import(modUrl('domain/model/AiModels.ts'));
  const baseline = new Map<string, any>();
  baseline.set(AiModels.AiTaskType.CLEAN_SELECTION, makePreset(AiModels, AiModels.AiTaskType.CLEAN_SELECTION,
    { promptTemplate: '', maxOutputTokens: 5000, reasoningLevel: AiModels.AiReasoningLevel.MEDIUM }));
  baseline.set(AiModels.AiTaskType.CHAT, makePreset(AiModels, AiModels.AiTaskType.CHAT,
    { promptTemplate: 'CHAT_PROMPT' }));
  const b = await makeAiBundle(baseline);
  const collect = async (bookUrl: string, chapterIndex: number, chapterTitle: string, selectedText: string,
    contextBefore: string, contextAfter: string, reasoningLevel: string): Promise<string[]> => {
    const events: string[] = [];
    await b.clean.executeStream(bookUrl, chapterIndex, chapterTitle, selectedText, contextBefore,
      contextAfter, reasoningLevel, (event: any): void => {
        events.push(cleanEventText(event));
      });
    return events;
  };

  // c10
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, '{"repl'), reasoningEvent(b.AiTextGateway, 'r1'),
    contentEvent(b.AiTextGateway, 'acement":"stream ok"}'), reasoningEvent(b.AiTextGateway, 'r2')]);
  const events10 = await collect('u1', 2, 'Ch', 'sel', 'before', 'after', AiModels.AiReasoningLevel.AUTO);
  rec('s06_clean_selected_text_stream_start', 'c10_execute_stream=events:' + events10.join('§')
    + '|reqs:' + b.text.requests.map((r: any) => describeRequest(r)).join('#') + '|lookups:'
    + b.artifacts.lookups.join('#') + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a)).join('#'));

  // c11
  b.resetRun();
  const cached11 = new (await import(modUrl('data/entities/AiArtifact.ts'))).AiArtifact();
  cached11.id = 'cached-id'; cached11.taskType = AiModels.AiTaskType.CLEAN_SELECTION; cached11.bookUrl = 'u1';
  cached11.chapterIndex = 2; cached11.contentHash = 'ch'; cached11.promptHash = 'ph';
  cached11.modelProfileId = 'm1'; cached11.status = 1; cached11.output = 'cached!';
  b.artifacts.cached = cached11;
  const events11 = await collect('u1', 2, 'Ch', 'sel', 'before', 'after', AiModels.AiReasoningLevel.AUTO);
  rec('s06_clean_selected_text_stream_start', 'c11_execute_stream_cached=events:' + events11.join('§')
    + '|reqCount:' + b.text.requests.length + '|upsertCount:' + b.artifacts.upserts.length);

  // c12
  b.resetRun();
  const e1 = await runOrError(async () => (await collect('u1', 2, 'Ch', '  ', 'b', 'a',
    AiModels.AiReasoningLevel.AUTO)).join('§'));
  const e2 = await runOrError(async () => (await collect('u1', 2, 'Ch', 'x'.repeat(6001), 'b', 'a',
    AiModels.AiReasoningLevel.AUTO)).join('§'));
  b.resetRun();
  b.text.streams.push([reasoningEvent(b.AiTextGateway, 'only thinking')]);
  const e3 = await runOrError(async () => (await collect('u1', 2, 'Ch', 'sel', 'b', 'a',
    AiModels.AiReasoningLevel.AUTO)).join('§'));
  rec('s06_clean_selected_text_stream_start', 'c12_execute_stream_errors=blank:' + e1 + '|tooLong:' + e2
    + '|emptyRaw:' + e3);

  // c13
  b.resetRun();
  b.text.streams.push([contentEvent(b.AiTextGateway, '{"replacement":"start repl"}')]);
  const id13 = await b.clean.start('u1', 2, 'Ch', 'sel', 'before', 'after');
  if (b.AiTaskManagerLog.lastTask !== null) await b.AiTaskManagerLog.lastTask;
  rec('s06_clean_selected_text_stream_start', 'c13_start=id:' + id13 + '|task:'
    + b.AiTaskManagerLog.describe() + '|upserts:'
    + b.artifacts.upserts.map((a: any) => describeArtifact(a)).join('#') + '|lookups:'
    + b.artifacts.lookups.join('#'));

  // c14
  b.resetRun();
  b.clean.observeTask('u1', 3, (_snapshot: any): void => {});
  b.clean.observeTaskById('t-9', (_snapshot: any): void => {});
  rec('s06_clean_selected_text_stream_start', 'c14_observe=observed:'
    + b.AiTaskManagerLog.observed.join(';'));

  // c15
  const bNoPreset = await makeAiBundle(new Map<string, any>());
  const e15 = await capture(() => bNoPreset.clean.start('u1', 2, 'Ch', 'sel', 'before', 'after'));
  rec('s06_clean_selected_text_stream_start', 'c15_start_no_preset=' + e15);
}

// ---------------- s07/s08 GenerateBookshelfAutoGroupPlanUseCase ----------------

let AG: any = null;

async function loadAg(): Promise<any> {
  if (AG !== null) return AG;
  const AiModels = await import(modUrl('domain/model/AiModels.ts'));
  const Models = await import(modUrl('domain/model/BookshelfAutoGroup.ts'));
  const PromptText = await import(modUrl('domain/model/BookshelfAutoGroupPromptText.ts'));
  const Uc = await import(modUrl('domain/usecase/GenerateBookshelfAutoGroupPlanUseCase.ts'));
  AG = { AiModels, Models, PromptText, Uc };
  return AG;
}

const PROMPT_TEXT_FIELDS: [string, string][] = [
  ['defaultSystemPrompt', 'SYS_DEFAULT'],
  ['mandatoryRules', 'RULE_MANDATORY'],
  ['generateTask', 'GEN_TASK'],
  ['reviseTask', 'REV_TASK'],
  ['existingGroups', 'EXISTING_GROUPS'],
  ['noExistingGroups', 'NO_EXISTING_GROUPS'],
  ['userRequirements', 'USER_REQ'],
  ['previouslyProposedGroups', 'PREV_GROUPS'],
  ['reuseGroupNamesRule', 'REUSE_RULE'],
  ['reasonRule', 'REASON_RULE'],
  ['currentPlan', 'CURRENT_PLAN'],
  ['books', 'BOOKS'],
  ['outputSchemaLabel', 'OUTPUT_SCHEMA'],
  ['outputSchema', 'SCHEMA_BODY'],
];

function makePromptText(_Models: any): any {
  const text = new AG.PromptText.BookshelfAutoGroupPromptText();
  for (const [field, value] of PROMPT_TEXT_FIELDS) {
    text[field] = value;
  }
  return text;
}

function agBook(Models: any, url: string, name: string, author?: string, intro?: string, kind?: string,
  groups?: string[]): any {
  const book = new Models.BookshelfAutoGroupBook();
  book.bookUrl = url;
  book.name = name;
  book.author = author === undefined ? 'Author ' + url : author;
  book.intro = intro === undefined ? '' : intro;
  book.kind = kind === undefined ? 'k' : kind;
  book.currentGroupNames = groups === undefined ? [] : groups;
  return book;
}

function agSource(Models: any, books: any[], existing?: string[]): any {
  const source = new Models.BookshelfAutoGroupSource();
  source.books = books;
  source.existingGroupNames = existing === undefined ? ['Existing', 'Fantasy'] : existing;
  return source;
}

function agOptions(Models: any, inc: boolean, intro: boolean, deep: boolean): any {
  const options = new Models.BookshelfAutoGroupOptions();
  options.incrementalOnly = inc;
  options.includeBookIntro = intro;
  options.enableDeepThinking = deep;
  return options;
}

function describePlan(plan: any): string {
  const groups = plan.groups.map((g: any) =>
    g.name + '|reuse=' + g.reuseExisting + '|desc=' + g.description + '|books='
    + g.books.map((b: any) => b.bookUrl + ':' + b.reason).join(',')).join(';');
  const ignored = plan.ignoredBooks.map((b: any) => b.bookUrl + ':' + b.reason).join(';');
  return 'groups[' + groups + ']|ignored[' + ignored + ']';
}

async function makeAutoGroupBundle(presets: Map<string, any>, source: any): Promise<any> {
  const { AiModels, Models, Uc } = await loadAg();
  const promptGateway = { getPromptText: (): any => makePromptText(Models) };
  const gateway = {
    async loadSource(): Promise<any> {
      return source;
    },
    async applyPlan(): Promise<any> {
      throw new Error('applyPlan not used in domain-b5 harness');
    },
  };
  const profile = new FakeAiProfileGateway(presets);
  const AiTextGateway = await import(modUrl('domain/gateway/AiTextGateway.ts'));
  const text = new FakeAiTextGateway(AiModels, AiTextGateway);
  const useCase = new Uc.GenerateBookshelfAutoGroupPlanUseCase(gateway, promptGateway, profile, text);
  return { AiModels, Models, Uc, profile, text, useCase };
}

function standardAutoPresets(AiModels: any): Map<string, any> {
  const map = new Map<string, any>();
  map.set(AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, makePreset(AiModels,
    AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, { promptTemplate: 'AUTO_GROUP_PROMPT',
      modelId: 'm1', contextWindow: 8000, modelMaxOutput: 2000, maxInputChars: 10000 }));
  return map;
}

async function runAutoGroupPreflight(): Promise<void> {
  const { AiModels, Models } = await loadAg();
  const s1 = agSource(Models, [
    agBook(Models, 'u1', 'Alpha', 'Auth One', 'Intro A', 'k1'),
    agBook(Models, 'u2', 'Beta', '', '', '', ['Existing']),
    agBook(Models, 'u3', 'Gamma', 'Auth Three', 'Intro G', 'k3'),
    agBook(Models, 'u4', 'Delta', 'Auth Four', '', '', ['G2']),
  ]);
  const presets = new Map<string, any>();
  presets.set(AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, makePreset(AiModels,
    AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, { promptTemplate: 'AUTO_GROUP_PROMPT',
      contextWindow: 4000, modelMaxOutput: 1000, maxInputChars: 1200 }));
  const b = await makeAutoGroupBundle(presets, s1);

  const loaded = await b.useCase.loadSource();
  rec('s07_autogroup_preflight', 'p01_load_source=books:'
    + loaded.books.map((x: any) => x.bookUrl).join(',') + '|existing:'
    + loaded.existingGroupNames.join(','));

  const pf2 = await b.useCase.preflight(s1, 'Group by genre', agOptions(Models, true, false, false));
  rec('s07_autogroup_preflight', 'p02_preflight_default=analyzed:' + pf2.analyzedBookCount + '|effective:'
    + pf2.effectiveInputCharLimit + '|estimated:' + pf2.estimatedRequestCount);

  const pf3 = await b.useCase.preflight(s1, '', agOptions(Models, false, true, false));
  rec('s07_autogroup_preflight', 'p03_preflight_include_grouped=analyzed:' + pf3.analyzedBookCount
    + '|effective:' + pf3.effectiveInputCharLimit + '|estimated:' + pf3.estimatedRequestCount);

  const s4 = agSource(Models, [agBook(Models, 'u2', 'Beta', '', '', '', ['Existing'])]);
  const b4 = await makeAutoGroupBundle(presets, s4);
  const pf4 = await b4.useCase.preflight(s4, '', agOptions(Models, true, false, false));
  const progress4: string[] = [];
  const plan4 = await b4.useCase.generate(s4, 'x', agOptions(Models, true, false, false),
    (p: any): void => { progress4.push(p.currentBatch + '/' + p.totalBatches); });
  rec('s07_autogroup_preflight', 'p04_all_grouped=analyzed:' + pf4.analyzedBookCount + '|effective:'
    + pf4.effectiveInputCharLimit + '|estimated:' + pf4.estimatedRequestCount + '|plan:'
    + describePlan(plan4) + '|progress:' + progress4.join(',') + '|reqCount:'
    + b4.text.requests.length);

  const b5 = await makeAutoGroupBundle(presets, agSource(Models, []));
  const e5 = await capture(() => b5.useCase.preflight(agSource(Models, []), '', agOptions(Models, true, false, false)));
  rec('s07_autogroup_preflight', 'p05_empty_source=' + e5);

  const b6 = await makeAutoGroupBundle(new Map<string, any>(), s1);
  const e6 = await capture(() => b6.useCase.preflight(s1, '', agOptions(Models, true, false, false)));
  rec('s07_autogroup_preflight', 'p06_missing_model=' + e6);

  const smallPresets = new Map<string, any>();
  smallPresets.set(AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, makePreset(AiModels,
    AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, { promptTemplate: 'AUTO_GROUP_PROMPT',
      maxOutputTokens: 100, contextWindow: 600, modelMaxOutput: 0, maxInputChars: 10000 }));
  const b7 = await makeAutoGroupBundle(smallPresets, s1);
  const e7 = await capture(() => b7.useCase.preflight(s1, '', agOptions(Models, true, false, false)));
  rec('s07_autogroup_preflight', 'p07_capacity_too_small=' + e7);

  const longBooks = [1, 2, 3, 4].map((i) => agBook(Models, 'u' + i, 'Book ' + i + ' ' + 'n'.repeat(200)));
  const s8 = agSource(Models, longBooks, ['Existing']);
  const tightPresets = new Map<string, any>();
  tightPresets.set(AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, makePreset(AiModels,
    AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, { promptTemplate: 'AUTO_GROUP_PROMPT',
      maxOutputTokens: 500, contextWindow: 1500, modelMaxOutput: 0, maxInputChars: 10000 }));
  const b8 = await makeAutoGroupBundle(tightPresets, s8);
  const pf8 = await b8.useCase.preflight(s8, 'Group by genre', agOptions(Models, true, false, false));
  rec('s07_autogroup_preflight', 'p08_batch_estimate=analyzed:' + pf8.analyzedBookCount + '|effective:'
    + pf8.effectiveInputCharLimit + '|estimated:' + pf8.estimatedRequestCount);
}

async function runAutoGroupGenerateRevise(): Promise<void> {
  const { AiModels, Models } = await loadAg();

  // g01
  const books1 = [
    agBook(Models, 'u1', 'Alpha', 'Auth One', 'Intro A', 'k1'),
    agBook(Models, 'u2', 'Beta', 'Auth Two', '', ''),
    agBook(Models, 'u3', 'Gamma', 'Auth Three', '', 'k2'),
    agBook(Models, 'u4', 'Delta', 'Auth Four', '', ''),
  ];
  const s1 = agSource(Models, books1, ['Fantasy', 'Existing']);
  const b1 = await makeAutoGroupBundle(standardAutoPresets(AiModels), s1);
  b1.profile.presets.set(AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, makePreset(AiModels,
    AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, { promptTemplate: 'AUTO_GROUP_PROMPT', temperature: 0.7,
      contextWindow: 8000, modelMaxOutput: 2000, maxInputChars: 10000 }));
  b1.text.generateResponses.push('{"groups":[{"name":"Fantasy","description":"Magic tales","books":[{"id":"b1","reason":"has magic."},{"id":"b2","reason":"also magic and more text beyond sentence"}]},{"name":"NewGroup","description":"","books":[{"id":"b3","reason":""}]}],"ignoredBooks":[{"id":"b2","reason":"dup"},{"id":"b4","reason":"keep as is."}]}');
  const progress1: string[] = [];
  const plan1 = await b1.useCase.generate(s1, 'Group by theme', agOptions(Models, true, false, false),
    (p: any): void => { progress1.push(p.currentBatch + '/' + p.totalBatches); });
  rec('s08_autogroup_generate_revise', 'g01_generate_single=plan:' + describePlan(plan1) + '|progress:'
    + progress1.join(',') + '|reqCount:' + b1.text.requests.length + '|reqs:'
    + b1.text.requests.map((r: any) => describeRequestFull(r)).join('#'));

  // g02
  const books2 = [
    agBook(Models, 'u1', 'Alpha', 'Auth One', 'Intro A', 'k1'),
    agBook(Models, 'u2', 'Beta', '', 'Intro U2', '', ['G1']),
  ];
  const s2 = agSource(Models, books2, ['G1']);
  const b2 = await makeAutoGroupBundle(standardAutoPresets(AiModels), s2);
  b2.text.generateResponses.push('{"groups":[{"name":"G1","description":"d1","books":[{"id":"b1","reason":"r1"},{"id":"b2","reason":"r2"}]}],"ignoredBooks":[]}');
  const progress2: string[] = [];
  const plan2 = await b2.useCase.generate(s2, 'Sort these', agOptions(Models, false, true, true),
    (p: any): void => { progress2.push(p.currentBatch + '/' + p.totalBatches); });
  rec('s08_autogroup_generate_revise', 'g02_generate_deep_thinking=plan:' + describePlan(plan2)
    + '|progress:' + progress2.join(',') + '|reqs:'
    + b2.text.requests.map((r: any) => describeRequestFull(r)).join('#'));

  // g03
  const longBooks = [1, 2, 3, 4].map((i) => agBook(Models, 'u' + i, 'Book ' + i + ' ' + 'n'.repeat(200)));
  const s3 = agSource(Models, longBooks, ['Existing']);
  const tightPresets = new Map<string, any>();
  tightPresets.set(AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, makePreset(AiModels,
    AiModels.AiTaskType.BOOKSHELF_AUTO_GROUP, { promptTemplate: 'AUTO_GROUP_PROMPT', temperature: 0.7,
      maxOutputTokens: 500, contextWindow: 1500, modelMaxOutput: 0, maxInputChars: 10000 }));
  const b3 = await makeAutoGroupBundle(tightPresets, s3);
  b3.text.generateResponses.push('{"groups":[{"name":"GroupA","description":"d1","books":[{"id":"b1","reason":"r1"}]}],"ignoredBooks":[]}');
  b3.text.generateResponses.push('{"groups":[{"name":"GroupA","description":"d2","books":[{"id":"b2","reason":"r2"}]}],"ignoredBooks":[]}');
  b3.text.generateResponses.push('{"groups":[{"name":"GroupB","description":"d3","books":[{"id":"b3","reason":"r3"}]}],"ignoredBooks":[]}');
  b3.text.generateResponses.push('{"groups":[{"name":"GroupA","description":"d4","books":[{"id":"b4","reason":"r4"}]}],"ignoredBooks":[]}');
  const progress3: string[] = [];
  const plan3 = await b3.useCase.generate(s3, 'Group by genre', agOptions(Models, true, false, false),
    (p: any): void => { progress3.push(p.currentBatch + '/' + p.totalBatches); });
  rec('s08_autogroup_generate_revise', 'g03_generate_multi_batch=plan:' + describePlan(plan3)
    + '|progress:' + progress3.join(',') + '|reqCount:' + b3.text.requests.length + '|reqs:'
    + b3.text.requests.map((r: any) => describeRequest(r)).join('#'));

  // g04
  const b4 = await makeAutoGroupBundle(standardAutoPresets(AiModels), s1);
  b4.text.generateResponses.push('no json at all');
  const e4 = await runOrError(async () =>
    String(await b4.useCase.generate(s1, 'x', agOptions(Models, true, false, false))));
  rec('s08_autogroup_generate_revise', 'g04_parser_invalid=' + e4);

  // g05
  const b5 = await makeAutoGroupBundle(standardAutoPresets(AiModels), s1);
  b5.text.failGenerate = 'ai down';
  const e5 = await runOrError(async () =>
    String(await b5.useCase.generate(s1, 'x', agOptions(Models, true, false, false))));
  rec('s08_autogroup_generate_revise', 'g05_ai_failure=' + e5);

  // g06
  const books6 = [
    agBook(Models, 'u1', 'Alpha', 'Auth One', 'Intro A', 'k1'),
    agBook(Models, 'u2', 'Beta', 'Auth Two', '', ''),
    agBook(Models, 'u3', 'Gamma', 'Auth Three', '', 'k2'),
  ];
  const s6 = agSource(Models, books6, ['Fantasy', 'Existing']);
  const currentPlan = new Models.BookshelfAutoGroupPlan();
  const grp = new Models.BookshelfAutoGroupPlanGroup();
  grp.key = 'k0'; grp.name = 'Fantasy'; grp.description = 'dx'; grp.reuseExisting = false;
  const planBook = new Models.BookshelfAutoGroupPlanBook();
  planBook.bookUrl = 'u1'; planBook.name = 'Alpha'; planBook.author = 'Auth One';
  planBook.currentGroupNames = []; planBook.reason = 'r';
  grp.books = [planBook];
  const ignoredCurrent = new Models.BookshelfAutoGroupIgnoredBook();
  ignoredCurrent.bookUrl = 'u2'; ignoredCurrent.name = 'Beta'; ignoredCurrent.author = 'Auth Two';
  ignoredCurrent.reason = 'skip';
  currentPlan.groups = [grp];
  currentPlan.ignoredBooks = [ignoredCurrent];
  const b6 = await makeAutoGroupBundle(standardAutoPresets(AiModels), s6);
  b6.text.generateResponses.push('{"groups":[{"name":"Fantasy","description":"new d","books":[{"id":"b1","reason":"rr"}]}],"ignoredBooks":[]}');
  const progress6: string[] = [];
  const plan6 = await b6.useCase.revise(s6, currentPlan, '  Make it cleaner  ',
    agOptions(Models, true, false, false),
    (p: any): void => { progress6.push(p.currentBatch + '/' + p.totalBatches); });
  rec('s08_autogroup_generate_revise', 'g06_revise=plan:' + describePlan(plan6) + '|progress:'
    + progress6.join(',') + '|reqs:'
    + b6.text.requests.map((r: any) => describeRequestFull(r)).join('#'));

  // g07
  const e7 = await capture(() => b6.useCase.revise(s6, currentPlan, '   ', agOptions(Models, true, false, false)));
  rec('s08_autogroup_generate_revise', 'g07_revise_blank=' + e7);
}

async function main(): Promise<void> {
  await runCacheBookChapters();
  await runExportBookshelf();
  await runAiTextFactoryExecute();
  await runAiTextFactoryStreamStart();
  await runCleanExecute();
  await runCleanStreamStart();
  await runAutoGroupPreflight();
  await runAutoGroupGenerateRevise();
  const target = join(REPO, 'out', 'case', 'domain-b5', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({
    ok: true,
    scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, s: { scenario: string; pages: { text: string }[] }): number => n + s.pages.length, 0),
    target,
  }) + '\n');
}

await main();
