import { Logger } from '../../../utils/AppLog';

/**
 * AiCastProgress —— 上游 help/readaloud/cast/AiCastProgress.kt（95 行，object + StateFlow）逐项复刻。
 * AI 分配角色的共享进度状态（help 层，非 DAO）。
 *
 * 形态差异：Kotlin MutableStateFlow -> 监听者列表 + 不可变快照类（ArkTS 无 Flow；
 * collectAsState 的 UI 面在接线卡经 listener 桥接）；update(transform) -> snapshotAndSubscribe。
 */

const MAX_TRANSCRIPT_CHARS: number = 4000;
const MAX_REQUEST_CHARS: number = 24000;

/** 上游 State：一次分配的完整进度快照。 */
export class AiCastProgressState {
  running: boolean = false;
  chapterTitle: string = '';
  done: number = 0;
  total: number = 0;
  lastError: string | null = null;
  /** 完成收尾消息（null = 无）。 */
  finishedMessage: string | null = null;
  /** 当前章 AI 思考过程的最新一段（模型未返回思考时为空）。 */
  reasoning: string = '';
  /** reasoning 之前被折叠掉的字数。 */
  reasoningFolded: number = 0;
  /** 本章思考耗时（秒），0 = 还在想或没量到。 */
  reasoningSeconds: number = 0;
  /** reasoningSeconds 的起点（本章第一个思考 token 的时间戳，0 = 本章还没有思考）。 */
  reasoningStartedAt: number = 0;
  /** 当前章 AI 回答正文，逐字累加。 */
  answer: string = '';
  /** answer 之前被折叠掉的字数。 */
  answerFolded: number = 0;
  /** 最近一次请求的原文（系统提示词 + 用户 JSON）。 */
  request: string = '';
  /** 本次跑失败的章号（0 基，与 chapter_role_assignments.chapterIndex 同一口径）。 */
  failedChapters: number[] = [];
  /** 失败明细：每行「第 N 章《章名》：原因」。 */
  failureText: string = '';

  /** 上游 data class copy() 的投影：全字段浅拷贝（failedChapters 引用保持，同 Kotlin 浅拷贝）。 */
  copy(): AiCastProgressState {
    const out = new AiCastProgressState();
    out.running = this.running;
    out.chapterTitle = this.chapterTitle;
    out.done = this.done;
    out.total = this.total;
    out.lastError = this.lastError;
    out.finishedMessage = this.finishedMessage;
    out.reasoning = this.reasoning;
    out.reasoningFolded = this.reasoningFolded;
    out.reasoningSeconds = this.reasoningSeconds;
    out.reasoningStartedAt = this.reasoningStartedAt;
    out.answer = this.answer;
    out.answerFolded = this.answerFolded;
    out.request = this.request;
    out.failedChapters = this.failedChapters;
    out.failureText = this.failureText;
    return out;
  }
}

export class AiCastProgress {
  private currentState: AiCastProgressState = new AiCastProgressState();
  private listeners: Array<(state: AiCastProgressState) => void> = [];

  /** 上游 state: StateFlow 的投影——返回当前快照。 */
  get state(): AiCastProgressState {
    return this.currentState;
  }

  /** UI 桥接：订阅状态变化（collectAsState 的投影）；返回取消订阅函数。 */
  subscribe(listener: (state: AiCastProgressState) => void): () => void {
    this.listeners.push(listener);
    listener(this.currentState);
    return () => {
      const i = this.listeners.indexOf(listener);
      if (i >= 0) { this.listeners.splice(i, 1); }
    };
  }

  /** 上游 update(transform)：写入并广播。 */
  update(transform: (state: AiCastProgressState) => AiCastProgressState): void {
    this.currentState = transform(this.currentState);
    for (const listener of this.listeners) { listener(this.currentState); }
  }

  /**
   * 上游 append(current, folded, delta)：追加流式文本；超出窗口丢最旧的，
   * 返回 [窗口内容, 累计折叠字数]。
   */
  static append(current: string, folded: number, delta: string): [string, number] {
    const merged = current + delta;
    if (merged.length <= MAX_TRANSCRIPT_CHARS) { return [merged, folded]; }
    return [merged.substring(merged.length - MAX_TRANSCRIPT_CHARS), folded + (merged.length - MAX_TRANSCRIPT_CHARS)];
  }

  /** 上游 setRequest(systemPrompt, userJson)：记最近一次请求原文，超长末尾标注截断。 */
  setRequest(systemPrompt: string, userJson: string): void {
    this.update((state) => {
      const text = '【系统提示词 ' + systemPrompt.length + ' 字】\n' + systemPrompt + '\n\n' +
        '【用户 JSON ' + userJson.length + ' 字】\n' + userJson;
      const request = text.length <= MAX_REQUEST_CHARS ? text
        : text.substring(0, MAX_REQUEST_CHARS) + '\n…（共 ' + text.length + ' 字，已截断）';
      const next = state.copy();
      next.request = request;
      return next;
    });
  }

  /** 上游 reset()。 */
  reset(): void {
    this.currentState = new AiCastProgressState();
    for (const listener of this.listeners) { listener(this.currentState); }
    Logger.info('AiCastProgress.reset');
  }
}