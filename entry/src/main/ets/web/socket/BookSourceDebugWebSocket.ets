/**
 * 上游 web/socket/BookSourceDebugWebSocket.kt（63 行）1:1 转写（B 档：Ktor 会话→WebSocketSession、Debug 事件流）。
 *
 * 逐项对应：
 *  - 非 JSON 文本帧 → send("数据必须为Json格式") + close(NORMAL, "调试结束") + break；
 *  - JSON 解析失败/非对象 → 同分支（上游 GSON.fromJsonObject<Map<String,String>>().getOrNull() == null 的 else）；
 *  - tag/key 缺失或空白 → send(R.string.cannot_empty) + close(NORMAL, "调试结束") + break；
 *  - appDb.bookSourceDao.getBookSource(tag) 命中 → Debug.startDebug(this, it, key) →
 *    订阅 events：!isSourcePayload 的 event.message 逐条 send；isTerminal 时 close(NORMAL, "调试结束")；
 *  - finally：debugSession?.cancel(); debugSession = null。
 *
 * 平台边界（四档登记，docs/known-deviations.md「其余逻辑根批 M-4」）：
 *  - for (frame in session.incoming) + frame is Frame.Text → await incoming.next()+isText；
 *  - events.collect { }（Flow 挂起收集）→ DebugSession.subscribe(listener)（回调订阅；见 model/Debug.ets 平台说明）；
 *  - appDb.bookSourceDao.getBookSource → AppModule.bookSources.getBookSource（同查询语义，Promise）；
 *  - 事件发送/关闭经本类写链排队，保证与上游 collect 内 suspend send/close 相同顺序。
 * 可证范围：帧序列/错误串/关闭码/取消（case s02–s04）；失效范围：真实 Ktor 背压与并发连接。
 */
import type { BookSource } from '../../data/entities/BookSource';
import { Debug, DebugEvent, DebugEventKind, DebugSession } from '../../model/Debug';
import { CoroutineScope } from '../../help/coroutine/Coroutine';
import { AppModule } from '../../di/AppModule';
import { GSON } from '../../utils/GsonExtensions';
import { isJson } from '../../utils/StringExtensions';
import {
  asGsonStringMap, cannotEmptyText, CloseReason, CloseReasonCodes, WebSocketFrame,
} from './WebSocketSession';
import type { WebSocketServerSession } from './WebSocketSession';

export class BookSourceDebugWebSocket {
  private readonly session: WebSocketServerSession;
  private debugSession: DebugSession | null = null;
  private readonly scope: CoroutineScope = new CoroutineScope('legado:web:bookSourceDebug');
  private writeChain: Promise<void> = Promise.resolve();

  constructor(session: WebSocketServerSession) {
    this.session = session;
  }

  async handle(): Promise<void> {
    try {
      while (true) {
        const frame: WebSocketFrame | null = await this.session.incoming.next();
        if (frame === null) {
          break;
        }
        if (frame.isText) {
          const text: string = frame.text;
          if (!isJson(text)) {
            await this.session.send('数据必须为Json格式');
            await this.session.close(new CloseReason(CloseReasonCodes.NORMAL, '调试结束'));
            break;
          }
          const debugBean: Map<string, string> | null = asGsonStringMap(GSON.fromJsonObject(text).getOrNull());
          if (debugBean !== null) {
            const tag: string | null = debugBean.has('tag') ? debugBean.get('tag') as string : null;
            const key: string | null = debugBean.has('key') ? debugBean.get('key') as string : null;
            if (tag === null || tag.trim().length === 0 || key === null || key.trim().length === 0) {
              await this.session.send(cannotEmptyText());
              await this.session.close(new CloseReason(CloseReasonCodes.NORMAL, '调试结束'));
              break;
            }
            const source: BookSource | null = await AppModule.bookSources.getBookSource(tag);
            if (source !== null) {
              const current: DebugSession = Debug.startDebugBook(this.scope, source, key);
              this.debugSession = current;
              current.subscribe((event: DebugEvent): void => {
                if (!DebugEventKind.isSourcePayload(event.kind)) {
                  this.enqueueSend(event.message);
                }
                if (DebugEventKind.isTerminal(event.kind)) {
                  this.enqueueClose(new CloseReason(CloseReasonCodes.NORMAL, '调试结束'));
                }
              });
              await this.writeChain;
            }
          } else {
            await this.session.send('数据必须为Json格式');
            await this.session.close(new CloseReason(CloseReasonCodes.NORMAL, '调试结束'));
            break;
          }
        }
      }
    } catch (err) {
      // 上游 e.printOnDebug()：本端不向外抛
    } finally {
      if (this.debugSession !== null) {
        this.debugSession.cancel();
        this.debugSession = null;
      }
      try {
        await this.writeChain;
      } catch (err) {
        // 写链失败已由 session 侧吞掉/记录
      }
    }
  }

  private enqueueSend(text: string): void {
    this.writeChain = this.writeChain.then((): Promise<void> => this.session.send(text));
  }

  private enqueueClose(reason: CloseReason): void {
    this.writeChain = this.writeChain.then((): Promise<void> => this.session.close(reason));
  }
}
