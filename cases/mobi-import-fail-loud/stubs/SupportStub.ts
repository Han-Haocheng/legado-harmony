// 支撑面重放替身：AppDatabase / Logger / LocalBook / MD5 / 正则兼容 / BookType。
// Logger 记入内存供重放读出；其余只保证 import 可解析，拒识路径不触达其方法。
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
  const out = replayLogs.slice();
  replayLogs.length = 0;
  return out;
}
export class LocalBook {}
export function md5Encode16(input: string): string { return 'md5stub:' + input; }
export function compileRuleRegex(_pattern: string): RegExp { return /(?:)/; }
export function hasMatch(_re: RegExp, _value: string): boolean { return false; }
export const BookType: Record<string, unknown> = {};

/** case 替身：BookExtensions 的 ConvertUtils.formatFileSize 依赖（本 case 拒识/导入路径不断言大小展示文本）。 */
export class ConvertUtils {
  static formatFileSize(length: number): string {
    return String(length) + ' B';
  }
}
