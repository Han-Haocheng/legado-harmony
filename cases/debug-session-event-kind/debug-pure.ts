/**
 * cases/debug-session-event-kind/debug-pure.ts
 *
 * 从 entry/src/main/ets/model/Debug.ets 逐字复制的「纯函数部分」：
 *   - DebugEventKind 的 7 个枚举值（字符串常量）
 *   - DebugEventKind.isSourcePayload / isTerminal
 *   - Debug.kindOf(state)（原为 private static，这里提成模块函数，分支与返回值一字未改）
 * 只改了去除 export 依赖（本文件不 import 任何产品代码），逻辑不改。
 */

export class DebugEventKind {
  static readonly Message: string = 'Message';
  static readonly SearchSource: string = 'SearchSource';
  static readonly InfoSource: string = 'InfoSource';
  static readonly TocSource: string = 'TocSource';
  static readonly ContentSource: string = 'ContentSource';
  static readonly Error: string = 'Error';
  static readonly Completed: string = 'Completed';

  static isSourcePayload(kind: string): boolean {
    return kind === DebugEventKind.SearchSource || kind === DebugEventKind.InfoSource ||
      kind === DebugEventKind.TocSource || kind === DebugEventKind.ContentSource;
  }

  static isTerminal(kind: string): boolean {
    return kind === DebugEventKind.Error || kind === DebugEventKind.Completed;
  }
}

export function kindOf(state: number): string {
  if (state === -1) {
    return DebugEventKind.Error;
  }
  if (state === 10) {
    return DebugEventKind.SearchSource;
  }
  if (state === 20) {
    return DebugEventKind.InfoSource;
  }
  if (state === 30) {
    return DebugEventKind.TocSource;
  }
  if (state === 40) {
    return DebugEventKind.ContentSource;
  }
  if (state === 1000) {
    return DebugEventKind.Completed;
  }
  return DebugEventKind.Message;
}
