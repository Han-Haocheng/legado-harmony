/**
 * J2：主线程侧同步 JS 引擎客户端。
 *
 * 关键点（J0/J1 真机实测）：
 *  - ArkTS 主线程**支持** SharedArrayBuffer + Atomics.wait 阻塞。这一点和浏览器主线程
 *    不同（浏览器会抛 TypeError），是这套同步语义能成立的前提。
 *  - 代价：求值期间主线程被阻塞。单次规则 JS 实测 0.01–0.1ms，超时打断 0.02ms 生效，
 *    所以阻塞时间是毫秒级；但预算硬上限压到 2.6s（AppFreeze THREAD_BLOCK_3S 之前）。
 *  - 超时/Worker 卡死：Atomics.wait 返回 timed-out → terminate 掉 Worker 并标记需要重建，
 *    下一次调用重新拉起，主线程不会被永久挂住。
 */
import { worker } from '@kit.ArkTS';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { JsWorkerRequest, JsWorkerReply, JsRuntimeOptions, JsWorkerRequestKind,
  JS_SAB_BYTES, JS_SAB_STATE_INDEX, JS_SAB_LENGTH_INDEX, JS_SAB_PAYLOAD_OFFSET,
  JS_WAIT_MARGIN_MS, JS_MAX_BLOCK_MS } from './JsEngineProtocol';
import { JsEngineUnavailableError } from './JsEngineError';

const DOMAIN: number = 0x4a33;
const TAG: string = 'JsEngineClient';

export class JsEngineClient {
  private static sharedInstance: JsEngineClient | null = null;

  private threadWorker: worker.ThreadWorker | null = null;
  private sab: SharedArrayBuffer;
  private i32: Int32Array;
  private bytes: Uint8Array;
  private decoder: util.TextDecoder = util.TextDecoder.create('utf-8', { fatal: false });
  private seq: number = 0;
  private options: JsRuntimeOptions = new JsRuntimeOptions();
  /** Worker 是否已经拿着 runtime（避免每次求值都发 init）。 */
  private ready: boolean = false;
  private started: boolean = false;

  constructor() {
    this.sab = new SharedArrayBuffer(JS_SAB_BYTES);
    this.i32 = new Int32Array(this.sab);
    this.bytes = new Uint8Array(this.sab);
  }

  static shared(): JsEngineClient {
    if (JsEngineClient.sharedInstance === null) {
      JsEngineClient.sharedInstance = new JsEngineClient();
    }
    return JsEngineClient.sharedInstance;
  }

  setOptions(options: JsRuntimeOptions): void {
    this.options = options;
  }

  /** Worker 是否活着（只用于诊断/自检）。 */
  isStarted(): boolean {
    return this.started && this.threadWorker !== null;
  }

  private startWorker(): void {
    // 路径必须是字面量：ArkTS 编译器只对 `new worker.ThreadWorker('...')` 里的字面量
    // 生成 worker 模块记录（modules.abc 里的 entry/ets/... 键）。传一个常量/变量不会报错，
    // 但运行时 createWorker 会报 "The worker file path is invalid"。
    const w = new worker.ThreadWorker('entry/ets/workers/JsEngineWorker.ets');
    w.onmessageerror = (): void => {
      hilog.error(DOMAIN, TAG, '%{public}s', 'main: worker message error');
    };
    w.onexit = (code: number): void => {
      hilog.warn(DOMAIN, TAG, 'main: worker exit code=%{public}d', code);
      this.threadWorker = null;
      this.ready = false;
      this.started = false;
    };
    this.threadWorker = w;
    this.started = true;
  }

  /** 丢掉当前 Worker（卡死恢复）。下次调用重新拉起。 */
  private dropWorker(): void {
    const w = this.threadWorker;
    this.threadWorker = null;
    this.ready = false;
    this.started = false;
    if (w !== null) {
      try {
        w.terminate();
      } catch (e) {
        hilog.warn(DOMAIN, TAG, 'main: terminate failed %{public}s', JSON.stringify(e));
      }
    }
  }

  /**
   * 一次同步往返。返回 Worker 回包；卡死时抛 JsEngineUnavailableError（并已重建 Worker）。
   */
  private roundTrip(req: JsWorkerRequest, blockMs: number): JsWorkerReply {
    if (this.threadWorker === null) {
      this.startWorker();
    }
    const w = this.threadWorker;
    if (w === null) {
      throw new JsEngineUnavailableError('js worker could not be created');
    }
    Atomics.store(this.i32, JS_SAB_STATE_INDEX, 0);
    Atomics.store(this.i32, JS_SAB_LENGTH_INDEX, 0);
    req.sab = this.sab;
    req.seq = ++this.seq;
    try {
      w.postMessage(req);
    } catch (e) {
      this.dropWorker();
      throw new JsEngineUnavailableError('postMessage to js worker failed: ' + JSON.stringify(e));
    }
    const waitResult: string = Atomics.wait(this.i32, JS_SAB_STATE_INDEX, 0, blockMs);
    if (waitResult === 'timed-out') {
      // 引擎侧打断失效或 Worker 被调度饿死：主线程不能无限等。
      this.dropWorker();
      throw new JsEngineUnavailableError('js worker did not answer within ' + blockMs + ' ms');
    }
    const len: number = Atomics.load(this.i32, JS_SAB_LENGTH_INDEX);
    if (len <= 0) {
      return new JsWorkerReply();
    }
    const slice: Uint8Array = this.bytes.subarray(JS_SAB_PAYLOAD_OFFSET, JS_SAB_PAYLOAD_OFFSET + len);
    const text: string = this.decoder.decodeToString(slice, { stream: false });
    try {
      return JSON.parse(text) as JsWorkerReply;
    } catch (e) {
      throw new JsEngineUnavailableError('malformed js worker reply: ' + text.substring(0, 200));
    }
  }

  private initOnce(): void {
    if (this.ready) {
      return;
    }
    const req = new JsWorkerRequest();
    req.kind = JsWorkerRequestKind.INIT;
    req.options = this.options;
    const reply: JsWorkerReply = this.roundTrip(req, JS_MAX_BLOCK_MS);
    if (!reply.ok) {
      this.dropWorker();
      throw new JsEngineUnavailableError('js runtime init failed: ' + reply.errorMessage);
    }
    this.ready = true;
  }

  /**
   * 同步求值。bindingsJson 是 JSON 对象文本，键会成为本次调用的 JS 全局变量。
   * 返回值原样透传（ok=false 表示 JS 抛错，由调用方决定抛什么异常）。
   */
  evalSync(source: string, bindingsJson: string, timeoutMs: number, filename: string): JsWorkerReply {
    this.initOnce();
    const budget: number = Math.min(timeoutMs + JS_WAIT_MARGIN_MS, JS_MAX_BLOCK_MS);
    const req = new JsWorkerRequest();
    req.kind = JsWorkerRequestKind.EVAL;
    req.source = source;
    req.bindingsJson = bindingsJson;
    req.timeoutMs = timeoutMs;
    req.filename = filename;
    const reply: JsWorkerReply = this.roundTrip(req, budget);
    if (reply.seq !== this.seq) {
      // 回包错位（理论上不会发生：主线程串行 + 单 Worker）。
      throw new JsEngineUnavailableError('js worker reply out of order');
    }
    return reply;
  }

  /** 重置 Worker 内的 runtime（丢弃 JSContext 里的全局状态）。 */
  resetRuntime(): boolean {
    if (!this.ready) {
      return false;
    }
    const req = new JsWorkerRequest();
    req.kind = JsWorkerRequestKind.RESET;
    const reply: JsWorkerReply = this.roundTrip(req, JS_MAX_BLOCK_MS);
    return reply.ok;
  }

  /** L3 接口占位：把宿主对象名注册进 Worker 的 runtime。 */
  registerHostObject(name: string): boolean {
    this.initOnce();
    const req = new JsWorkerRequest();
    req.kind = JsWorkerRequestKind.HOST;
    req.hostName = name;
    const reply: JsWorkerReply = this.roundTrip(req, JS_MAX_BLOCK_MS);
    return reply.ok;
  }

  /** 诊断用：runtime 内存占用等。 */
  statsJson(): string {
    this.initOnce();
    const req = new JsWorkerRequest();
    req.kind = JsWorkerRequestKind.STATS;
    const reply: JsWorkerReply = this.roundTrip(req, JS_MAX_BLOCK_MS);
    return reply.ok ? reply.valueJson : '';
  }

  /** 关闭 Worker（测试/退出用）。 */
  shutdown(): void {
    this.dropWorker();
  }
}
