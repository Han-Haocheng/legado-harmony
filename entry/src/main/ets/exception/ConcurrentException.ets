/**
 * 并发限流异常（逻辑层 1:1）。上游：
 * app/src/main/java/io/legado/app/exception/ConcurrentException.kt（7 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游：class ConcurrentException(msg: String, val waitTime: Long) : NoStackTraceException(msg)
 * waitTime 保留同名公开只读字段；Kotlin Long → ArkTS number。
 * 同 PR 收口：model/CacheBookModel.ets 的按 error.name 判定改为 instanceof 本类。
 */
import { NoStackTraceException } from './NoStackTraceException';

export class ConcurrentException extends NoStackTraceException {
  readonly waitTime: number;

  constructor(msg: string, waitTime: number) {
    super(msg);
    this.name = 'ConcurrentException';
    this.waitTime = waitTime;
  }
}
