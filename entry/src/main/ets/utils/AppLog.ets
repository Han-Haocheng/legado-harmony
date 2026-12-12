import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN: number = 0x0001;
const TAG: string = 'Legado';

/**
 * 运行日志环形缓冲（上游 AppLog 的 LogUtils 缓冲等价物，容量 200 条）。
 * 书架管理页「日志」弹层（上游 AppLogSheet）从这里读数；超出容量丢最旧一条。
 */
const LOG_CAPACITY: number = 200;
const logLines: string[] = [];

function pad2(value: number): string {
  return value < 10 ? '0' + value.toString() : value.toString();
}

function record(level: string, message: string): void {
  const now: Date = new Date();
  const stamp: string = pad2(now.getHours()) + ':' + pad2(now.getMinutes()) + ':'
    + pad2(now.getSeconds());
  logLines.push('[' + stamp + '][' + level + '] ' + message);
  if (logLines.length > LOG_CAPACITY) {
    logLines.splice(0, logLines.length - LOG_CAPACITY);
  }
}

export class Logger {
  static info(message: string): void {
    record('I', message);
    hilog.info(DOMAIN, TAG, '%{public}s', message);
  }

  static warn(message: string): void {
    record('W', message);
    hilog.warn(DOMAIN, TAG, '%{public}s', message);
  }

  static error(message: string): void {
    record('E', message);
    hilog.error(DOMAIN, TAG, '%{public}s', message);
  }

  /** 管理页日志弹层读取：当前缓冲快照（旧→新）。 */
  static snapshot(): string[] {
    return logLines.slice();
  }

  /** 清空缓冲（上游 AppLogSheet 的 clearAllLogs 等价物）。 */
  static clear(): void {
    logLines.splice(0, logLines.length);
  }
}
