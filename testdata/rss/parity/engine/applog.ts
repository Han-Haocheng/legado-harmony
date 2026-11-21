/** 重放用的日志门面：生产侧是 @kit.PerformanceAnalysisKit 的 hilog。 */
export class Logger {
  static info(_message: string): void {}
  static warn(_message: string): void {}
  static error(_message: string): void {}
}
