import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { Logger } from '../../utils/AppLog';

/**
 * 上游 data/repository/ReadBookStyleConfigRepository.kt 尾部（第 502–535 行）的两个类型，
 * 逐项复刻：ReadStyleSaveSnapshot（data class）+ ReadStyleSaveQueue（CONFLATED 保存队列）。
 *
 * 队列语义（上游注释原样保留）：
 *   「排版配置是完整快照，队列中只需保留最新一份待保存值。单次文件异常只丢弃该次快照，
 *     不得终止后续保存消费。」
 *
 * 形态差异（平台边界）：
 *   1) Channel<ReadStyleSaveSnapshot>(CONFLATED) → 单槽 latest + drain 循环：
 *      submit() 只覆盖槽位；正在消费时到达的新快照覆盖旧槽位（旧快照被丢弃，正是 CONFLATED 语义），
 *      消费循环结束一轮后取当前槽位，直到槽位为空。
 *   2) CoroutineScope.launch 消费协程 → 首次 submit 时惰性启动 drain 循环（本端不持有 scope）。
 *   3) persist: (snapshot) -> Unit → (snapshot) => Promise<void>（上游 persist 内部调 suspend 的
 *      readStyleRepository.save）。
 *   4) 上游 catch 里区分 CancellationException 直接重抛；本端没有协程取消，等价物是
 *      「persist 抛出的任何错误都走 onFailure，再继续消费」——若将来需要取消语义，
 *      由调用方在 onFailure 里置标志，队列本身不吞掉「停止」信号之外的东西。
 *   5) snapshots.trySend(snapshot).getOrThrow() → submit() 无返回值：CONFLATED 队列容量为 1，
 *      上游这里实际不会失败（失败只在 channel 已关闭时发生，本端没有关闭语义）。
 */

/** 上游 internal data class ReadStyleSaveSnapshot(configs, shareConfig) */
export class ReadStyleSaveSnapshot {
  /** 上游 configs: List<ReadBookConfig.Config>（整份快照，不是增量） */
  readonly configs: ReadBookConfig[];
  /** 上游 shareConfig: ReadBookConfig.Config（共享排版那一份） */
  readonly shareConfig: ReadBookConfig;

  constructor(configs: ReadBookConfig[], shareConfig: ReadBookConfig) {
    this.configs = configs;
    this.shareConfig = shareConfig;
  }
}

/**
 * 上游 internal class ReadStyleSaveQueue(scope, persist, onFailure)：
 * 落盘串行化 + 只保留最新快照 + 单次失败不终止消费。
 */
export class ReadStyleSaveQueue {
  private readonly persist: (snapshot: ReadStyleSaveSnapshot) => Promise<void>;
  private readonly onFailure: (error: Error) => void;
  /** 唯一待保存槽位（对应 Channel(CONFLATED) 的缓冲区） */
  private latest: ReadStyleSaveSnapshot | null = null;
  /** 是否已有 drain 循环在跑（对应上游 launch 出来的那个消费协程） */
  private draining: boolean = false;

  constructor(persist: (snapshot: ReadStyleSaveSnapshot) => Promise<void>,
    onFailure: (error: Error) => void) {
    this.persist = persist;
    this.onFailure = onFailure;
  }

  /** 上游 fun submit(snapshot)：只覆盖槽位，不等待落盘（调用方是同步的 save()） */
  submit(snapshot: ReadStyleSaveSnapshot): void {
    this.latest = snapshot;
    this.drain();
  }

  /** 是否还有未落盘的快照（测试与收口用；上游没有对应物，是消费者可见状态的等价观测） */
  hasPending(): boolean {
    return this.latest !== null || this.draining;
  }

  /** 启动消费循环（幂等：已在跑则不重复启动） */
  private drain(): void {
    if (this.draining) {
      return;
    }
    this.draining = true;
    this.consume().catch((error: Error) => {
      // consume() 内部已把 persist 的异常交给 onFailure；走到这里说明是循环本身的意外错误，
      // 不能静默丢掉：记日志并复位状态，避免队列永久卡在 draining=true。
      Logger.error('ReadStyleSaveQueue.consume crashed: ' + error.message);
    }).finally(() => {
      this.draining = false;
    });
  }

  private async consume(): Promise<void> {
    while (this.latest !== null) {
      const snapshot: ReadStyleSaveSnapshot = this.latest;
      // 先清槽位：落盘期间到达的新快照会写进 this.latest，下一轮自然取到最新那份
      this.latest = null;
      try {
        await this.persist(snapshot);
      } catch (error) {
        // 单次失败只丢这一次快照，不终止消费（上游 catch(Exception) -> onFailure 的语义）
        this.onFailure(error as Error);
      }
    }
  }
}
