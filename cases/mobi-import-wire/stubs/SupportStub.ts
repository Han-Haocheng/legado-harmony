// 支撑面重放替身（mobi-import-wire，非产品树）：AppDatabase / Logger / LocalBook / MD5 / 正则兼容 / BookType。
// 可证范围：ImportService 日志、事务包裹（withTransaction 直接执行回调）与 BookExtensions 依赖的壳。
// 失效范围：真实 RDB 事务、LocalBook 规划与正则语义。
export class AppDatabase {
  static getStore(): Record<string, unknown> { return { __replayFakeStore: true }; }
  static async withTransaction(fn: () => Promise<void>): Promise<void> { return await fn(); }
}
const replayLogs: string[] = [];
export class Logger {
  static error(message: string): void { replayLogs.push('[E] ' + message); }
  static warn(message: string): void { replayLogs.push('[W] ' + message); }
  static info(message: string): void { replayLogs.push('[I] ' + message); }
}
export function drainReplayLogs(): string[] {
  const out: string[] = replayLogs.slice();
  replayLogs.length = 0;
  return out;
}
export class LocalBook {}
export function md5Encode16(input: string): string { return 'md5stub:' + input; }
export function compileRuleRegex(_pattern: string): RegExp { return /(?:)/; }
export function hasMatch(_re: RegExp, _value: string): boolean { return false; }
export const BookType: Record<string, unknown> = {};
export class ConvertUtils {
  static formatFileSize(length: number): string {
    return String(length) + ' B';
  }
}
