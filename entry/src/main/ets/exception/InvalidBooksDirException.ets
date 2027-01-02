/**
 * 无效书籍目录异常（逻辑层 1:1）。上游：
 * app/src/main/java/io/legado/app/exception/InvalidBooksDirException.kt（3 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游：class InvalidBooksDirException(msg: String) : NoStackTraceException(msg)
 */
import { NoStackTraceException } from './NoStackTraceException';

export class InvalidBooksDirException extends NoStackTraceException {
  constructor(msg: string) {
    super(msg);
    this.name = 'InvalidBooksDirException';
  }
}
