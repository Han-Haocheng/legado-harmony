/**
 * 书源校验网关。上游：app/src/main/java/io/legado/app/domain/gateway/BookSourceCheckGateway.kt（34 行）逐项复刻。
 *
 * 形态映射（全队 API 约定，见 docs/known-deviations.md「API 映射约定」）：
 *  - `val state: StateFlow<BookSourceCheckState>` -> `readonly state: BookSourceCheckState` + `subscribe(listener)`；
 *    上游 collect 拿到的是持续推送，本端 subscribe 只做「变化通知 + 最新快照」，由调用方自行取 state。
 *  - `suspend fun check(...)` -> `async check(...): Promise<void>`；
 *  - `enum class BookSourceCheckStatus(val isTerminal: Boolean)` 带属性 -> 类 + 静态常量 + 静态方法 isTerminal；
 *  - `enum class BookSourceCheckFailure` 无 payload -> 同形常量类（存盘/报文用枚举名，与上游一致）；
 *  - `data class` -> 字段 + 默认值 + readonly 构造（BookSourceCheckResult 与 BookSourceCheckState）。
 *
 * 与上游的语义差：上游 state 是 StateFlow（订阅即拿到当前值，且去重由 StateFlow 负责）；
 * 本端 subscribe 注册时立即回调一次当前快照，之后每次状态变化回调一次，不做去重（由实现类负责只在真正变化时通知）。
 */

/** 上游 enum class BookSourceCheckStatus(val isTerminal: Boolean) */
export class BookSourceCheckStatus {
  static readonly PENDING: string = 'Pending';
  static readonly RUNNING: string = 'Running';
  static readonly SUCCEEDED: string = 'Succeeded';
  static readonly FAILED: string = 'Failed';
  static readonly CANCELLED: string = 'Cancelled';

  /** 上游 isTerminal：只有 Succeeded / Failed / Cancelled 是终态 */
  static isTerminal(status: string): boolean {
    return status === BookSourceCheckStatus.SUCCEEDED
      || status === BookSourceCheckStatus.FAILED
      || status === BookSourceCheckStatus.CANCELLED;
  }
}

/** 上游 enum class BookSourceCheckFailure（无 payload） */
export class BookSourceCheckFailure {
  static readonly CHECK_FAILED: string = 'CheckFailed';
  static readonly SOURCE_MISSING: string = 'SourceMissing';
  static readonly SAVE_FAILED: string = 'SaveFailed';
  static readonly INCOMPLETE: string = 'Incomplete';
}

/** 上游 data class BookSourceCheckResult(status, failure = null, detail = null) */
export class BookSourceCheckResult {
  readonly status: string;
  readonly failure: string | null;
  readonly detail: string | null;

  constructor(status: string, failure: string | null = null, detail: string | null = null) {
    this.status = status;
    this.failure = failure;
    this.detail = detail;
  }
}

/** 上游 data class BookSourceCheckState(isRunning=false, total=0, completed=0, currentSourceName="", results=emptyMap()) */
export class BookSourceCheckState {
  readonly isRunning: boolean;
  readonly total: number;
  readonly completed: number;
  readonly currentSourceName: string;
  readonly results: Map<string, BookSourceCheckResult>;

  constructor(isRunning: boolean = false, total: number = 0, completed: number = 0,
    currentSourceName: string = '', results: Map<string, BookSourceCheckResult> = new Map()) {
    this.isRunning = isRunning;
    this.total = total;
    this.completed = completed;
    this.currentSourceName = currentSourceName;
    this.results = results;
  }

  /** 上游 val succeededCount: Int get() = results.values.count { it.status == Succeeded } */
  get succeededCount(): number {
    return BookSourceCheckState.countByStatus(this.results, BookSourceCheckStatus.SUCCEEDED);
  }

  get failedCount(): number {
    return BookSourceCheckState.countByStatus(this.results, BookSourceCheckStatus.FAILED);
  }

  get cancelledCount(): number {
    return BookSourceCheckState.countByStatus(this.results, BookSourceCheckStatus.CANCELLED);
  }

  private static countByStatus(results: Map<string, BookSourceCheckResult>, status: string): number {
    let count: number = 0;
    results.forEach((result: BookSourceCheckResult) => {
      if (result.status === status) {
        count += 1;
      }
    });
    return count;
  }
}

/** 上游 interface BookSourceCheckGateway（state + check 两个成员） */
export interface BookSourceCheckGateway {
  /** 上游 override val state: StateFlow<BookSourceCheckState> */
  readonly state: BookSourceCheckState;

  /** 上游 StateFlow.collect 的替代：注册即回调当前快照，返回退订函数 */
  subscribe(listener: (state: BookSourceCheckState) => void): () => void;

  /** 上游 suspend fun check(sourceIds: Set<String>, keyword: String) */
  check(sourceIds: Set<string>, keyword: string): Promise<void>;
}
