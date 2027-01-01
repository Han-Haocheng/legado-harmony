/**
 * 上游 model/LatestChapterTaskScheduler.kt（126 行）的 ArkTS 1:1 转写。
 *
 * 对齐口径（model 层 1:1）：调度表语义逐行对齐（submit 合并 / pending 替换并取消 / cancel 先摘条目再取消 /
 * cancelIf / cancelAll / stateOf / startLocked / onTaskFinished / TaskState 默认值）。
 * 形态差异（平台边界）：
 *   - 上游 CoroutineScope + launch(context, CoroutineStart.LAZY)、Job、CompletableDeferred 由调用方注入
 *     `CoroutineRuntime<B>`（launch(body, completion) → TaskJob）；本类不建协程作用域。
 *   - try/catch(CancellationException)/catch(Throwable)/finally 的四段顺序由 LaunchCompletion 的
 *     onSuccess / onCancellation / onFailure / onFinished 四个回调保证（runtime 负责依次调用）。
 *   - `synchronized(lock)` 在 ArkTS 单线程模型下省略（上游为多线程并发防护；本端并发竞争未建模）。
 *   - 上游 `private class Entry/Running/Request` 与 `TaskState` 同名保留；构造签名 `(runtime, onError)`
 *     对应上游 `(scope, context, onError)` 的本端端口形态。
 */
export class CancellationException extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'CancellationException';
  }
}

/** 上游 CompletableDeferred<Unit> 的本端承载（调度器只用 complete / cancel / 状态位）。 */
export class TaskDeferred {
  private state: number = 0; // 0 = active, 1 = completed, 2 = cancelled/failed
  private failure: Error | null = null;

  isActive(): boolean {
    return this.state === 0;
  }

  isCompleted(): boolean {
    return this.state !== 0;
  }

  isCancelled(): boolean {
    return this.state === 2;
  }

  complete(): boolean {
    if (this.state !== 0) {
      return false;
    }
    this.state = 1;
    return true;
  }

  completeExceptionally(error: Error): boolean {
    if (this.state !== 0) {
      return false;
    }
    this.state = 2;
    this.failure = error;
    return true;
  }

  cancel(cause: Error | null): boolean {
    if (this.state !== 0) {
      return false;
    }
    this.state = 2;
    this.failure = cause !== null ? cause : new CancellationException('Deferred was cancelled');
    return true;
  }

  settledError(): Error | null {
    return this.failure;
  }
}

/** 上游 kotlinx.coroutines.Job 在调度器用到的面 */
export interface TaskJob {
  start(): void;

  cancel(cause: Error | null): void;
}

/** 上游 try / catch / finally 三段 + 正常完成的本端回调面（顺序由 runtime 保证） */
export interface LaunchCompletion {
  onSuccess(): void;

  onCancellation(error: Error): void;

  onFailure(error: Error): void;

  onFinished(): void;
}

/** 上游 CoroutineScope.launch + Job 的注入端口（平台替身；见文件头） */
export interface CoroutineRuntime<B> {
  launch(body: B, completion: LaunchCompletion): TaskJob;
}

/** 挂起恢复端口（供 runtime 实现挂起/恢复，如 case 重放的 generator 驱动） */
export interface SuspendedTask {
  resume(): void;

  cancel(error: Error): void;
}

/** 挂起点注册端口（供 runtime 实现 await 唤醒） */
export interface SuspensionPoint {
  register(waiter: SuspendedTask): void;
}

/** 上游 internal data class TaskState */
export class TaskState {
  readonly running: boolean;
  readonly pending: boolean;

  constructor(running: boolean = false, pending: boolean = false) {
    this.running = running;
    this.pending = pending;
  }
}

class TaskToken {
}

class TaskRunning {
  readonly token: TaskToken;
  readonly job: TaskJob;

  constructor(token: TaskToken, job: TaskJob) {
    this.token = token;
    this.job = job;
  }
}

class TaskRequest<B> {
  readonly body: B;
  readonly result: TaskDeferred;

  constructor(body: B) {
    this.body = body;
    this.result = new TaskDeferred();
  }
}

class TaskEntry<B> {
  running: TaskRunning | null = null;
  pending: TaskRequest<B> | null = null;
}

/** LaunchCompletion 的类形态（ArkTS 不用无类型对象字面量做接口实现）。 */
class SchedulerCompletion implements LaunchCompletion {
  private readonly onDone: () => void;
  private readonly onCancelled: (error: Error) => void;
  private readonly onFailed: (error: Error) => void;
  private readonly onEnded: () => void;

  constructor(onDone: () => void, onCancelled: (error: Error) => void,
    onFailed: (error: Error) => void, onEnded: () => void) {
    this.onDone = onDone;
    this.onCancelled = onCancelled;
    this.onFailed = onFailed;
    this.onEnded = onEnded;
  }

  onSuccess(): void {
    this.onDone();
  }

  onCancellation(error: Error): void {
    this.onCancelled(error);
  }

  onFailure(error: Error): void {
    this.onFailed(error);
  }

  onFinished(): void {
    this.onEnded();
  }
}

/** 上游 internal class LatestChapterTaskScheduler<K> */
export class LatestChapterTaskScheduler<K, B> {
  private readonly runtime: CoroutineRuntime<B>;
  private readonly onError: (key: K, error: Error) => void;
  private readonly entries: Map<K, TaskEntry<B>> = new Map<K, TaskEntry<B>>();

  constructor(runtime: CoroutineRuntime<B>, onError: (key: K, error: Error) => void = (_key: K, _error: Error): void => {}) {
    this.runtime = runtime;
    this.onError = onError;
  }

  submit(key: K, body: B): TaskDeferred {
    const request: TaskRequest<B> = new TaskRequest<B>(body);
    let entry: TaskEntry<B> | undefined = this.entries.get(key);
    if (entry === undefined) {
      entry = new TaskEntry<B>();
      this.entries.set(key, entry);
    }
    if (entry.running === null) {
      this.startLocked(key, entry, request);
    } else {
      const previous: TaskRequest<B> | null = entry.pending;
      if (previous !== null) {
        // ArkTS 不隐式做结构类型兼容：显式上转到 cancel 形参的 Error 类型。
        previous.result.cancel(new CancellationException('Replaced by a newer chapter task') as Error);
      }
      entry.pending = request;
    }
    return request.result;
  }

  cancel(key: K): void {
    const entry: TaskEntry<B> | undefined = this.entries.get(key);
    if (entry === undefined) {
      return;
    }
    this.entries.delete(key);
    const pending: TaskRequest<B> | null = entry.pending;
    if (pending !== null) {
      pending.result.cancel(null);
    }
    const running: TaskRunning | null = entry.running;
    if (running !== null) {
      running.job.cancel(null);
    }
  }

  cancelAll(): void {
    this.cancelIf((_key: K): boolean => true);
  }

  cancelIf(predicate: (key: K) => boolean): void {
    const jobs: TaskJob[] = [];
    const keys: K[] = [];
    for (const candidate of this.entries.keys()) {
      keys.push(candidate);
    }
    for (const key of keys) {
      if (!predicate(key)) {
        continue;
      }
      const entry: TaskEntry<B> | undefined = this.entries.get(key);
      if (entry === undefined) {
        continue;
      }
      this.entries.delete(key);
      const pending: TaskRequest<B> | null = entry.pending;
      if (pending !== null) {
        pending.result.cancel(null);
      }
      const running: TaskRunning | null = entry.running;
      if (running !== null) {
        jobs.push(running.job);
      }
    }
    for (const job of jobs) {
      job.cancel(null);
    }
  }

  stateOf(key: K): TaskState {
    const entry: TaskEntry<B> | undefined = this.entries.get(key);
    if (entry === undefined) {
      return new TaskState();
    }
    return new TaskState(entry.running !== null, entry.pending !== null);
  }

  private startLocked(key: K, entry: TaskEntry<B>, request: TaskRequest<B>): void {
    const token: TaskToken = new TaskToken();
    const result: TaskDeferred = request.result;
    const completion: LaunchCompletion = new SchedulerCompletion(
      (): void => {
        result.complete();
      },
      (error: Error): void => {
        result.cancel(error);
      },
      (error: Error): void => {
        result.completeExceptionally(error);
        this.onError(key, error);
      },
      (): void => {
        this.onTaskFinished(key, token);
      },
    );
    const job: TaskJob = this.runtime.launch(request.body, completion);
    entry.running = new TaskRunning(token, job);
    job.start();
  }

  private onTaskFinished(key: K, token: TaskToken): void {
    const entry: TaskEntry<B> | undefined = this.entries.get(key);
    if (entry === undefined) {
      return;
    }
    const running: TaskRunning | null = entry.running;
    if (running === null || running.token !== token) {
      return;
    }
    entry.running = null;
    const next: TaskRequest<B> | null = entry.pending;
    entry.pending = null;
    if (next === null) {
      this.entries.delete(key);
    } else {
      this.startLocked(key, entry, next);
    }
  }
}
