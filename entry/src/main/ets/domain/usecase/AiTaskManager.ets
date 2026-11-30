import { AiArtifact } from '../../data/entities/AiArtifact';
import { AiArtifactGateway } from '../gateway/AiArtifactGateway';

/**
 * 上游 domain/usecase/AiTaskManager.kt（145 行）的 1:1 落地——**实现体，不是端口**。
 *
 * 职责：应用级 AI 任务运行器。UI 收集者可以消失而不中断任务；结果与终态错误落 AiArtifact。
 *  - submit：同 id 已有活跃任务 → 直接返回 id（幂等）；否则先发 RUNNING 快照，
 *    再异步跑 work，成功落 SUCCESS、失败落 FAILED，finally 清 jobs；
 *  - Reporter：appendContent/appendReasoning/reportToolCall 直接更新快照（工具名去重）；
 *  - observeTask/observeBookTask：上游是 Flow，本端投影成「回调 + 退订函数」。
 *
 * TODO(接入)：
 *  1. AiArtifact 实体没有 STATUS_RUNNING/SUCCESS/FAILED 常量 → 本地常量 0/1/2（与实体字段语义一致，
 *     实体补常量后替换；GenerateChapterSummary/IdentifyBookCharacters 里已按 1 表示成功）；
 *  2. 上游 CoroutineScope(SupervisorJob()+IO) + Job.cancel：本端用「进行中的 Promise + cancelled 标记」，
 *     **无法抢占式取消**（JS 单线程没有协作取消点），cancel 只保证不覆盖终态快照；
 *  3. Flow<AiTaskSnapshot?> → 回调（subscribe 返回退订函数）；快照不可变，每次更新创建新实例。
 */
export class AiTaskSnapshot {
  id: string;
  taskType: string;
  bookUrl: string;
  chapterIndex: number | null;
  status: number;
  output: string | null;
  reasoning: string;
  toolNames: string[];
  errorMessage: string | null;

  constructor(id: string, taskType: string, bookUrl: string, chapterIndex: number | null, status: number,
    output: string | null = null, reasoning: string = '', toolNames: string[] = [],
    errorMessage: string | null = null) {
    this.id = id;
    this.taskType = taskType;
    this.bookUrl = bookUrl;
    this.chapterIndex = chapterIndex;
    this.status = status;
    this.output = output;
    this.reasoning = reasoning;
    this.toolNames = toolNames;
    this.errorMessage = errorMessage;
  }
}

/** 上游 interface AiTaskReporter */
export interface AiTaskReporter {
  appendContent(text: string): void;

  appendReasoning(text: string): void;

  reportToolCall(name: string): void;
}

class TaskReporterImpl implements AiTaskReporter {
  private readonly manager: AiTaskManager;
  private readonly taskId: string;

  constructor(manager: AiTaskManager, taskId: string) {
    this.manager = manager;
    this.taskId = taskId;
  }

  appendContent(text: string): void {
    this.manager.appendReporterContent(this.taskId, text);
  }

  appendReasoning(text: string): void {
    this.manager.appendReporterReasoning(this.taskId, text);
  }

  reportToolCall(name: string): void {
    this.manager.appendReporterToolCall(this.taskId, name);
  }
}

export class AiTaskManager {
  /** 上游 AiArtifact.STATUS_*（产品实体无常量，见 TODO 1）。 */
  static readonly STATUS_RUNNING: number = 0;
  static readonly STATUS_SUCCESS: number = 1;
  static readonly STATUS_FAILED: number = 2;

  private readonly aiArtifactGateway: AiArtifactGateway;
  private readonly snapshots: Map<string, AiTaskSnapshot> = new Map<string, AiTaskSnapshot>();
  private readonly running: Map<string, boolean> = new Map<string, boolean>();
  private readonly cancelled: Set<string> = new Set<string>();
  private readonly observers: Map<string, ((snapshot: AiTaskSnapshot | null) => void)[]> =
    new Map<string, ((snapshot: AiTaskSnapshot | null) => void)[]>();
  private readonly pending: Map<string, Promise<void>> = new Map<string, Promise<void>>();

  constructor(aiArtifactGateway: AiArtifactGateway) {
    this.aiArtifactGateway = aiArtifactGateway;
  }

  /** 上游 observeTask(taskId): Flow<AiTaskSnapshot?> → 回调 + 退订。 */
  observeTask(taskId: string, listener: (snapshot: AiTaskSnapshot | null) => void): () => void {
    return this.subscribe(taskId, listener);
  }

  /** 上游 observeBookTask(bookUrl, taskType, chapterIndex)：取最后一个匹配的快照。 */
  observeBookTask(bookUrl: string, taskType: string, chapterIndex: number | null,
    listener: (snapshot: AiTaskSnapshot | null) => void): () => void {
    const key: string = 'book:' + bookUrl + '|' + taskType + '|'
      + (chapterIndex === null ? '*' : chapterIndex.toString());
    return this.subscribe(key, listener);
  }

  /** 上游 fun cancel / Job.cancel（本端只能标记，见 TODO 2）。 */
  cancel(taskId: string): void {
    this.cancelled.add(taskId);
  }

  isRunning(taskId: string): boolean {
    return this.running.get(taskId) === true;
  }

  /**
   * 上游 submit(artifact, work): String——立即返回 id，任务在后台跑。
   * 同 id 活跃任务存在时直接返回（不重复启动）。
   */
  submit(artifact: AiArtifact, work: (reporter: AiTaskReporter) => Promise<string>): string {
    if (this.running.get(artifact.id) === true) {
      return artifact.id;
    }
    this.publish(AiTaskManager.toSnapshot(artifact, AiTaskManager.STATUS_RUNNING));
    this.running.set(artifact.id, true);
    const task: Promise<void> = this.runTask(artifact, work);
    // 上游是 scope.launch 分离执行；这里保留引用避免被当成未处理 rejection。
    this.pending.set(artifact.id, task);
    return artifact.id;
  }

  /** 等某个任务跑完（产品侧需要；上游 collect 快照即可，本端给测试/调用方一个确定点）。 */
  async awaitTask(taskId: string): Promise<void> {
    const task: Promise<void> | undefined = this.pending.get(taskId);
    if (task !== undefined) {
      await task;
    }
  }

  private async runTask(artifact: AiArtifact,
    work: (reporter: AiTaskReporter) => Promise<string>): Promise<void> {
    const running: AiArtifact = AiTaskManager.copyArtifact(artifact, AiTaskManager.STATUS_RUNNING,
      artifact.output, artifact.errorMessage, Date.now());
    try {
      await this.aiArtifactGateway.upsertArtifact(running);
      const reporter: AiTaskReporter = new TaskReporterImpl(this, artifact.id);
      const output: string = await work(reporter);
      const success: AiArtifact = AiTaskManager.copyArtifact(artifact, AiTaskManager.STATUS_SUCCESS,
        output, null, Date.now());
      await this.aiArtifactGateway.upsertArtifact(success);
      this.publish(this.withProgress(AiTaskManager.toSnapshot(success, success.status), artifact.id));
    } catch (error) {
      const message: string = error instanceof Error ? error.message : String(error);
      const failed: AiArtifact = AiTaskManager.copyArtifact(artifact, AiTaskManager.STATUS_FAILED,
        artifact.output, message, Date.now());
      await this.aiArtifactGateway.upsertArtifact(failed);
      this.publish(this.withProgress(AiTaskManager.toSnapshot(failed, failed.status), artifact.id));
    } finally {
      this.running.delete(artifact.id);
      this.cancelled.delete(artifact.id);
      this.pending.delete(artifact.id);
    }
  }

  // ---- 快照订阅与更新（上游 MutableStateFlow<Map<..>>） ----

  private subscribe(key: string, listener: (snapshot: AiTaskSnapshot | null) => void): () => void {
    const list: ((snapshot: AiTaskSnapshot | null) => void)[] =
      this.observers.get(key) === undefined ? [] : (this.observers.get(key) as ((snapshot: AiTaskSnapshot | null) => void)[]);
    list.push(listener);
    this.observers.set(key, list);
    listener(this.lookup(key));
    return (): void => {
      const current: ((snapshot: AiTaskSnapshot | null) => void)[] | undefined = this.observers.get(key);
      if (current !== undefined) {
        const index: number = current.indexOf(listener);
        if (index >= 0) {
          current.splice(index, 1);
        }
      }
    };
  }

  private lookup(key: string): AiTaskSnapshot | null {
    if (key.indexOf('book:') !== 0) {
      const snapshot: AiTaskSnapshot | undefined = this.snapshots.get(key);
      return snapshot === undefined ? null : snapshot;
    }
    const parts: string[] = key.substring(5).split('|');
    const bookUrl: string = parts[0];
    const taskType: string = parts[1];
    const chapterText: string = parts[2];
    let found: AiTaskSnapshot | null = null;
    for (const snapshot of this.snapshots.values()) {
      if (snapshot.bookUrl === bookUrl && snapshot.taskType === taskType
        && (chapterText === '*' || snapshot.chapterIndex === Number(chapterText))) {
        found = snapshot;
      }
    }
    return found;
  }

  private publish(snapshot: AiTaskSnapshot): void {
    this.snapshots.set(snapshot.id, snapshot);
    this.notify('book:' + snapshot.bookUrl + '|' + snapshot.taskType + '|'
      + (snapshot.chapterIndex === null ? '*' : snapshot.chapterIndex.toString()));
    this.notify(snapshot.id);
  }

  private notify(key: string): void {
    const list: ((snapshot: AiTaskSnapshot | null) => void)[] | undefined = this.observers.get(key);
    if (list === undefined) {
      return;
    }
    const snapshot: AiTaskSnapshot | null = this.lookup(key);
    for (const listener of list.slice()) {
      listener(snapshot);
    }
  }

  // ---- Reporter 回调（上游 Reporter.append*） ----

  appendReporterContent(taskId: string, text: string): void {
    if (this.cancelled.has(taskId)) {
      return;
    }
    const snapshot: AiTaskSnapshot | undefined = this.snapshots.get(taskId);
    if (snapshot === undefined) {
      return;
    }
    this.publish(AiTaskManager.copySnapshot(snapshot, (snapshot.output === null ? '' : snapshot.output) + text,
      snapshot.reasoning, snapshot.toolNames, snapshot.errorMessage));
  }

  appendReporterReasoning(taskId: string, text: string): void {
    if (this.cancelled.has(taskId)) {
      return;
    }
    const snapshot: AiTaskSnapshot | undefined = this.snapshots.get(taskId);
    if (snapshot === undefined) {
      return;
    }
    this.publish(AiTaskManager.copySnapshot(snapshot, snapshot.output, snapshot.reasoning + text,
      snapshot.toolNames, snapshot.errorMessage));
  }

  appendReporterToolCall(taskId: string, name: string): void {
    const snapshot: AiTaskSnapshot | undefined = this.snapshots.get(taskId);
    if (snapshot === undefined) {
      return;
    }
    const names: string[] = snapshot.toolNames.slice();
    if (names.indexOf(name) < 0) {
      names.push(name);
    }
    this.publish(AiTaskManager.copySnapshot(snapshot, snapshot.output, snapshot.reasoning, names,
      snapshot.errorMessage));
  }

  private withProgress(snapshot: AiTaskSnapshot, taskId: string): AiTaskSnapshot {
    const active: AiTaskSnapshot | undefined = this.snapshots.get(taskId);
    if (active === undefined) {
      return snapshot;
    }
    return AiTaskManager.copySnapshot(snapshot, snapshot.output, active.reasoning, active.toolNames,
      snapshot.errorMessage);
  }

  private static toSnapshot(artifact: AiArtifact, status: number): AiTaskSnapshot {
    return new AiTaskSnapshot(artifact.id, artifact.taskType, artifact.bookUrl, artifact.chapterIndex,
      status, artifact.output, '', [], artifact.errorMessage);
  }

  private static copySnapshot(snapshot: AiTaskSnapshot, output: string | null, reasoning: string,
    toolNames: string[], errorMessage: string | null): AiTaskSnapshot {
    return new AiTaskSnapshot(snapshot.id, snapshot.taskType, snapshot.bookUrl, snapshot.chapterIndex,
      snapshot.status, output, reasoning, toolNames, errorMessage);
  }

  /** 上游 artifact.copy(status=..., output=..., errorMessage=..., updatedAt=...)。 */
  private static copyArtifact(artifact: AiArtifact, status: number, output: string | null,
    errorMessage: string | null, updatedAt: number): AiArtifact {
    const copy: AiArtifact = new AiArtifact();
    copy.id = artifact.id;
    copy.taskType = artifact.taskType;
    copy.bookUrl = artifact.bookUrl;
    copy.contentHash = artifact.contentHash;
    copy.promptHash = artifact.promptHash;
    copy.modelProfileId = artifact.modelProfileId;
    copy.status = status;
    copy.output = output;
    copy.errorMessage = errorMessage;
    copy.schemaVersion = artifact.schemaVersion;
    copy.createdAt = artifact.createdAt;
    copy.updatedAt = updatedAt;
    return copy;
  }
}
