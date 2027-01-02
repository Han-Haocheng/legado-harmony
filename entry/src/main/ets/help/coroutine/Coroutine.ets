/**
 * 上游：app/src/main/java/io/legado/app/help/coroutine/Coroutine.kt（254 行）
 *
 * 链式协程：async 创建、onStart/onSuccess/onError/onFinally/onCancel 链式回调、
 * timeout/onErrorReturn/cancel/start/invokeOnCompletion。
 *
 * 平台替换（平台替身，档 4，登记见 docs/known-deviations.md「help 批 H2」）：
 *  - kotlinx.coroutines 的 Job / 调度器 / Semaphore / withTimeout / withContext → 本文件自带的
 *    确定性任务队列（CoroutineRuntime）+ Promise 挂起；默认自动驱动，测试可切手动 drain。
 *  - 协程体（suspend CoroutineScope.() -> T）→ (scope) => Promise<T>；挂起语义由 async/await 承载。
 *  - Kotlin 的 onCancel(context, block) 重载链在 ArkTS 按 (block, context?) 拆名；context 只保留形状，
 *    本端不切线程（与 Dispatchers 只做标记同一口径）。
 *  - 上游 kotlinx.coroutines.TimeoutCancellationException 的同名类只在本文件承载；
 *    io.legado.app.utils.TimeoutCancellationException 仍在 utils/CoroutineExtensions.ets。
 *  - 可证范围：cases/help-h2-coroutine 的场景（回调顺序、超时、取消、信号量、LAZY/取消未启动、上下文分支）；
 *    失效范围：真实多线程调度、真实墙钟超时（仅 advanceTimeBy 虚拟时钟触发）、
 *    结构化并发的真实任务取消（已在执行的 Promise 不会被中止）。
 */
import { ActivelyCancelException } from './ActivelyCancelException';

/** 上游 kotlinx.coroutines.CancellationException 的平台替身 */
export class CancellationException extends Error {
  constructor(message: string = 'Job was cancelled') {
    super(message);
    this.name = 'CancellationException';
  }
}

/** 上游 kotlinx.coroutines.TimeoutCancellationException 的平台替身 */
export class TimeoutCancellationException extends CancellationException {
  constructor(message: string) {
    super(message);
    this.name = 'TimeoutCancellationException';
  }
}

/** 上游 kotlinx.coroutines.CoroutineStart 的投影（取值形状；本端只区分 LAZY 与立即启动） */
export class CoroutineStart {
  static readonly DEFAULT: string = 'DEFAULT';
  static readonly LAZY: string = 'LAZY';
  static readonly ATOMIC: string = 'ATOMIC';
  static readonly UNDISPATCHED: string = 'UNDISPATCHED';
}

/** 上游 CoroutineContext 的投影：只做标记，不切线程 */
export class CoroutineContext {
  readonly name: string;

  constructor(name: string = '') {
    this.name = name;
  }
}

export const DISPATCHER_IO: CoroutineContext = new CoroutineContext('Dispatchers.IO');
export const DISPATCHER_MAIN: CoroutineContext = new CoroutineContext('Dispatchers.Main');

/** 上游 kotlinx.coroutines.CoroutineScope 的投影：只携带父 Job */
export class CoroutineScope {
  readonly name: string;
  readonly job: Job | null;

  constructor(name: string = '', job: Job | null = null) {
    this.name = name;
    this.job = job;
  }
}

export interface DisposableHandle {
  dispose(): void;
}

interface Deadline {
  at: number;
  label: number;
}

class CoroutineRuntimeState {
  nowMillis: number = 0;
  deadlines: Deadline[] = [];
  queue: (() => void)[] = [];
  pumping: boolean = false;
  manual: boolean = false;
  autoScheduled: boolean = false;
}

const RUNTIME: CoroutineRuntimeState = new CoroutineRuntimeState();

/** 测试/确定性重放用：切手动后只由 drainCoroutineTasks 推进任务队列 */
export function setCoroutineManualMode(manual: boolean): void {
  RUNTIME.manual = manual;
}

export function pendingCoroutineTasks(): number {
  return RUNTIME.queue.length;
}

export function coroutineNowMillis(): number {
  return RUNTIME.nowMillis;
}

function enqueueTask(task: () => void): void {
  RUNTIME.queue.push(task);
  if (!RUNTIME.manual && !RUNTIME.autoScheduled) {
    RUNTIME.autoScheduled = true;
    Promise.resolve().then((): void => {
      RUNTIME.autoScheduled = false;
      drainCoroutineTasks(-1).catch((): void => {});
    });
  }
}

async function flushMicrotasks(): Promise<void> {
  for (let i: number = 0; i < 64; i++) {
    await Promise.resolve();
  }
}

/** 推进确定性任务队列；limit<0 表示清空队列。返回值 = 本轮执行的任务数 */
export async function drainCoroutineTasks(limit: number = -1): Promise<number> {
  if (RUNTIME.pumping) {
    return 0;
  }
  RUNTIME.pumping = true;
  let ran: number = 0;
  try {
    while (RUNTIME.queue.length > 0 && (limit < 0 || ran < limit)) {
      const task: (() => void) | undefined = RUNTIME.queue.shift();
      if (task !== undefined) {
        task();
        ran++;
        await flushMicrotasks();
      }
    }
    await flushMicrotasks();
  } finally {
    RUNTIME.pumping = false;
  }
  return ran;
}

/** 上游 harness 的虚拟时钟挂起点（对应 cases/coroutine 的 stub advanceTimeBy）：仅在正在执行的协程作用域内调用 */
export function advanceTimeBy(scope: CoroutineScope, millis: number): Promise<void> {
  return new Promise<void>((resolve: () => void, reject: (reason: Error) => void): void => {
    const job: Job | null = scope.job;
    let consumed: boolean = false;
    const fail: (error: Error) => void = (error: Error): void => {
      if (consumed) {
        return;
      }
      consumed = true;
      if (job !== null) {
        job.clearPendingFail(fail);
      }
      reject(error);
    };
    if (job !== null) {
      job.setPendingFail(fail);
    }
    enqueueTask((): void => {
      if (consumed) {
        return;
      }
      consumed = true;
      if (job !== null) {
        job.clearPendingFail(fail);
      }
      RUNTIME.nowMillis += millis;
      const last: Deadline | null = RUNTIME.deadlines.length > 0 ? RUNTIME.deadlines[RUNTIME.deadlines.length - 1] : null;
      if (last !== null && RUNTIME.nowMillis > last.at) {
        reject(new TimeoutCancellationException('Timed out waiting for ' + String(last.label) + ' ms') as Error);
      } else {
        resolve();
      }
    });
  });
}

/** 上游 Job 的平台替身：父子取消级联、完成回调、挂起点取消通知 */
export class Job {
  private readonly parent: Job | null;
  private readonly children: Job[] = [];
  private handlers: ((cause: Error | null) => void)[] = [];
  private pendingFail: ((error: Error) => void) | null = null;
  private completed: boolean = false;
  private cancelled: boolean = false;
  private began: boolean = false;
  private cause: Error | null = null;

  constructor(parent: Job | null = null) {
    this.parent = parent;
    if (parent !== null) {
      parent.children.push(this);
    }
  }

  get isActive(): boolean {
    return !this.cancelled && !this.completed;
  }

  get isCompleted(): boolean {
    return this.completed;
  }

  get isCancelled(): boolean {
    return this.cancelled;
  }

  get completionCause(): Error | null {
    return this.cause;
  }

  hasBegan(): boolean {
    return this.began;
  }

  markBegan(): void {
    this.began = true;
  }

  setPendingFail(hook: ((error: Error) => void) | null): void {
    this.pendingFail = hook;
  }

  clearPendingFail(hook: ((error: Error) => void) | null = null): void {
    if (hook === null || this.pendingFail === hook) {
      this.pendingFail = null;
    }
  }

  invokeOnCompletion(handler: (cause: Error | null) => void): DisposableHandle {
    if (this.completed) {
      handler(this.cause);
      return new SimpleDisposable(true);
    }
    this.handlers.push(handler);
    return new SimpleDisposable(false);
  }

  cancel(cause: Error | null = null): boolean {
    if (this.completed) {
      return false;
    }
    const effective: Error = cause === null ? (new CancellationException('Job was cancelled') as Error) : cause;
    this.cancelled = true;
    if (this.cause === null) {
      this.cause = effective;
    }
    const children: Job[] = this.children.slice();
    for (let i: number = 0; i < children.length; i++) {
      children[i].cancel(effective);
    }
    const hook: ((error: Error) => void) | null = this.pendingFail;
    this.pendingFail = null;
    if (hook !== null) {
      hook(effective);
    }
    if (!this.began) {
      this.began = true;
      this.finish(effective);
    }
    return true;
  }

  finish(error: Error | null): void {
    if (this.completed) {
      return;
    }
    this.completed = true;
    if (error !== null) {
      if (this.cause === null) {
        this.cause = error;
      }
      if (error instanceof CancellationException || error instanceof ActivelyCancelException) {
        this.cancelled = true;
      }
    }
    if (this.parent !== null) {
      const index: number = this.parent.children.indexOf(this);
      if (index >= 0) {
        this.parent.children.splice(index, 1);
      }
    }
    this.pendingFail = null;
    const snapshot: ((cause: Error | null) => void)[] = this.handlers.slice();
    this.handlers = [];
    for (let i: number = 0; i < snapshot.length; i++) {
      snapshot[i](this.cause);
    }
  }
}

class SimpleDisposable implements DisposableHandle {
  private disposed: boolean;

  constructor(disposed: boolean = false) {
    this.disposed = disposed;
  }

  dispose(): void {
    this.disposed = true;
  }
}

/** 上游 kotlinx.coroutines.sync.Semaphore 的平台替身（等待挂起由 Promise 承载） */
export class Semaphore {
  private available: number;
  private readonly waiters: (() => void)[] = [];

  constructor(permits: number) {
    this.available = permits;
  }

  acquire(): Promise<void> {
    if (this.available > 0) {
      this.available -= 1;
      return Promise.resolve();
    }
    return new Promise<void>((resolve: () => void): void => {
      this.waiters.push(resolve);
    });
  }

  release(): void {
    if (this.waiters.length > 0) {
      const waiter: (() => void) | undefined = this.waiters.shift();
      if (waiter !== undefined) {
        waiter();
      }
      return;
    }
    this.available += 1;
  }
}

export type CoroutineVoidCallback = (scope: CoroutineScope) => Promise<void> | void;
export type CoroutineValueCallback<T> = (scope: CoroutineScope, value: T) => Promise<void> | void;
export type CoroutineBlock<T> = (scope: CoroutineScope) => Promise<T>;

/** 上游 Coroutine<T> */
export class Coroutine<T> {
  private readonly scope: CoroutineScope;
  private readonly context: CoroutineContext;
  private readonly startOption: string;
  private readonly executeContext: CoroutineContext;
  private readonly semaphore: Semaphore | null;
  private readonly block: CoroutineBlock<T>;
  private readonly job: Job;
  private startCallback: CoroutineVoidCallback | null = null;
  private successCallback: CoroutineValueCallback<T> | null = null;
  private errorCallback: CoroutineValueCallback<Error> | null = null;
  private finallyCallback: CoroutineVoidCallback | null = null;
  private cancelCallback: CoroutineVoidCallback | null = null;
  private timeMillis: number | null = null;
  private hasErrorReturn: boolean = false;
  private errorReturnValue: T | null = null;

  private static readonly DEFAULT_SCOPE: CoroutineScope = new CoroutineScope('DEFAULT');

  constructor(scope: CoroutineScope, context: CoroutineContext, startOption: string,
    executeContext: CoroutineContext, semaphore: Semaphore | null, block: CoroutineBlock<T>) {
    this.scope = scope;
    this.context = context;
    this.startOption = startOption;
    this.executeContext = executeContext;
    this.semaphore = semaphore;
    this.block = block;
    this.job = new Job(scope.job);
    if (startOption !== CoroutineStart.LAZY) {
      this.startInternal();
    }
  }

  /** 上游 companion fun <T> async(...)：ArkTS 的 async 是保留修饰符，静态工厂改名 create */
  static create<T>(
    scope: CoroutineScope = Coroutine.DEFAULT_SCOPE,
    context: CoroutineContext = DISPATCHER_IO,
    start: string = CoroutineStart.DEFAULT,
    executeContext: CoroutineContext = DISPATCHER_MAIN,
    semaphore: Semaphore | null = null,
    block: CoroutineBlock<T> = (_scope: CoroutineScope): Promise<T> => {
      throw new Error('Coroutine.create: block is required');
    }
  ): Coroutine<T> {
    return new Coroutine<T>(scope, context, start, executeContext, semaphore, block);
  }

  get isCancelled(): boolean {
    return this.job.isCancelled;
  }

  get isActive(): boolean {
    return this.job.isActive;
  }

  get isCompleted(): boolean {
    return this.job.isCompleted;
  }

  timeout(timeMillis: number): Coroutine<T> {
    this.timeMillis = timeMillis;
    return this;
  }

  onErrorReturn(value: T | null): Coroutine<T> {
    this.hasErrorReturn = true;
    this.errorReturnValue = value;
    return this;
  }

  onStart(block: CoroutineVoidCallback, context: CoroutineContext | null = null): Coroutine<T> {
    this.startCallback = block;
    return this;
  }

  onSuccess(block: CoroutineValueCallback<T>, context: CoroutineContext | null = null): Coroutine<T> {
    this.successCallback = block;
    return this;
  }

  onError(block: CoroutineValueCallback<Error>, context: CoroutineContext | null = null): Coroutine<T> {
    this.errorCallback = block;
    return this;
  }

  onFinally(block: CoroutineVoidCallback, context: CoroutineContext | null = null): Coroutine<T> {
    this.finallyCallback = block;
    return this;
  }

  onCancel(block: CoroutineVoidCallback, context: CoroutineContext | null = null): Coroutine<T> {
    this.cancelCallback = block;
    const self: Coroutine<T> = this;
    this.job.invokeOnCompletion((cause: Error | null): void => {
      if (cause !== null && cause instanceof CancellationException && !(cause instanceof ActivelyCancelException)) {
        self.cancel();
      }
    });
    return this;
  }

  /** 取消当前任务 */
  cancel(cause: ActivelyCancelException | null = null): void {
    if (!this.job.isCancelled) {
      this.job.cancel(cause === null ? (new ActivelyCancelException() as Error) : cause);
    }
    if (this.cancelCallback !== null) {
      this.dispatchCancelCallback();
    }
  }

  invokeOnCompletion(handler: (cause: Error | null) => void): DisposableHandle {
    return this.job.invokeOnCompletion(handler);
  }

  start(): void {
    this.startInternal();
  }

  private startInternal(): void {
    const job: Job = this.job;
    enqueueTask((): void => {
      if (job.hasBegan() || job.isCompleted) {
        return;
      }
      job.markBegan();
      if (job.isCancelled) {
        job.finish(job.completionCause);
        return;
      }
      this.run().catch((error: Error): void => {
        job.finish(error);
      });
    });
  }

  private dispatchCancelCallback(): void {
    const callback: CoroutineVoidCallback | null = this.cancelCallback;
    if (callback === null) {
      return;
    }
    enqueueTask((): void => {
      const detachedJob: Job = new Job(null);
      const detachedScope: CoroutineScope = new CoroutineScope('cancel', detachedJob);
      Promise.resolve(callback(detachedScope)).then((): void => {
        detachedJob.finish(null);
      }, (error: Error): void => {
        detachedJob.finish(error);
      });
    });
  }

  private ensureActive(): void {
    if (!this.job.isActive) {
      throw new CancellationException('Job is not active');
    }
  }

  private async dispatchVoid(scope: CoroutineScope, callback: CoroutineVoidCallback): Promise<void> {
    await callback(scope);
  }

  private async dispatchValue<V>(scope: CoroutineScope, value: V, callback: CoroutineValueCallback<V>): Promise<void> {
    if (!this.job.isActive) {
      return;
    }
    await callback(scope, value);
  }

  private async executeBlock(scope: CoroutineScope): Promise<T> {
    if (this.timeMillis !== null && this.timeMillis > 0) {
      const label: number = this.timeMillis;
      RUNTIME.deadlines.push({ at: RUNTIME.nowMillis + label, label: label });
      try {
        return await this.block(scope);
      } finally {
        RUNTIME.deadlines.pop();
      }
    }
    return await this.block(scope);
  }

  private async run(): Promise<void> {
    const scope: CoroutineScope = new CoroutineScope('coroutine', this.job);
    let failure: Error | null = null;
    try {
      if (this.semaphore !== null) {
        await this.semaphore.acquire();
      }
      try {
        if (this.startCallback !== null) {
          await this.dispatchVoid(scope, this.startCallback);
        }
        this.ensureActive();
        const value: T = await this.executeBlock(scope);
        this.ensureActive();
        if (this.successCallback !== null) {
          await this.dispatchValue<T>(scope, value, this.successCallback);
        }
      } catch (error) {
        const failure: Error = error as Error;
        let consume: boolean = false;
        if (this.hasErrorReturn && this.errorReturnValue !== null) {
          const fallback: T = this.errorReturnValue;
          if (this.successCallback !== null) {
            await this.dispatchValue<T>(scope, fallback, this.successCallback);
          }
          consume = true;
        }
        if (!consume && this.errorCallback !== null) {
          await this.dispatchValue<Error>(scope, failure, this.errorCallback);
        }
      } finally {
        try {
          if (this.finallyCallback !== null) {
            await this.dispatchVoid(scope, this.finallyCallback);
          }
        } finally {
          if (this.semaphore !== null) {
            this.semaphore.release();
          }
        }
      }
    } catch (outer) {
      // semaphore.acquire() 被取消时走这里（对应上游 launch 体直接以异常完成）
      failure = outer as Error;
    }
    this.job.finish(failure);
  }
}
