// 重放替身（不是产品代码）：Logger 只吞日志，产品侧语义不受影响。
export class Logger {
  static warn(msg: string): void {
    void msg;
  }
  static error(msg: string): void {
    void msg;
  }
}
