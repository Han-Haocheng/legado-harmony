/**
 * 系统 TTS 排队窗口（逻辑层 A 档，1:1）。上游：
 * app/src/main/java/io/legado/app/service/SystemTtsSpeechWindow.kt（85 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游：SPEECH_WINDOW_DEPTH = 3；private SPEECH_STATE_EPSILON = 0.001f；
 * data class CueSpeechState(engineId, voiceName, rate, pitch)；
 * canSpeakInSameEngineState(applied, next)；SystemTtsSpeechWindow(capacity = 3)
 * （LinkedHashSet<Int> queued；session；size/isFull/hasPending；reset/clear/contains/add/complete）。
 *
 * 形状映射：
 *  - internal → export（ArkTS 无模块内可见性对等物）；
 *  - Kotlin Float → number，构造时以 Math.fround 收为 float32，减法与 epsilon 同用 Math.fround
 *    复刻 Kotlin Float 运算的舍入（可在 1e-3 容差边界与上游逐项同值）；
 *  - data class → 类 + readonly 字段 + clone()（上游 copy() 等价；equals/hashCode/toString 不转写）；
 *  - LinkedHashSet<Int> → Set<number>（JS Set 同样保持插入序、add 已存在不移动、delete 返回是否存在）；
 *  - @Synchronized → 单 isolate 无抢占式并发下不加锁（平台替身 B 档：可证=单线程方法序列与上游持锁结果
 *    一致；失效=不提供跨线程/多 isolate 互斥，见 docs/known-deviations.md「其余逻辑根批 M-3」）。
 *
 * 本文件当前无产品调用点（本地 TTSReadAloudService 的 speechWindow 预取窗口尚未移植，见该文件头「未搬」）。
 */
export const SPEECH_WINDOW_DEPTH: number = 3;

/** 语速/音高由 Float 运算得出，相等比较必须留余量（上游 private const val SPEECH_STATE_EPSILON = 0.001f）。 */
const SPEECH_STATE_EPSILON: number = Math.fround(0.001);

/** 会话号初值（上游 Int.MIN_VALUE = -2147483648）。 */
const INT_MIN_VALUE: number = -2147483648;

/** 一句送进引擎时需要的引擎级状态（上游 internal data class CueSpeechState）。 */
export class CueSpeechState {
  readonly engineId: string;
  readonly voiceName: string;
  /** 上游 rate: Float（float32 收窄） */
  readonly rate: number;
  /** 上游 pitch: Float（float32 收窄） */
  readonly pitch: number;

  constructor(engineId: string, voiceName: string, rate: number, pitch: number) {
    this.engineId = engineId;
    this.voiceName = voiceName;
    this.rate = Math.fround(rate);
    this.pitch = Math.fround(pitch);
  }

  /** 上游 data class copy() */
  clone(): CueSpeechState {
    return new CueSpeechState(this.engineId, this.voiceName, this.rate, this.pitch);
  }
}

/** 下一句能不能在当前引擎状态下直接排队：换引擎、换音色、改语速或音高都不行。 */
export function canSpeakInSameEngineState(applied: CueSpeechState, next: CueSpeechState): boolean {
  return applied.engineId === next.engineId &&
    applied.voiceName === next.voiceName &&
    Math.abs(Math.fround(applied.rate - next.rate)) < SPEECH_STATE_EPSILON &&
    Math.abs(Math.fround(applied.pitch - next.pitch)) < SPEECH_STATE_EPSILON;
}

/**
 * 已经送进引擎、还没回调完的句子。只记下标，不记文本。
 * 上游每个方法 @Synchronized；本端单 isolate 顺序执行，不设锁（见文件头平台替身口径）。
 */
export class SystemTtsSpeechWindow {
  private readonly capacity: number;
  private readonly queued: Set<number> = new Set<number>();
  private sessionValue: number = INT_MIN_VALUE;

  constructor(capacity: number = SPEECH_WINDOW_DEPTH) {
    this.capacity = capacity;
  }

  /** 归属的播放会话号：换会话后旧窗口里的句子一律作废（上游 private set）。 */
  get session(): number {
    return this.sessionValue;
  }

  get size(): number {
    return this.queued.size;
  }

  get isFull(): boolean {
    return this.queued.size >= this.capacity;
  }

  get hasPending(): boolean {
    return this.queued.size > 0;
  }

  reset(session: number): void {
    this.sessionValue = session;
    this.queued.clear();
  }

  clear(): void {
    this.sessionValue = INT_MIN_VALUE;
    this.queued.clear();
  }

  contains(cueIndex: number): boolean {
    return this.queued.has(cueIndex);
  }

  add(cueIndex: number): void {
    this.queued.add(cueIndex);
  }

  /** 这句是否原本就在窗口里；已经消费过（重复回调）返回 false。 */
  complete(cueIndex: number): boolean {
    return this.queued.delete(cueIndex);
  }
}
