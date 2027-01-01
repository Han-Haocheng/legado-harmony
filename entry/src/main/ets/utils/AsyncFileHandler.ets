/**
 * 上游 utils/AsyncFileHandler.kt（18 行）1:1 落地：异步文件日志 handler。
 *
 * 平台边界（B 档平台替身，登记见 docs/known-deviations.md）：
 *  - java.util.logging.FileHandler / LogRecord / Formatter / Handler → 本文件同名子集替身
 *    （LogHandler → FileHandler → AsyncFileHandler；LogRecord{level,message}；Formatter.format）；
 *  - java.util.logging.Level 整数常量：ALL=-2147483648 / OFF=2147483647 / WARNING=900 / INFO=800；
 *  - io.legado.app.help.globalExecutor.execute → HandlerUtils.executeGlobal（默认 setTimeout(task, 0)）；
 *    上游 `super.publish(record)` → doPublish(record)（经 formatter 写文件，不重复走 isLoggable 门）。
 * 失效范围：不支持 `%g`/`%u`/`%t` 文件名模板、不支持 XMLFormatter/字符集/轮转/编码选项；
 *   FileHandler(pattern) 直接把 pattern 当文件路径追加写入（LogUtils 传入的就是完整路径）。
 */
import { fileIo as fs } from '@kit.CoreFileKit';
import { executeGlobal } from './HandlerUtils';

export const LEVEL_ALL: number = -2147483648;
export const LEVEL_OFF: number = 2147483647;
export const LEVEL_WARNING: number = 900;
export const LEVEL_INFO: number = 800;
export const LEVEL_FINE: number = 500;

/** java.util.logging.LogRecord 的最小子集。 */
export class LogRecord {
  level: number;
  message: string;

  constructor(level: number, message: string) {
    this.level = level;
    this.message = message;
  }
}

/** java.util.logging.Formatter 的最小子集。 */
export abstract class Formatter {
  abstract format(record: LogRecord): string;
}

/** java.util.logging.Handler 的最小子集（默认 level=ALL，与 JDK 实测一致）。 */
export abstract class LogHandler {
  level: number = LEVEL_ALL;
  formatter: Formatter | null = null;

  isLoggable(record: LogRecord | null): boolean {
    if (record === null) {
      return false;
    }
    return record.level >= this.level;
  }

  abstract publish(record: LogRecord | null): void;
  abstract close(): void;
}

/** java.util.logging.Logger 的最小子集（默认有效级别 INFO：isLoggable(INFO)=true, FINE=false）。 */
export class JulLogger {
  private readonly name: string;
  private readonly handlers: LogHandler[] = [];

  constructor(name: string) {
    this.name = name;
  }

  getName(): string {
    return this.name;
  }

  addHandler(handler: LogHandler): void {
    this.handlers.push(handler);
  }

  removeHandler(handler: LogHandler): void {
    const index: number = this.handlers.indexOf(handler);
    if (index >= 0) {
      this.handlers.splice(index, 1);
    }
  }

  getHandlers(): LogHandler[] {
    return this.handlers.slice();
  }

  isLoggable(level: number): boolean {
    return level >= LEVEL_INFO;
  }

  log(level: number, message: string): void {
    if (!this.isLoggable(level)) {
      return;
    }
    const record: LogRecord = new LogRecord(level, message);
    for (let i: number = 0; i < this.handlers.length; i++) {
      this.handlers[i].publish(record);
    }
  }
}

/** java.util.logging.FileHandler 的替身：formatter.format(record) 原样追加写入 pattern 指向的文件。 */
export class FileHandler extends LogHandler {
  protected readonly pattern: string;

  constructor(pattern: string) {
    super();
    this.pattern = pattern;
  }

  /** 上游 `super.publish(record)` 的落点（Formatter 输出原样写文件，不额外补换行）。 */
  doPublish(record: LogRecord): void {
    if (!this.isLoggable(record)) {
      return;
    }
    const formatter: Formatter | null = this.formatter;
    const text: string = formatter !== null ? formatter.format(record) : record.message + '\n';
    this.write(text);
  }

  publish(record: LogRecord | null): void {
    if (record === null) {
      return;
    }
    this.doPublish(record);
  }

  protected write(text: string): void {
    try {
      const file = fs.openSync(this.pattern, fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.APPEND);
      try {
        fs.writeSync(file.fd, text);
      } finally {
        fs.closeSync(file);
      }
    } catch (e) {
      // 上游 StreamHandler 写失败打 ErrorManager 而不向调用方抛；本端吞掉，不影响业务。
    }
  }

  close(): void {
  }
}

/** 上游 class AsyncFileHandler(pattern: String) : FileHandler(pattern)：publish 投递 globalExecutor 异步落盘。 */
export class AsyncFileHandler extends FileHandler {
  constructor(pattern: string) {
    super(pattern);
  }

  publish(record: LogRecord | null): void {
    if (!this.isLoggable(record)) {
      return;
    }
    const rec: LogRecord = record as LogRecord;
    executeGlobal(() => {
      this.doPublish(rec);
    });
  }
}
