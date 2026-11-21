/**
 * HTTP TTS 每源合成并发配额（每个进程共用一份）。
 *
 * 上游对照：help/readaloud/playback/HttpTtsSynthesisLimiter.kt（40 行）。
 * 上游语义（注释照抄）：配额持续到响应流被消费/关闭，不能在收到响应头时释放。
 *
 * 平台边界：上游用 MutableStateFlow 做等待/唤醒；ArkTS 侧用等待队列 + 计数，等价于
 * 「active < limit 才放行，否则排队」，释放时唤醒队首。limit 仍按 1..8 收敛。
 */
export class HttpTtsSynthesisLimiter {
  static readonly shared: HttpTtsSynthesisLimiter = new HttpTtsSynthesisLimiter();

  private active: Map<string, number> = new Map<string, number>();
  private waiters: Map<string, Array<() => void>> = new Map<string, Array<() => void>>();

  /**
   * 取一个配额，返回释放函数。调用方必须在响应流消费完/关闭后调用释放函数，
   * 提前释放会让下一句与本句并行合成，超出源声明的并发上限。
   */
  async acquire(sourceId: string, limit: number): Promise<() => void> {
    const effective: number = Math.min(Math.max(limit, 1), 8);
    const current: number = this.activeOf(sourceId);
    if (current < effective) {
      this.active.set(sourceId, current + 1);
      return this.releaser(sourceId);
    }
    await new Promise<void>((resolve: () => void) => {
      const queue = this.waitersOf(sourceId);
      queue.push(resolve);
    });
    this.active.set(sourceId, this.activeOf(sourceId) + 1);
    return this.releaser(sourceId);
  }

  /** 当前已占用的配额（自检/日志用）。 */
  activeCount(sourceId: string): number {
    return this.activeOf(sourceId);
  }

  private activeOf(sourceId: string): number {
    const value = this.active.get(sourceId);
    return value === undefined ? 0 : value;
  }

  private waitersOf(sourceId: string): Array<() => void> {
    let queue = this.waiters.get(sourceId);
    if (queue === undefined) {
      queue = [];
      this.waiters.set(sourceId, queue);
    }
    return queue;
  }

  private releaser(sourceId: string): () => void {
    let released: boolean = false;
    return () => {
      if (released) {
        return;
      }
      released = true;
      const queue = this.waitersOf(sourceId);
      if (queue.length > 0) {
        const next = queue.shift();
        if (next !== undefined) {
          next();
        }
        return;
      }
      this.active.set(sourceId, Math.max(this.activeOf(sourceId) - 1, 0));
    };
  }
}