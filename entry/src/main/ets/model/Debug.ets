// Kotlin 源: app/src/main/java/io/legado/app/model/Debug.kt
//
// 上游 Debug 是「书源调试」的日志门面：把解析过程的每条日志（状态分类、HTML 预览、相对开始时间）
// 推给调试页的 Flow<Event>；没有活跃会话时只写 logcat。与 utils/RssDebug（RSS 专用）并列，两者不合并。
//
// 平台差异（C 类替身，已登记口径）：
//  - 鸿蒙端暂无「书源调试」页面与 Flow 会话，activeSession / Session / startDebug / cancel 整块未移植；
//  - log 只做：格式化（isHtml -> HtmlFormatter.format）+ 环形缓冲（供后续调试页轮询）+ 可选 hilog；
//  - hasActiveSession 恒 false —— 上游据此跳过「发现页 JSON 规范性检查」这类纯调试动作。
//
// 可证范围：日志文本、状态码分类（-1/10/20/30/40/1000）、相对时间格式与上游一致。
// 失效范围：依赖 Debug.startDebug/Event Flow 的 UI 呈现能力（本端尚无调试页）。
import { HtmlFormatter } from '../utils/HtmlFormatter';
import { Logger } from '../utils/AppLog';

/** 上游 Debug.EventKind（state 数字 -> 分类） */
export class DebugEventKind {
  static readonly Error: string = 'Error';
  static readonly SearchSource: string = 'SearchSource';
  static readonly InfoSource: string = 'InfoSource';
  static readonly TocSource: string = 'TocSource';
  static readonly ContentSource: string = 'ContentSource';
  static readonly Completed: string = 'Completed';
  static readonly Message: string = 'Message';
}

/** 上游 Debug.Event 的日志切片（不带 Flow，供后续调试页取用） */
export class DebugEvent {
  kind: string = DebugEventKind.Message;
  message: string = '';
  timestamp: number = 0;
  elapsedMillis: number = 0;
}

/** 日志门面；用法与上游 Debug.log(sourceUrl, msg, print, isHtml, showTime, state) 同位对齐 */
export class Debug {
  private static readonly MAX_EVENTS: number = 500;
  private static events: DebugEvent[] = [];
  private static verbose: boolean = false;
  private static startTime: number = Date.now();

  /** 上游 val hasActiveSession：没有调试会话，恒 false */
  static hasActiveSession(): boolean {
    return false;
  }

  /** 平台补充：是否同步写 hilog（默认关，避免解析过程刷屏；调试页接管后由它轮询缓冲） */
  static setVerbose(verbose: boolean): void {
    Debug.verbose = verbose;
  }

  /**
   * 上游 fun log(sourceUrl: String?, msg: String = "", print: Boolean = true,
   *   isHtml: Boolean = false, showTime: Boolean = true, state: Int = 1)
   *
   * print 语义：上游只在 debugSource == sourceUrl 时推给会话（且 print 为真）；
   * 本端没有会话，print=false 表示「这条只是过程日志、不写缓冲」——与上游打印条件的
   * 业务用法（BookContent 的 printLog 开关）保持一致，避免把每页正文都堆进缓冲。
   */
  static log(sourceUrl: string | null, msg: string = '', print: boolean = true, isHtml: boolean = false,
    showTime: boolean = true, state: number = 1): void {
    const message: string = isHtml ? HtmlFormatter.format(msg) : msg;
    const event: DebugEvent = new DebugEvent();
    event.kind = Debug.kindOf(state);
    event.message = message;
    event.timestamp = Date.now();
    event.elapsedMillis = event.timestamp - Debug.startTime;
    if (Debug.verbose) {
      Logger.info(showTime ? '[' + Debug.timeText(event.elapsedMillis) + '] ' + sourceUrl + ' ' + message
        : sourceUrl + ' ' + message);
    }
    if (!print) {
      return;
    }
    Debug.events.push(event);
    if (Debug.events.length > Debug.MAX_EVENTS) {
      Debug.events.shift();
    }
  }

  /** 上游重载 fun log(msg: String?)（sourceUrl 取当前调试源；本端没有调试源，传 null） */
  static logMessage(msg: string | null): void {
    Debug.log(null, msg === null ? '' : msg);
  }

  /** 上游 SimpleDateFormat("[mm:ss.SSS]") 的等价格式（相对 startTime） */
  private static timeText(elapsedMillis: number): string {
    const total: number = elapsedMillis < 0 ? 0 : elapsedMillis;
    const minutes: number = Math.floor(total / 60000);
    const seconds: number = Math.floor((total % 60000) / 1000);
    const millis: number = total % 1000;
    return Debug.pad2(minutes) + ':' + Debug.pad2(seconds) + '.' + Debug.pad3(millis);
  }

  private static pad2(value: number): string {
    return value < 10 ? '0' + value : value.toString();
  }

  private static pad3(value: number): string {
    if (value < 10) {
      return '00' + value;
    }
    return value < 100 ? '0' + value : value.toString();
  }

  private static kindOf(state: number): string {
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

  /** 平台补充：取缓冲快照（调试页用） */
  static eventsSnapshot(): DebugEvent[] {
    return Debug.events.slice();
  }

  /** 平台补充：清空缓冲并重置计时（等价上游 replaceSession 的 startTime 重置） */
  static reset(): void {
    Debug.events = [];
    Debug.startTime = Date.now();
  }
}
