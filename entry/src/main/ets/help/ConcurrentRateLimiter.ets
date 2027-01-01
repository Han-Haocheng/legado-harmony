/**
 * 上游：app/src/main/java/io/legado/app/help/ConcurrentRateLimiter.kt（140 行）
 *
 * 更新并发率与访问并发判定。
 *
 * 平台替换（平台替身，档 4，登记见 docs/known-deviations.md「help 批 H2」）：
 *  - kotlinx.coroutines.delay(ms) → 默认可注入 delayImpl（setTimeout）；测试用 setDelayImpl 注入 VirtualDelay；
 *  - Thread.sleep(ms) → sleepBlocking 忙等（与 TS 参考实现同口径）；
 *  - java.util.concurrent.ConcurrentHashMap → Map（ArkTS 单线程事件循环下顺序等价，跨线程同步不在可证范围）；
 *  - synchronized(record) → 单线程顺序执行（去锁不改可见行为）；System.currentTimeMillis → Date.now。
 *  - 上游 `AnalyzeUrl.ConcurrentRecord`（data class）与 `exception.ConcurrentException` 尚未在各自
 *    上游文件落点，按 H1 的 TagColorPair 先例在本文件承载，字段/构造顺序与上游逐项一致，后续改引。
 */
import type { BaseSource } from '../data/entities/BaseSource';
import { NoStackTraceException } from '../service/localBook/import/Models';

/** 上游 AnalyzeUrl.ConcurrentRecord（data class 四字段） */
export class ConcurrentRecord {
  time: number;
  accessLimit: number;
  interval: number;
  frequency: number;

  constructor(time: number, accessLimit: number, interval: number, frequency: number) {
    this.time = time;
    this.accessLimit = accessLimit;
    this.interval = interval;
    this.frequency = frequency;
  }
}

/** 上游 exception/ConcurrentException.kt：NoStackTraceException(msg) + waitTime */
export class ConcurrentException extends NoStackTraceException {
  readonly waitTime: number;

  constructor(msg: string, waitTime: number) {
    super(msg);
    this.name = 'ConcurrentException';
    this.waitTime = waitTime;
  }
}

class NumberFormatError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'NumberFormatException';
  }
}

const INT_MIN: number = -2147483648;
const INT_MAX: number = 2147483647;

/** Kotlin String.toInt()：只接受可选符号 + 十进制数字，溢出抛 NumberFormatException */
function parseIntStrict(text: string): number {
  if (!/^[+-]?\d+$/.test(text)) {
    throw new NumberFormatError('For input string: "' + text + '"');
  }
  const value: number = Number(text);
  if (!Number.isFinite(value) || Math.floor(value) !== value || value < INT_MIN || value > INT_MAX) {
    throw new NumberFormatError('out of Int range: ' + text);
  }
  return value;
}

function parseIntOr(text: string, fallback: number): number {
  try {
    return parseIntStrict(text);
  } catch (error) {
    if (error instanceof NumberFormatError) {
      return fallback;
    }
    throw error;
  }
}

export type DelayImpl = (ms: number) => Promise<void>;

function realDelay(ms: number): Promise<void> {
  return new Promise<void>((resolve: () => void): void => {
    setTimeout(resolve, ms);
  });
}

let delayImpl: DelayImpl = realDelay;

export function setDelayImpl(impl: DelayImpl): void {
  delayImpl = impl;
}

export function resetDelayImpl(): void {
  delayImpl = realDelay;
}

/** ArkTS 没有同步 sleep：阻塞入口用忙等保持与 Thread.sleep 相同的先后顺序 */
export function sleepBlocking(ms: number): void {
  const end: number = Date.now() + ms;
  while (Date.now() < end) {
    // busy wait
  }
}

export class ConcurrentRateLimiter {
  static readonly concurrentRecordMap: Map<string, ConcurrentRecord> = new Map<string, ConcurrentRecord>();

  private readonly concurrentRate: string | null;
  private readonly key: string | null;

  constructor(source: BaseSource | null) {
    this.concurrentRate = source === null ? null : source.concurrentRate;
    this.key = source === null ? null : source.getKey();
  }

  /** companion object updateConcurrentRate：解析失败时保留原记录；无记录时保持无记录 */
  static updateConcurrentRate(key: string, concurrentRate: string): void {
    const existing: ConcurrentRecord | null = ConcurrentRateLimiter.concurrentRecordMap.get(key) ?? null;
    let next: ConcurrentRecord | null = existing;
    try {
      const rateIndex: number = concurrentRate.indexOf('/');
      if (rateIndex > 0) {
        const accessLimit: number = parseIntStrict(concurrentRate.slice(0, rateIndex));
        const interval: number = parseIntStrict(concurrentRate.slice(rateIndex + 1));
        if (accessLimit <= 0 || interval <= 0) {
          throw new NumberFormatError('accessLimit/interval must be positive');
        }
        next = new ConcurrentRecord(
          existing === null ? Date.now() : existing.time,
          accessLimit,
          interval,
          existing === null ? 0 : existing.frequency
        );
      } else if (parseIntStrict(concurrentRate) > 0) {
        const interval: number = parseIntStrict(concurrentRate);
        next = new ConcurrentRecord(
          existing === null ? Date.now() : existing.time,
          1,
          interval,
          existing === null ? 0 : existing.frequency
        );
      } else {
        next = existing;
      }
    } catch (error) {
      if (!(error instanceof NumberFormatError)) {
        throw error;
      }
      next = existing;
    }
    if (next === null) {
      ConcurrentRateLimiter.concurrentRecordMap.delete(key);
    } else {
      ConcurrentRateLimiter.concurrentRecordMap.set(key, next);
    }
  }

  private fetchStart(): ConcurrentRecord | null {
    const rate: string | null = this.concurrentRate;
    if (rate === null || rate.length === 0 || rate === '0') {
      return null;
    }
    const key: string | null = this.key;
    if (key === null) {
      return null;
    }
    const map: Map<string, ConcurrentRecord> = ConcurrentRateLimiter.concurrentRecordMap;
    const existing: ConcurrentRecord | undefined = map.get(key);
    if (existing === undefined) {
      const rateIndex: number = rate.indexOf('/');
      let created: ConcurrentRecord;
      if (rateIndex > 0) {
        created = new ConcurrentRecord(
          Date.now(),
          parseIntOr(rate.slice(0, rateIndex), 1),
          parseIntOr(rate.slice(rateIndex + 1), 0),
          1
        );
      } else {
        created = new ConcurrentRecord(Date.now(), 1, parseIntOr(rate, 0), 1);
      }
      map.set(key, created);
      return created;
    }
    const waitTime: number = ConcurrentRateLimiter.advance(existing);
    if (waitTime > 0) {
      throw new ConcurrentException('根据并发率还需等待' + String(waitTime) + '毫秒才可以访问', waitTime);
    }
    return existing;
  }

  // synchronized(fetchRecord) 的函数体（单线程等价；跨线程需外部互斥）
  private static advance(record: ConcurrentRecord): number {
    const nextTime: number = record.time + record.interval;
    const nowTime: number = Date.now();
    if (nowTime >= nextTime) {
      record.time = nowTime;
      record.frequency = 1;
      return 0;
    }
    if (record.frequency < record.accessLimit) {
      record.frequency = record.frequency + 1;
      return 0;
    }
    return nextTime - nowTime;
  }

  async getConcurrentRecord(): Promise<ConcurrentRecord | null> {
    for (;;) {
      try {
        return this.fetchStart();
      } catch (error) {
        if (error instanceof ConcurrentException) {
          await delayImpl(error.waitTime);
        } else {
          throw error;
        }
      }
    }
  }

  getConcurrentRecordBlocking(): ConcurrentRecord | null {
    for (;;) {
      try {
        return this.fetchStart();
      } catch (error) {
        if (error instanceof ConcurrentException) {
          sleepBlocking(error.waitTime);
        } else {
          throw error;
        }
      }
    }
  }

  async withLimit<T>(block: () => T): Promise<T> {
    await this.getConcurrentRecord();
    return block();
  }

  withLimitBlocking<T>(block: () => T): T {
    this.getConcurrentRecordBlocking();
    return block();
  }
}
