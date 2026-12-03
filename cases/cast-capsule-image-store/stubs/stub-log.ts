// 平台替身：utils/AppLog。日志不参与断言。
export class Logger {
  static info(_message: string): void {}
  static warn(_message: string): void {}
  static error(_message: string): void {}
  static debug(_message: string): void {}
}
