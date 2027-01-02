// 边界替身：utils/AppLog 的 Logger（记录到 probe；与 Kotlin 侧 LogUtils.e 同文案前缀）。
import { record } from './probe';

export class Logger {
  static info(message: string): void {
    record('log.i:' + message);
  }

  static warn(message: string): void {
    record('log.w:' + message);
  }

  static error(message: string): void {
    record('log.e:' + message);
  }
}
