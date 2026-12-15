/**
 * 上游 help/storage/BackupRestoreLock.kt（15 行）逐行转写。
 *
 *   internal object BackupRestoreLock {
 *       private val mutex = Mutex()
 *       suspend fun <T> withLock(action: suspend () -> T): T = mutex.withLock { action() }
 *   }
 *
 * 唯一用途：保证「备份产出 zip」与「恢复消费 zip」这两条都会整段重写 Backup.backupPath
 * 的链路不并发跑（上游调用点：Backup.kt:145 backupLocked、Backup.kt:128 autoBack、
 * Restore.kt:95 restore、Restore.kt:122 restoreLocked、AppWebDav.kt:220 restoreWebDav）。
 *
 * 平台边界（形态替身，登记 docs/known-deviations.md）：
 *  - kotlinx.coroutines.sync.Mutex -> 本端的 Promise 串行队列。
 *    语义对齐点：withLock 体先入队再等待前一个体结束；前一个体**无论正常返回还是抛错**
 *    都必须释放（上游 Mutex.withLock 是 try/finally），否则后一个体会永久阻塞。
 *    实现上用「手工 resolve 的 tail Promise」而不是 finally 里改共享变量：前一个体抛错时
 *    tail 也不会变成 rejected（否则后续 await previous 会立刻连锁抛错，与上游不符）。
 *  - suspend 泛型函数 -> async 方法 + 泛型 T（ArkTS 无 suspend，await 即挂起点）。
 *  - internal 可见性 -> export：上游同一 package 内可见，本端 AppWebDav / Backup / Restore
 *    分属不同文件，跨文件引用必须导出。
 */

/** 当前正在执行 / 已排队的最后一个 withLock 体结束后会被 resolve 的哨兵 */
let lockTail: Promise<void> = Promise.resolve();

export class BackupRestoreLock {
  /**
   * 上游 suspend fun <T> withLock(action: suspend () -> T): T。
   *
   * 入队顺序 = 调用顺序（FIFO）；同一时刻只有一个 action 在跑；action 抛错时先释放队列再抛出。
   */
  static async withLock<T>(action: () => Promise<T>): Promise<T> {
    const previous: Promise<void> = lockTail;
    let release: () => void = (): void => {};
    lockTail = new Promise<void>((resolve: () => void): void => {
      release = resolve;
    });
    await previous;
    try {
      return await action();
    } finally {
      release();
    }
  }
}
