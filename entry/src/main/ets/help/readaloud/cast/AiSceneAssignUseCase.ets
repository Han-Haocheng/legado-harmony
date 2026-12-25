import { Book } from '../../../data/entities/Book';
import { BookChapter } from '../../../data/entities/BookChapter';
import { BgmSceneMark } from '../../../data/entities/BgmSceneMark';
import { BgmSceneDao } from '../../../data/dao/BgmSceneDao';
import { BookChapterDao } from '../../../data/dao/BookChapterDao';
import { AiProfileGateway } from '../../../domain/gateway/AiProfileGateway';
import { AiTextGateway, AiStreamEvent, AiStreamListener } from '../../../domain/gateway/AiTextGateway';
import { AiGenerateRequest, AiMessage, AiMessageRole, AiGenerationParams, AiTaskType, AiReasoningLevel } from '../../../domain/model/AiModels';
import { CastSyntaxStore } from '../../../feature/reader/core/cast/CastSyntaxStore';
import { AiCastStream, castChapterPlan, failureReason } from './AiCastAssignUseCase';
import { ChapterContentPort } from './CastAssignmentStore';
import { AiCastPresetStore } from './AiCastPresetStore';

/**
 * AiSceneAssignUseCase —— 上游 help/readaloud/cast/AiSceneAssignUseCase.kt（279 行）纯逻辑子集 + 构造注入。
 * AI 分配背景音乐场景：按正文情绪/场景转折在若干段落上换背景音乐池。
 *
 * 与 AI 分配角色同一套走法（castChapterPlan/逐章请求/流式回显），差别两点：
 * 1. 锚点是段落序号（不是开引号序号）；
 * 2. 池名只认传入的启用池列表，认不出来就丢弃这条（宁可没音乐，不放错音乐）。
 *
 * 口径（#565 卡）：appDb 走构造注入（BgmSceneDao/BookChapterDao）+ ChapterContentPort
 * 平台替身（批 4 定义复用）+ AiCastPresetStore 只 import。上游 BgmSceneStore.deep 链
 * （paragraphTexts 的 ReaderChapterSourceParser.parse + scenePrompt）不复制——
 * 段落序号 = ChapterContentPort 返回数组的下标（偏差登记 case README）；
 * systemPrompt 走 SceneSystemPromptPort 注入。
 *
 * 降频决策矩阵（golden 面）：精确/规范化池解析 → 同池连续跳过 → MIN_SCENE_GAP 间隔钳制 →
 * 跨块 lastKeptPool 不重置 → 上一章末尾池兜底。
 */

/** 平台替身：上游 AiCastPresetStore.scenePrompt()（AI 面 prompt 组装）。 */
export interface SceneSystemPromptPort {
  scenePrompt(): string;
}

/** 上游 AiScenePayload.Paragraph。 */
export class AiScenePayloadParagraph {
  i: number = 0;
  text: string = '';
}

/** 上游 AiScenePayload.Request。 */
export class AiScenePayloadRequest {
  pools: string[] = [];
  chapterTitle: string = '';
  previousPool: string = '';
  contextBefore: string = '';
  paragraphs: AiScenePayloadParagraph[] = [];
  contextAfter: string = '';
}

/** 上游 AiScenePayload.Scene。 */
export class AiScenePayloadScene {
  i: number = 0;
  pool: string = '';
}

const MAX_PARAGRAPHS: number = 400;
const PARAGRAPH_CHARS: number = 120;
/** 两次换曲之间最少隔多少段（代码兜底钳制，改提示词不改变这里）。 */
const MIN_SCENE_GAP: number = 10;
const EXCERPT_TAIL: number = 600;

export class AiSceneAssignUseCase {
  private readonly aiProfileGateway: AiProfileGateway;
  private readonly aiTextGateway: AiTextGateway;
  private readonly bgmSceneDao: BgmSceneDao;
  private readonly bookChapterDao: BookChapterDao;
  private readonly presetStore: AiCastPresetStore;
  private readonly contentPort: ChapterContentPort;
  private readonly promptPort: SceneSystemPromptPort;

  constructor(aiProfileGateway: AiProfileGateway, aiTextGateway: AiTextGateway,
    bgmSceneDao: BgmSceneDao, bookChapterDao: BookChapterDao, presetStore: AiCastPresetStore,
    contentPort: ChapterContentPort, promptPort: SceneSystemPromptPort) {
    this.aiProfileGateway = aiProfileGateway;
    this.aiTextGateway = aiTextGateway;
    this.bgmSceneDao = bgmSceneDao;
    this.bookChapterDao = bookChapterDao;
    this.presetStore = presetStore;
    this.contentPort = contentPort;
    this.promptPort = promptPort;
  }

  /** 上游 execute(...)：逐章跑场景分派。返回写了场景标记的章数。 */
  async execute(book: Book, startChapter: number, chapterCount: number, reassign: boolean,
    reasoningLevel: string, endChapter: number, onlyChapters: number[],
    pools: string[],
    onProgress: (chapterIndex: number, chapterTitle: string, doneChapters: number, totalChapters: number, error: string | null) => Promise<void>,
    onStream: (stream: AiCastStream) => Promise<void>): Promise<number> {
    const toc = await this.bookChapterDao.getChapterList(book.bookUrl);
    if (toc.length === 0) { throw new Error('目录为空'); }
    const plan = castChapterPlan(toc.length, startChapter, chapterCount, endChapter, onlyChapters);
    if (plan.length === 0) return 0;
    const total = plan.length;
    if (pools.length === 0) { throw new Error('还没有可用的背景音乐池，请先在背景音乐池里创建'); }
    let written = 0;
    for (let offset = 0; offset < plan.length; offset++) {
      const index = plan[offset];
      let chapterError: string | null = null;
      try {
        await this.assignChapter(book, toc, index, reassign, pools, reasoningLevel, onStream);
      } catch (error) {
        chapterError = failureReason(error as Error);
      }
      if (chapterError === null) { written += 1; }
      await onProgress(index, toc[index].title, offset + 1, total, chapterError);
    }
    return written;
  }
  /** 上游 assignChapter(...)（private）：单章场景分派。 */
  private async assignChapter(book: Book, toc: BookChapter[], chapterIndex: number,
    reassign: boolean, pools: string[], reasoningLevel: string,
    onStream: (stream: AiCastStream) => Promise<void>): Promise<void> {
    CastSyntaxStore.current();
    const chapter = toc[chapterIndex];
    const paragraphs = this.contentPort.anchorParagraphs(book.bookUrl, chapterIndex);
    if (paragraphs === null) { throw new Error('无法读取本章内容'); }
    // 段落序号 = 处理后段落数组下标（上游 BgmSceneStore.paragraphTexts 深链的 Port 投影，偏差登记）
    const rows: Array<[number, string]> = [];
    for (let ordinal = 0; ordinal < paragraphs.length; ordinal++) {
      const text = paragraphs[ordinal].trim();
      if (text !== '') { rows.push([ordinal, text]); }
    }
    if (rows.length === 0) return;
    const preset = await this.aiProfileGateway.getTaskPreset(AiTaskType.IDENTIFY_CHARACTERS);
    const fallback = preset !== null ? preset : await this.aiProfileGateway.getTaskPreset(AiTaskType.CHAT);
    if (fallback === null) { throw new Error('未配置 AI 模型，无法使用 AI 分配场景'); }
    // 提示词取一次，回显与发送用同一份
    const systemPrompt = this.promptPort.scenePrompt();
    const params = new AiGenerationParams(0, fallback.params.maxOutputTokens, fallback.params.topP,
      reasoningLevel !== AiReasoningLevel.AUTO ? reasoningLevel : fallback.params.reasoningLevel);
    await onStream(AiCastStream.chapterStart(chapter.title));
    // 重分配 = 先把本章原有的段前场景清空（清空要在「这次有没有结果」之前）
    if (reassign) {
      await this.bgmSceneDao.deleteChapter(book.bookUrl, chapterIndex);
      this.bumpVersion();
    }
    // 降频游标：上一条留下的池与它的段序号。跨块不重置，否则每块开头都算「刚换过池」
    let lastKeptPool: string | null = null;
    let lastKeptOrdinal = -1;
    // 整章分块送完：超出单块容量的正文也要送出，不落掉后半章
    for (let chunkStart = 0; chunkStart < rows.length; chunkStart += MAX_PARAGRAPHS) {
      const chunk = rows.slice(chunkStart, chunkStart + MAX_PARAGRAPHS);
      // 起点池：上一块末尾在用的池，没有才回头看上一章末尾在用的
      let previousPool = '';
      if (lastKeptPool !== null) {
        previousPool = lastKeptPool;
      } else if (chapterIndex > 0) {
        const prevMarks = await this.bgmSceneDao.getChapter(book.bookUrl, chapterIndex - 1);
        for (let i = prevMarks.length - 1; i >= 0; i--) {
          if (prevMarks[i].poolName !== '') { previousPool = prevMarks[i].poolName; break; }
        }
      }
      const payload = new AiScenePayloadRequest();
      payload.pools = pools;
      payload.chapterTitle = chapter.title;
      payload.previousPool = previousPool;
      payload.contextBefore = this.chapterExcerpt(book, toc, chapterIndex - 1, true);
      for (const pair of chunk) {
        const item = new AiScenePayloadParagraph();
        item.i = pair[0];
        item.text = pair[1].substring(0, PARAGRAPH_CHARS);
        payload.paragraphs.push(item);
      }
      payload.contextAfter = this.chapterExcerpt(book, toc, chapterIndex + 1, false);
      const userJson = JSON.stringify(payload);
      const request = new AiGenerateRequest(fallback.model, [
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
      // 只认真正送出去的那一段段号：模型串到别块的序号一律丢
      const valid = new Set<number>();
      for (const pair of chunk) { valid.add(pair[0]); }
      for (const item of parseSceneResponse(answer)) {
        if (!valid.has(item.i)) continue;
        const pool = resolveScenePool(item.pool, pools);
        if (pool === null) continue;
        // 同池连续两条 = 根本没切换
        if (pool === lastKeptPool) continue;
        // 切得太密的一律丢掉：间隔由代码兜底而不是指望提示词
        if (lastKeptPool !== null && item.i - lastKeptOrdinal < MIN_SCENE_GAP) continue;
        const mark = new BgmSceneMark();
        mark.bookUrl = book.bookUrl;
        mark.chapterIndex = chapterIndex;
        mark.paragraphOrdinal = item.i;
        mark.poolName = pool;
        mark.trackName = '';
        await this.bgmSceneDao.put(mark);
        this.bumpVersion();
        lastKeptPool = pool;
        lastKeptOrdinal = item.i;
      }
    }
  }

  /** 上游 resolvePool(raw, pools)（private）：精确 → 规范化；都不中丢弃（返回 null）。 */
  private resolvePool2(raw: string, pools: string[]): string | null {
    const candidate = raw.trim();
    if (candidate === '') return null;
    for (const pool of pools) { if (pool === candidate) return pool; }
    const normalized = foldPoolName(candidate);
    if (normalized === '') return null;
    for (const pool of pools) { if (foldPoolName(pool) === normalized) return pool; }
    const contains = pools.filter((pool: string) => {
      const name = foldPoolName(pool);
      return name.includes(normalized) || normalized.includes(name);
    });
    return contains.length === 1 ? contains[0] : null;
  }

  /** 上游 chapterExcerpt(toc, book, index, tail)（private）：相邻章 600 字节选（Port 投影）。 */
  private chapterExcerpt(book: Book, toc: BookChapter[], index: number, tail: boolean): string {
    if (index < 0 || index > toc.length - 1) return '';
    try {
      const paragraphs = this.contentPort.anchorParagraphs(book.bookUrl, index);
      if (paragraphs === null) return '';
      const text = paragraphs.join('\n');
      return tail ? text.substring(Math.max(0, text.length - EXCERPT_TAIL)) : text.substring(0, EXCERPT_TAIL);
    } catch (error) {
      return '';
    }
  }

  private version: number = 0;

  /** 上游 BgmSceneStore version 语义：每次写入自增（朗读侧据此判断手上的还是不是新的）。 */
  private bumpVersion(): void {
    this.version += 1;
  }

  /** 场景标记版本读数（case 断言用；产品接线侧经它发现「用户刚改过这一段」）。 */
  sceneVersion(): number {
    return this.version;
  }
}

/** 上游 resolvePool(raw, pools)（private → 模块级）：精确 → fold 规范化 → 唯一包含。 */
export function resolveScenePool(raw: string, pools: string[]): string | null {
  const candidate = raw.trim();
  if (candidate === '') return null;
  for (const pool of pools) { if (pool === candidate) return pool; }
  const normalized = foldPoolName(candidate);
  if (normalized === '') return null;
  for (const pool of pools) { if (foldPoolName(pool) === normalized) return pool; }
  const contains = pools.filter((pool: string) => {
    const name = foldPoolName(pool);
    return name.includes(normalized) || normalized.includes(name);
  });
  return contains.length === 1 ? contains[0] : null;
}

/** 上游 fold(name)（private）：全角折半角 + 只留字母数字小写。 */
export function foldPoolName(name: string): string {
  let out = '';
  for (const ch of name) {
    const code = ch.codePointAt(0) ?? 0;
    let folded = ch;
    if (code >= 0xFF01 && code <= 0xFF5E) { folded = String.fromCharCode(code - 0xFEE0); }
    if (/[a-zA-Z0-9]/.test(folded)) { out += folded.toLowerCase(); }
    else {
      const code2 = folded.codePointAt(0) ?? 0;
      const isCJK = code2 >= 0x4E00 && code2 <= 0x9FFF;
      const isKana = code2 >= 0x3040 && code2 <= 0x30FF;
      const isHangul = code2 >= 0xAC00 && code2 <= 0xD7AF;
      if (isCJK || isKana || isHangul) { out += folded; }
    }
  }
  return out;
}

/** 上游 parseResponse(raw)（private）：scenes 数组；解析失败给空列表（一章失败不影响后面的章）。 */
export function parseSceneResponse(raw: string): AiScenePayloadScene[] {
  const start = raw.indexOf('{');
  const end = raw.lastIndexOf('}');
  if (start < 0 || end <= start) return [];
  try {
    const root = JSON.parse(raw.substring(start, end + 1)) as Record<string, Object>;
    const scenes: AiScenePayloadScene[] = [];
    const list = root['scenes'];
    if (Array.isArray(list)) {
      for (const element of list as Record<string, Object>[]) {
        const item = new AiScenePayloadScene();
        item.i = Number(element['i'] ?? 0);
        item.pool = String(element['pool'] ?? '');
        scenes.push(item);
      }
    }
    return scenes;
  } catch (error) {
    return [];
  }
}
