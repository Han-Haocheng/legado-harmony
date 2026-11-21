/**
 * 设置写盘串行队列，转写上游 help/config/SettingsWriter.kt（64 行）。
 *
 * 上游用 Dispatchers.IO.limitedParallelism(1) 保证"按提交顺序串行落盘"；
 * 鸿蒙端用一条 Promise 链达到同样效果：每次 launchWrite 把任务挂到链尾，
 * 前一个无论成功失败都继续下一个（上游 runCatching 包住 block，异常不外溢）。
 *
 * 差异说明：上游 measureTime + 500ms 阈值日志依赖 kotlin.time；这里用 Date.now()
 * 得到同样的"单次 edit 超过 500ms 记一条 debug 日志"行为。pendingWriteCount 语义一致。
 */
import { Logger } from '../../utils/AppLog';

/** 上游单个写任务：suspend () -> Unit */
export type WriteTask = () => Promise<void>;

export class SettingsWriter {
  private static chain: Promise<void> = Promise.resolve();
  private static pendingCount: number = 0;
  private static readonly SLOW_WRITE_THRESHOLD_MS: number = 500;

  /** 上游 pendingWriteCount：当前排队的写入任务数（含正在执行的那一个）。 */
  static get pendingWriteCount(): number {
    return SettingsWriter.pendingCount;
  }

  /**
   * 上游 launchWrite：把 block 追加到串行队列。
   * 返回的 Promise 在 block 执行完（或异常被吞掉）后 resolve，便于 await 场景复用；
   * 上游返回 Job，调用方只在 awaitPendingWrites 里等。
   */
  static launchWrite(block: WriteTask): Promise<void> {
    SettingsWriter.pendingCount++;
    const next: Promise<void> = SettingsWriter.chain.then(async (): Promise<void> => {
      const startedAt: number = Date.now();
      try {
        await block();
      } catch (err) {
        // 上游 runCatching 在 launchWrite 内吞掉异常：写入失败由 block 自己处理回滚。
        Logger.error('SettingsWriter: 写入任务抛出异常（已吞掉，保持队列前进）：'
          + (err as Error).message);
      } finally {
        const elapsed: number = Date.now() - startedAt;
        if (elapsed > SettingsWriter.SLOW_WRITE_THRESHOLD_MS) {
          Logger.info('SettingsWriter: 单次 edit 耗时 ' + elapsed + 'ms, 队列剩余 '
            + (SettingsWriter.pendingCount - 1));
        }
        SettingsWriter.pendingCount--;
      }
    });
    SettingsWriter.chain = next;
    return next;
  }

  /**
   * 上游 awaitPendingWrites：等待队列清空，最长 timeoutMs（默认 3000ms）。
   * 超时不报错（上游 withTimeoutOrNull 也是静默返回）。
   */
  static async awaitPendingWrites(timeoutMs: number = 3000): Promise<void> {
    const deadline: number = Date.now() + timeoutMs;
    while (SettingsWriter.pendingCount > 0) {
      if (Date.now() >= deadline) {
        return;
      }
      await new Promise<void>((resolve: () => void) => {
        setTimeout(resolve, 50);
      });
    }
  }
}
