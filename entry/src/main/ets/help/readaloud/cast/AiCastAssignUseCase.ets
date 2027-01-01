import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BookCharacterProfile } from '../../../data/entities/BookCharacterProfile';
import { CastCharacter } from '../../../data/entities/CastCharacter';
import { CastCharacterDao } from '../../../data/dao/CastCharacterDao';
import { ChapterRoleAssignmentDao } from '../../../data/dao/ChapterRoleAssignmentDao';
import { BookKnowledgeDao } from '../../../data/dao/BookKnowledgeDao';
import { BookCastMemoryDao } from '../../../data/dao/BookCastMemoryDao';
import { BookChapterDao } from '../../../data/dao/BookChapterDao';
import { AiProfileGateway } from '../../../domain/gateway/AiProfileGateway';
import { AiTextGateway, AiStreamEvent, AiStreamListener } from '../../../domain/gateway/AiTextGateway';
import { AiGenerateRequest, AiMessage, AiMessageRole, AiModelConfig, AiGenerationParams, AiTaskType } from '../../../domain/model/AiModels';
import { AiReasoningLevel } from '../../../domain/model/AiModels';
import { AiCastRunState } from './AiCastPresetStore';
import { CastMarkers, CastQuoteTracker } from '../../../feature/reader/core/cast/CastMarkers';
import { CastSyntaxStore } from '../../../feature/reader/core/cast/CastSyntaxStore';
import { VoicePoolStore } from './VoicePoolStore';
import { CastVoicePicker } from './CastVoicePicker';
import { CastProfileMirror } from './CastProfileMirror';
import { CastAssignmentStore } from './CastAssignmentStore';
import { CastMemoryMirror } from './CastMemoryMirror';
import { AiCastPresetStore } from './AiCastPresetStore';
import { ChapterContentPort } from './CastAssignmentStore';
import { util } from '@kit.ArkTS';

/**
 * AiCastAssignUseCase —— 上游 help/readaloud/cast/AiCastAssignUseCase.kt（751 行）纯逻辑子集 + 构造注入。
 * AI 分配角色引擎：从指定章起批量识别对话说话人并写入分配。
 *
 * 口径（#565 卡 + lead 裁决）：纯逻辑子集（castChapterPlan/buildWindows/parseResponse/
 * writeAssignments/matchOrCreate/resolvePool/canonicalCastName/isPlaceholderName）+
 * appDb 跨 DAO 全部构造注入（同 rss-source-importer 惯例）+ ChapterContentPort 平台替身
 * （批 4 定义，复用）+ AiCastPresetStore 只 import（批 4 非 AI 面）。
 * BookHelp.getContent/ContentProcessor 深链不复制，走 ChapterContentPort。
 *
 * 形态差异：Kotlin Flow<AiStreamEvent> -> AiStreamListener 回调（批 4 同款）；
 * GSON/JsonParser -> JSON.parse；CancellationException -> Promise reject 传播；
 * 上游 resolvePreset/buildSystemPrompt（AI 面）-> SystemPromptPort 注入（返回 systemPrompt）。
 */

/** 平台替身：上游 AiCastPresetStore.resolvePreset + buildSystemPrompt（AI 面）的组合入口。 */
export interface CastSystemPromptPort {
  /** 返回本趟使用的 system prompt（预设要求 + 临时要求 + 固定输出契约）。 */
  buildSystemPrompt(presetId: string, temporaryInstruction: string): string;
  /** 返回本趟使用的模型配置；未配置返回 null（上游 error 口径）。 */
  resolveModel(): AiModelConfig | null;
}

/** 上游 AiCastStream：分配执行过程可实时展示的流式片段。 */
export class AiCastStream {
  readonly kind: string;
  readonly chapterTitle: string | null;
  readonly delta: string | null;

  constructor(kind: string, chapterTitle: string | null, delta: string | null) {
    this.kind = kind;
    this.chapterTitle = chapterTitle;
    this.delta = delta;
  }

  static chapterStart(chapterTitle: string): AiCastStream { return new AiCastStream('ChapterStart', chapterTitle, null); }
  static reasoning(delta: string): AiCastStream { return new AiCastStream('Reasoning', null, delta); }
  static answer(delta: string): AiCastStream { return new AiCastStream('Answer', null, delta); }
}

/** 上游 CastWindow（private class）：带锚标记的正文窗口。 */
export class CastWindow {
  excerpt: string = '';
  pending: number[] = [];
}

/** 上游 AiCastPayload.Character（@SerializedName 键保持上游字面量）。 */
export class AiCastPayloadCharacter {
  name: string = '';
  pool: string = '';
  aliases: string[] = [];
  last: number | null = null;
}

/** 上游 AiCastPayload.Speaker。 */
export class AiCastPayloadSpeaker {
  i: number = 0;
  name: string = '';
}

/** 上游 AiCastPayload.Request。 */
export class AiCastPayloadRequest {
  pools: string[] = [];
  characters: AiCastPayloadCharacter[] = [];
  scene: string = '';
  chapterTitle: string = '';
  contextBefore: string = '';
  contextAfter: string = '';
  excerpt: string = '';
  pending: number[] = [];
  previousSpeakers: AiCastPayloadSpeaker[] = [];
  bookMemory: string = '';
}

/** 上游 AiCastPayload.Assignment。 */
export class AiCastPayloadAssignment {
  i: number = 0;
  name: string = '';
  pool: string = '';
}

/** 上游 AiCastPayload.Response。 */
export class AiCastPayloadResponse {
  assignments: AiCastPayloadAssignment[] = [];
  memory: string | null = null;
}

/** 上游 ANCHOR_OPEN/CLOSE：`⟦序号⟧` 插在开引号之后。 */
const ANCHOR_OPEN: string = '⟦';
const ANCHOR_CLOSE: string = '⟧';

const EXCERPT_CHARS: number = 9000;
const MAX_PENDING: number = 120;
const PREVIOUS_SPEAKERS: number = 12;
const SCENE_CHARS: number = 200;
const SCENE_PARAGRAPHS: number = 4;
const CONTEXT_CHAPTER_CHARS: number = 800;
const MAX_PAYLOAD_ALIASES: number = 4;

/** 上游 PlaceholderNames：占位主名黑名单。 */
const PLACEHOLDER_NAMES: Set<string> = new Set([
  '我', '你', '您', '他', '她', '它', '咱', '俺', '本人', '自己', '人家', '别人',
  '旁白', '叙述者', '叙述', '作者', '读者', '主播', '系统', '无', '未知', '说话人',
]);

/** 上游 STATUS_ACTIVE（BookKnowledge.kt:39；产品实体无常量，字面量 + 锚）。 */
const STATUS_ACTIVE: number = 1;

export class AiCastAssignUseCase {
  private readonly aiProfileGateway: AiProfileGateway;
  private readonly aiTextGateway: AiTextGateway;
  private readonly castCharacterDao: CastCharacterDao;
  private readonly chapterRoleAssignmentDao: ChapterRoleAssignmentDao;
  private readonly bookKnowledgeDao: BookKnowledgeDao;
  private readonly bookCastMemoryDao: BookCastMemoryDao;
  private readonly bookChapterDao: BookChapterDao;
  private readonly voicePoolStore: VoicePoolStore;
  private readonly voicePicker: CastVoicePicker;
  private readonly profileMirror: CastProfileMirror;
  private readonly assignmentStore: CastAssignmentStore;
  private readonly memoryMirror: CastMemoryMirror;
  private readonly presetStore: AiCastPresetStore;
  private readonly contentPort: ChapterContentPort;
  private readonly promptPort: CastSystemPromptPort;

  constructor(aiProfileGateway: AiProfileGateway, aiTextGateway: AiTextGateway,
    castCharacterDao: CastCharacterDao, chapterRoleAssignmentDao: ChapterRoleAssignmentDao,
    bookKnowledgeDao: BookKnowledgeDao, bookCastMemoryDao: BookCastMemoryDao,
    bookChapterDao: BookChapterDao, voicePoolStore: VoicePoolStore, voicePicker: CastVoicePicker,
    profileMirror: CastProfileMirror, assignmentStore: CastAssignmentStore,
    memoryMirror: CastMemoryMirror, presetStore: AiCastPresetStore,
    contentPort: ChapterContentPort, promptPort: CastSystemPromptPort) {
    this.aiProfileGateway = aiProfileGateway;
    this.aiTextGateway = aiTextGateway;
    this.castCharacterDao = castCharacterDao;
    this.chapterRoleAssignmentDao = chapterRoleAssignmentDao;
    this.bookKnowledgeDao = bookKnowledgeDao;
    this.bookCastMemoryDao = bookCastMemoryDao;
    this.bookChapterDao = bookChapterDao;
    this.voicePoolStore = voicePoolStore;
    this.voicePicker = voicePicker;
    this.profileMirror = profileMirror;
    this.assignmentStore = assignmentStore;
    this.memoryMirror = memoryMirror;
    this.presetStore = presetStore;
    this.contentPort = contentPort;
    this.promptPort = promptPort;
  }

  /**
   * 上游 execute(...)：逐章跑分派。返回成功分配的章数。
   * 进度回调 (chapterIndex, chapterTitle, doneChapters, totalChapters, error?)。
   */
  async execute(book: Book, startChapter: number, chapterCount: number, reassign: boolean,
    presetId: string, temporaryInstruction: string, reasoningLevel: string,
    endChapter: number, onlyChapters: number[],
    onProgress: (chapterIndex: number, chapterTitle: string, doneChapters: number, totalChapters: number, error: string | null) => Promise<void>,
    onStream: (stream: AiCastStream) => Promise<void>): Promise<number> {
    const toc = await this.bookChapterDao.getChapterList(book.bookUrl);
    if (toc.length === 0) { throw new Error('目录为空'); }
    const plan = castChapterPlan(toc.length, startChapter, chapterCount, endChapter, onlyChapters);
    if (plan.length === 0) return 0;
    const total = plan.length;
    const pools = await this.voicePoolStore.enabledPoolNames();
    const systemPrompt = this.promptPort.buildSystemPrompt(presetId, temporaryInstruction);
    const failed: number[] = [];
    let assignedChapters = 0;
    for (let offset = 0; offset < plan.length; offset++) {
      const index = plan[offset];
      // 开跑前先记下「跑到这儿了」：取消后续跑位置已留好
      this.persistRunState(book.bookUrl, plan, index, failed);
      let chapterError: string | null = null;
      try {
        await this.assignChapter(book, toc, index, reassign, pools, systemPrompt, reasoningLevel, onStream);
      } catch (error) {
        chapterError = failureReason(error as Error);
      }
      if (chapterError === null) { assignedChapters += 1; } else { failed.push(index); }
      await onProgress(index, toc[index].title, offset + 1, total, chapterError);
    }
    // 整趟跑完：resume 归 NO_RESUME_CHAPTER，失败清单留给重试按钮
    this.persistRunState(book.bookUrl, plan, -1, failed);
    if (assignedChapters > 0) {
      const memory = await this.presetStore.memory(book.bookUrl);
      await this.memoryMirror.pruneStaleProfiles(book.bookUrl, memory);
    }
    return assignedChapters;
  }

  /** 上游 persistRunState(...)（private）：本次范围/停在第几章/失败清单写 prefs。 */
  private persistRunState(bookUrl: string, plan: number[], resumeChapter: number, failed: number[]): void {
    if (plan.length === 0) return;
    const state = new AiCastRunState();
    state.startChapter = plan[0];
    state.endChapter = plan[plan.length - 1];
    state.resumeChapter = resumeChapter;
    state.failedChapters = failed.slice();
    this.presetStore.saveCastRunState(bookUrl, state);

  }

  /**
   * 上游 assignChapter(...)（private）：单章分配。读正文 → 数锚点 → 切窗 → 逐窗请求 → 落库。
   * 正文经 ChapterContentPort（内容处理之后、标记注入之前的段落）。
   */
  private async assignChapter(book: Book, toc: BookChapter[], chapterIndex: number,
    reassign: boolean, pools: string[], systemPrompt: string, reasoningLevel: string,
    onStream: (stream: AiCastStream) => Promise<void>): Promise<void> {
    // isValidName 走标记语法，先装载用户配置的符号
    CastSyntaxStore.current();
    const chapter = toc[chapterIndex];
    const paragraphs = this.contentPort.anchorParagraphs(book.bookUrl, chapterIndex);
    if (paragraphs === null) { throw new Error('无法读取本章内容'); }
    // 与注入侧同规则数锚点：逐段喂同一字符流，tracker 章级共享
    const tracker = new CastQuoteTracker();
    const anchors: Array<Array<[number, number]>> = [];
    const thoughtOrdinals = new Set<number>();
    for (const paragraph of paragraphs) {
      const hits: Array<[number, number]> = [];
      for (let pos = 0; pos < paragraph.length; pos++) {
        const ch = paragraph.charAt(pos);
        if (tracker.feed(ch)) {
          hits.push([tracker.lastCastOrdinal, pos]);
          if (CastMarkers.SingleQuoteOpens.has(ch)) { thoughtOrdinals.add(tracker.lastCastOrdinal); }
        }
      }
      anchors.push(hits);
    }
    const windows = buildWindows(paragraphs, anchors);
    if (windows.length === 0) return;
    const preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.IDENTIFY_CHARACTERS);
    const fallback = preset !== null ? preset : await this.aiProfileGateway.getTaskPreset(AiTaskType.CHAT);
    if (fallback === null) { throw new Error('未配置 AI 模型，无法使用 AI 分配角色'); }
    await onStream(AiCastStream.chapterStart(chapter.title));
    // 场景头部取开头几段非空段落
    let scene = '';
    let sceneCount = 0;
    for (const paragraph of paragraphs) {
      if (paragraph.trim() !== '') {
        scene += (scene === '' ? '' : '\n') + paragraph.trim();
        sceneCount += 1;
        if (sceneCount >= SCENE_PARAGRAPHS || scene.length >= SCENE_CHARS) break;
      }
    }
    if (scene.length > SCENE_CHARS) { scene = scene.substring(0, SCENE_CHARS); }
    const contextBefore = this.chapterExcerpt(book, toc, chapterIndex - 1, false);
    const contextAfter = this.chapterExcerpt(book, toc, chapterIndex + 1, true);
    // 每个角色距上次说话过了多少章：两套 id 都建索引，先按 id 再按名字兜底
    const lastSeen = await this.chapterRoleAssignmentDao.getLastSeenBefore(book.bookUrl, chapterIndex);
    const lastSeenById = new Map<string, number>();
    const lastSeenByName = new Map<string, number>();
    for (const row of lastSeen) {
      const byId = lastSeenById.get(row.characterId);
      lastSeenById.set(row.characterId, Math.max(byId === undefined ? 0 : byId, row.lastChapterIndex));
      if (row.characterName !== '') {
        const byName = lastSeenByName.get(row.characterName);
        lastSeenByName.set(row.characterName, Math.max(byName === undefined ? 0 : byName, row.lastChapterIndex));
      }
    }
    if (reassign) {
      await this.chapterRoleAssignmentDao.deleteChapter(book.bookUrl, chapterIndex);
    }
    await this.assignmentStore.migrateLegacyProfiles(book.bookUrl);
    const known: CastCharacter[] = await this.castCharacterDao.getByBook(book.bookUrl);
    const profiles = await this.bookKnowledgeDao.getCharacterProfiles(book.bookUrl, 500);
    let memoryRow = await this.bookCastMemoryDao.get(book.bookUrl);
    let bookMemory = memoryRow !== null ? memoryRow.memory : '';
    let previousSpeakers: AiCastPayloadSpeaker[] = [];
    for (const window of windows) {
      const payload = new AiCastPayloadRequest();
      payload.pools = pools;
      payload.characters = known.filter((row) => !isPlaceholderName(row.name)).map((row) => {
        const item = new AiCastPayloadCharacter();
        item.name = row.name;
        item.pool = row.poolLabel;
        let profile: BookCharacterProfile | undefined = undefined;
        for (const p of profiles) { if (p.id === row.id) { profile = p; break; } }
        if (profile === undefined) { for (const p of profiles) { if (p.name === row.name) { profile = p; break; } } }
        item.aliases = profile === undefined ? [] : aliasNamesOfProfile(profile).filter((a: string) => a !== row.name).slice(0, MAX_PAYLOAD_ALIASES);
        const byId = lastSeenById.get(row.id);
        const byName = lastSeenByName.get(row.name);
        const seen = byId !== undefined ? byId : byName;
        item.last = seen !== undefined ? chapterIndex - seen : null;
        return item;
      });
      payload.scene = scene;
      payload.chapterTitle = chapter.title;
      payload.contextBefore = contextBefore;
      payload.contextAfter = contextAfter;
      payload.excerpt = window.excerpt;
      payload.pending = window.pending;
      payload.previousSpeakers = previousSpeakers;
      payload.bookMemory = bookMemory;
      const model = this.promptPort.resolveModel();
      if (model === null) { throw new Error('未配置 AI 模型，无法使用 AI 分配角色'); }
      const params = new AiGenerationParams(0, fallback.params.maxOutputTokens, fallback.params.topP,
        reasoningLevel !== AiReasoningLevel.AUTO ? reasoningLevel : fallback.params.reasoningLevel);
      const parsed = parseResponse(await this.streamChunk(model, params, systemPrompt, payload, onStream));
      // 书级记忆滚动更新：AI 返回非空 memory 才覆盖；群杂在存之前去掉
      const nextMemory = parsed.memory !== null ? this.memoryMirror.dropThrowawayExtras(parsed.memory) : '';
      if (nextMemory.trim() !== '') {
        await this.presetStore.setMemory(book.bookUrl, nextMemory, true, true);
        bookMemory = nextMemory;
      }
      const speakerOf = await this.writeAssignments(
        book.bookUrl, chapterIndex, window, parsed.assignments, pools, known, thoughtOrdinals, profiles);
      previousSpeakers = speakerOf.slice(Math.max(0, speakerOf.length - PREVIOUS_SPEAKERS));
    }
  }

  /** 上游 streamChunk(...)（private）：一块台词一次流式请求。 */
  private async streamChunk(model: AiModelConfig, params: AiGenerationParams, systemPrompt: string,
    payload: AiCastPayloadRequest, onStream: (stream: AiCastStream) => Promise<void>): Promise<string> {
    const userJson = JSON.stringify(payload);
    const request = new AiGenerateRequest(model, [
      new AiMessage(AiMessageRole.SYSTEM, systemPrompt),
      new AiMessage(AiMessageRole.USER, userJson),
    ], params);
    let answer = '';
    await new Promise<void>((resolve, reject) => {
      const listener = new AiStreamListener();
      listener.onEvent = (event: AiStreamEvent) => {
        if (event.kind === 'Reasoning') {
          const reasoningEvent = event as import('../../../domain/gateway/AiTextGateway').AiStreamEventReasoning;
          void onStream(AiCastStream.reasoning(reasoningEvent.text));
        } else if (event.kind === 'Content') {
          const contentEvent = event as import('../../../domain/gateway/AiTextGateway').AiStreamEventContent;
          answer += contentEvent.text;
          void onStream(AiCastStream.answer(contentEvent.text));
        }
      };
      listener.onError = (error: Error) => { reject(new Error('AI 调用失败：' + failureReason(error))); };
      listener.onComplete = () => { resolve(); };
      this.aiTextGateway.generateStream(request, listener).catch((error: Error) => {
        reject(new Error('AI 调用失败：' + failureReason(error)));
      });
    });
    if (answer.length === 0) { throw new Error('AI 没有返回任何内容（连接被中断或服务商空回）'); }
    return answer;
  }

  /** 上游 writeAssignments(...)（private）：只认本窗锚点；模型没给的句子一律留空。 */
  private async writeAssignments(bookUrl: string, chapterIndex: number, window: CastWindow,
    assignments: AiCastPayloadAssignment[], pools: string[], known: CastCharacter[],
    thoughtOrdinals: Set<number>, profiles: BookCharacterProfile[]): Promise<AiCastPayloadSpeaker[]> {
    const pending = new Set<number>(window.pending);
    const byOrdinal = new Map<number, AiCastPayloadAssignment>();
    for (const answer of assignments) {
      if (pending.has(answer.i)) { byOrdinal.set(answer.i, answer); }
    }
    const speakers: AiCastPayloadSpeaker[] = [];
    for (const ordinal of window.pending) {
      const answer = byOrdinal.get(ordinal);
      if (answer === undefined) continue;
      const raw = answer.name.trim();
      if (raw === '' || !CastMarkers.isValidName(raw) || isPlaceholderName(raw)) continue;
      const name = raw.substring(0, 24);
      // 池只给全新角色挑；已有角色一律原样复用
      const pool = this.resolvePool(answer.pool, pools, known);
      let character = await this.matchOrCreate(bookUrl, name, pool, known, profiles);
      if (character.poolLabel === '' && pool !== '') {
        // 档案里池为空时补上；非空一律不改，改了就等于换声音
        const copy = character.copy();
        copy.poolLabel = pool;
        copy.updatedAt = Date.now();
        await this.castCharacterDao.update(copy);
        await this.profileMirror.ensure(copy);
        character = copy;
      }
      // 音色由本地按池补（不联网、不猜），AI 永远没有改音色的权力
      if (character.voiceId === '') {
        character = await this.voicePicker.ensureVoice(character);
      }
      const knownIndex = known.findIndex((row) => row.id === character.id);
      if (knownIndex >= 0) { known[knownIndex] = character; } else { known.push(character); }
      await this.assignmentStore.assign(
        bookUrl, chapterIndex, ordinal, character.id, character.name, character.poolLabel, '', thoughtOrdinals.has(ordinal));
      const speaker = new AiCastPayloadSpeaker();
      speaker.i = ordinal;
      speaker.name = character.name;
      speakers.push(speaker);
    }
    return speakers;
  }

  /** 上游 matchOrCreate(...)（private）：命中原样复用；只有本书没出现过的名字才新建。 */
  private async matchOrCreate(bookUrl: string, name: string, pool: string,
    characters: CastCharacter[], profiles: BookCharacterProfile[]): Promise<CastCharacter> {
    const main = canonicalCastName(name, characters, profiles);
    if (main !== null) {
      for (const row of characters) { if (row.name === main) return row; }
    }
    const created = new CastCharacter();
    created.id = util.generateRandomUUID(true);
    created.bookUrl = bookUrl;
    created.name = name;
    created.poolLabel = pool;
    const inserted = await this.castCharacterDao.insertIgnore(created);
    await this.profileMirror.ensure(created);
    if (inserted > 0 && profiles.every((p) => p.name !== name)) {
      await this.presetStore.recordAiCreatedProfile(bookUrl, created.id);
    }
    return created;
  }

  /**
   * 上游 resolvePool(raw, pools, characters)（private）：AI 池名 → 启用池真实名字。
   * 优先级：精确 > 规范化 > 唯一包含 > 本书用得最少的启用池（并列按列表顺序）。
   */
  private resolvePool(raw: string, pools: string[], characters: CastCharacter[]): string {
    if (pools.length === 0) return '';
    const candidate = raw.trim();
    for (const pool of pools) { if (pool === candidate) return pool; }
    const normalized = normalizePoolName(candidate);
    if (normalized !== '') {
      for (const pool of pools) { if (normalizePoolName(pool) === normalized) return pool; }
      const contains = pools.filter((pool: string) => {
        const name = normalizePoolName(pool);
        return name !== '' && (name.includes(normalized) || normalized.includes(name));
      });
      if (contains.length === 1) return contains[0];
    }
    const usage = new Map<string, number>();
    for (const row of characters) { usage.set(row.poolLabel, (usage.get(row.poolLabel) ?? 0) + 1); }
    let best = pools[0];
    let bestCount = Number.MAX_VALUE;
    for (const pool of pools) {
      const count = usage.get(pool) ?? 0;
      if (count < bestCount) { bestCount = count; best = pool; }
    }
    return best;
  }

  /** 上游 chapterExcerpt(toc, book, index, leading)（private）：相邻章节选（800 字）。 */
  private chapterExcerpt(book: Book, toc: BookChapter[], index: number, leading: boolean): string {
    if (index < 0 || index > toc.length - 1) return '';
    try {
      const paragraphs = this.contentPort.anchorParagraphs(book.bookUrl, index);
      if (paragraphs === null) return '';
      const text = paragraphs.join('\\n')
      return leading ? text.substring(0, CONTEXT_CHAPTER_CHARS)
        : text.substring(Math.max(0, text.length - CONTEXT_CHAPTER_CHARS));
    } catch (error) {
      return '';
    }
  }
}

// ---- 模块级纯函数（上游 private/internal fun 直转） ----

/** 上游 castChapterPlan(...)（internal）：0 基升序去重、夹回目录范围。 */
export function castChapterPlan(tocSize: number, startChapter: number, requestedCount: number,
  endChapter: number, onlyChapters: number[]): number[] {
  if (tocSize <= 0) return [];
  const last = tocSize - 1;
  if (onlyChapters.length > 0) {
    const filtered = onlyChapters.filter((index: number) => index >= 0 && index <= last);
    return Array.from(new Set<number>(filtered)).sort((a: number, b: number) => a - b);
  }
  const start = Math.min(Math.max(startChapter, 0), last);
  const end = Math.min(Math.max(endChapter >= 0 ? endChapter : start + requestedCount - 1, start), last);
  const out: number[] = [];
  for (let index = start; index <= end; index++) out.push(index);
  return out;
}

/** 上游 canonicalCastName(...)（internal）：AI 称呼归并到本书主名；归不到 null。 */
export function canonicalCastName(name: string, characters: CastCharacter[],
  profiles: BookCharacterProfile[]): string | null {
  let byName: CastCharacter | null = null;
  for (const row of characters) { if (row.name === name) { byName = row; break; } }
  let anchor: BookCharacterProfile | null = null;
  for (const profile of profiles) {
    if (profile.status === STATUS_ACTIVE && (profile.name === name || aliasNamesOfProfile(profile).includes(name))) {
      anchor = profile;
      break;
    }
  }
  if (anchor === null) return byName !== null ? byName.name : null;
  let resolved: CastCharacter | null = null;
  for (const row of characters) { if (row.id === anchor.id) { resolved = row; break; } }
  if (resolved === null) { for (const row of characters) { if (row.name === anchor.name) { resolved = row; break; } } }
  const chosen = resolved !== null ? resolved : byName;
  return chosen !== null ? chosen.name : null;
}

/** 上游 aliasNames()（internal 扩展函数）：档案别名 JSON；读坏当空。 */
export function aliasNamesOfProfile(profile: BookCharacterProfile): string[] {
  try {
    const parsed = JSON.parse(profile.aliasesJson) as Object;
    if (!Array.isArray(parsed)) return [];
    const items = parsed as Object[];
    const out: string[] = [];
    for (const item of items) {
      if (typeof item === 'string') {
        out.push((item as string).trim());
      }
    }
    return out;
  } catch (error) {
    return [];
  }
}

/** 上游 failureReason(error)（internal）：异常 → 给用户看的一句话原因。 */
export function failureReason(error: Error): string {
  const message = (error as Error).message;
  return message !== undefined && message !== null && message !== '' ? message : (error.name || 'Error');
}

/** 上游 isPlaceholderName(name)（private）：代词与叙述称谓 + 纯数字。 */
export function isPlaceholderName(name: string): boolean {
  const trimmed = name.trim();
  return PLACEHOLDER_NAMES.has(trimmed) || /^-?\d+$/.test(trimmed);
}

/** 上游 normalizePoolName(name)（private）：只留字母数字折半角小写（全角 → 半角 -0xFEE0）。 */
export function normalizePoolName(name: string): string {
  let out = '';
  for (const ch of name) {
    const code = ch.codePointAt(0) ?? 0;
    let folded = ch;
    if (code >= 0xFF01 && code <= 0xFF5E) { folded = String.fromCharCode(code - 0xFEE0); }
    const isAlnumLatin = /[a-zA-Z0-9]/.test(folded);
    const isCJK = code >= 0x4E00 && code <= 0x9FFF;
    const isKana = code >= 0x3040 && code <= 0x30FF;
    const isHangul = code >= 0xAC00 && code <= 0xD7AF;
    if (isAlnumLatin) { out += folded.toLowerCase(); }
    else if (isCJK || isKana || isHangul) { out += folded; }
  }
  return out;
}

/** 上游 buildWindows(paragraphs, anchors)（private）：连续带锚正文窗口。 */
export function buildWindows(paragraphs: string[], anchors: Array<Array<[number, number]>>): CastWindow[] {
  const lines: string[] = [];
  const lineOrdinals: number[][] = [];
  for (let paragraphIndex = 0; paragraphIndex < anchors.length; paragraphIndex++) {
    const paragraph = paragraphs[paragraphIndex];
    if (paragraph.trim() === '') continue;
    const hits = anchors[paragraphIndex];
    if (hits.length === 0) {
      lines.push(paragraph.trim());
      lineOrdinals.push([]);
      continue;
    }
    const startByPos = new Map<number, number>();
    for (const pair of hits) { startByPos.set(pair[1], pair[0]); }
    let sb = '';
    const ids: number[] = [];
    for (let position = 0; position < paragraph.length; position++) {
      sb += paragraph.charAt(position);
      const ordinal = startByPos.get(position);
      if (ordinal !== undefined) {
        sb += ANCHOR_OPEN + String(ordinal) + ANCHOR_CLOSE;
        ids.push(ordinal);
      }
    }
    lines.push(sb);
    lineOrdinals.push(ids);
  }
  const windows: CastWindow[] = [];
  let from = 0;
  let chars = 0;
  let pending = 0;
  for (let index = 0; index < lines.length; index++) {
    const length = lines[index].length + 1;
    const midRun = pending > 0 && index > from &&
      lineOrdinals[index].length > 0 && lineOrdinals[index - 1].length > 0;
    if ((chars + length > EXCERPT_CHARS || pending >= MAX_PENDING) && !midRun) {
      if (pending > 0) windows.push(windowOf(lines, lineOrdinals, from, index));
      from = index;
      chars = 0;
      pending = 0;
    }
    chars += length;
    pending += lineOrdinals[index].length;
  }
  if (pending > 0) windows.push(windowOf(lines, lineOrdinals, from, lines.length));
  return windows;
}

/** 上游 windowOf(lines, lineOrdinals, from, to)（private）。 */
function windowOf(lines: string[], lineOrdinals: number[][], from: number, to: number): CastWindow {
  const window = new CastWindow();
  window.excerpt = lines.slice(from, to).join('\n');
  window.pending = [];
  for (let index = from; index < to; index++) {
    for (const ordinal of lineOrdinals[index]) { window.pending.push(ordinal); }
  }
  return window;
}

/** 上游 parseResponse(raw)（private）：提取最外层 JSON 的 assignments + memory。 */
export function parseResponse(raw: string): AiCastPayloadResponse {
  const start = raw.indexOf('{');
  const end = raw.lastIndexOf('}');
  if (start < 0 || end <= start) { throw new Error('AI 的回复里读不出 JSON（被截断或换了格式）'); }
  try {
    const root = JSON.parse(raw.substring(start, end + 1)) as Record<string, Object>;
    const response = new AiCastPayloadResponse();
    const assignmentList = root['assignments'];
    if (Array.isArray(assignmentList)) {
      for (const element of assignmentList as Record<string, Object>[]) {
        const item = new AiCastPayloadAssignment();
        item.i = Number(element['i'] ?? 0);
        item.name = String(element['name'] ?? '');
        item.pool = String(element['pool'] ?? '');
        response.assignments.push(item);
      }
    }
    const memory = root['memory'];
    if (typeof memory === 'string') { response.memory = memory; }
    return response;
  } catch (error) {
    throw new Error('AI 返回的 JSON 读不出来：' + failureReason(error as Error));
  }
}
