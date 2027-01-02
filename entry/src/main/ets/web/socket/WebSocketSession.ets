/**
 * WebSocket 服务端会话的最小承载（平台替身，B 档：Ktor DefaultWebSocketServerSession → 本文件）。
 *
 * 上游三个 socket 用到的会话面只有：
 *  - session.incoming（for (frame in session.incoming) + frame is Frame.Text + frame.readText()）
 *  - session.send(String) / session.close(CloseReason(code, reason))（均 suspend）
 *  - CloseReason.Codes.NORMAL / INTERNAL_ERROR
 * 本端按 ArkTS 无嵌套类、无 Channel 迭代器改写为：
 *  - CloseReason(code, reason)；代码常量在 CloseReasonCodes（NORMAL=1000、INTERNAL_ERROR=1011，与 Ktor 同值）
 *  - incoming.next(): Promise<WebSocketFrame | null>（null = 连接结束/已关闭）
 *  - WebSocketFrame { isText, text }（对应 Ktor Frame.Text.readText()；非文本帧 isText=false）
 *  - session.send/close 返回 Promise<void>。
 * 可证范围：三个 socket 在假会话上的帧序列/关闭码/错误串（case s02–s11）；
 * 失效范围：真实 TCP/TLS 承载、Ktor 会话生命周期扩展（ping/pong 超时等）由 HttpServer 替身负责。
 */
import { AppModule } from '../../di/AppModule';
import { GSON } from '../../utils/GsonExtensions';

/** Ktor CloseReason.Codes 用到的两个值 */
export class CloseReasonCodes {
  static readonly NORMAL: number = 1000;
  static readonly INTERNAL_ERROR: number = 1011;
}

/** 上游 io.ktor.websocket.CloseReason(code, message) */
export class CloseReason {
  readonly code: number;
  readonly reason: string;

  constructor(code: number, reason: string = '') {
    this.code = code;
    this.reason = reason;
  }
}

/** 上游 io.ktor.websocket.Frame 的最小投影：只区分文本帧并携带文本 */
export class WebSocketFrame {
  readonly isText: boolean;
  readonly text: string;

  constructor(isText: boolean, text: string) {
    this.isText = isText;
    this.text = text;
  }
}

/** session.incoming 的拉取面：next() 返回下一帧文本，连接结束返回 null */
export interface WebSocketIncoming {
  next(): Promise<WebSocketFrame | null>;
}

/** 上游 DefaultWebSocketServerSession 的本端最小面 */
export interface WebSocketServerSession {
  incoming: WebSocketIncoming;
  send(message: string): Promise<void>;
  close(closeReason: CloseReason): Promise<void>;
}

export type WebSocketHandler = (session: WebSocketServerSession) => Promise<void>;

/**
 * 上游 appCtx.getString(R.string.cannot_empty)：按资源名取串，取不到回落资源基值（en）。
 * 可证范围：帧序列里的错误串与基值一致；失效范围：未随系统 locale 切换（资源基值即 golden 口径）。
 */
export function cannotEmptyText(): string {
  try {
    return AppModule.context.resourceManager.getStringByNameSync('cannot_empty');
  } catch (err) {
    return 'The input content cannot be empty';
  }
}

/**
 * 上游 `GSON.fromJsonObject<Map<String, String>>(text).getOrNull()` 的本端承载。
 * Gson 的 String 适配器会把 NUMBER/BOOLEAN 值 nextString() 成字符串，object/array 值抛异常→null；
 * null 值在 Map 里视作缺键（调用方 isNullOrBlank 判空）。这里逐条复刻，避免把数组/数字吞成对象。
 */
export function asGsonStringMap(parsed: Object | null): Map<string, string> | null {
  if (parsed === null || parsed === undefined || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return null;
  }
  const record: Record<string, Object | null> = parsed as Record<string, Object | null>;
  const keys: string[] = Object.keys(record);
  const map: Map<string, string> = new Map<string, string>();
  for (let i: number = 0; i < keys.length; i++) {
    const value: Object | null = record[keys[i]];
    if (value === null || value === undefined) {
      continue;
    }
    if (typeof value === 'string') {
      map.set(keys[i], value as string);
    } else if (typeof value === 'number' || typeof value === 'boolean') {
      map.set(keys[i], String(value));
    } else {
      return null;
    }
  }
  return map;
}
