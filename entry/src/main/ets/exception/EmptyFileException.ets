/**
 * 文件为空异常（逻辑层 1:1）。上游：app/src/main/java/io/legado/app/exception/EmptyFileException.kt（5 行），
 * pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd。
 *
 * 上游：class EmptyFileException(msg: String) : NoStackTraceException(msg)
 * 同 PR 收口：service/localBook/import/Models.ets 与 service/localBook/Utils.ets 两处内联副本删除。
 */
import { NoStackTraceException } from './NoStackTraceException';

export class EmptyFileException extends NoStackTraceException {
  constructor(msg: string) {
    super(msg);
    this.name = 'EmptyFileException';
  }
}
