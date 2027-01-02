/**
 * 上游 web/socket/RssSourceDebugWebSocket.kt（58 行）1:1 转写（B 档：Ktor 会话→WebSocketSession、Debug 事件流）。
 *
 * 逐项对应：
 *  - 非 JSON 文本帧 → send("数据必须为Json格式") + close(NORMAL, "调试结束") + break；
 *  - JSON 解析失败/非对象 → 静默忽略（上游无 else 分支，继续读下一帧）；
 *  - tag 缺失或空白 → send(R.string.cannot_empty) + close(NORMAL, "调试结束") + break；
 *  - appDb.rssSourceDao.getByKey(tag) 命中 → Debug.startDebug(this, it) →
 *    订阅 events：!isSourcePayload 的 event.message 逐条 send；isTerminal 时 close(NORMAL, "调试结束")；
 *  - finally：debugSession?.cancel(); debugSession = null。
 *
 * 平台边界同 BookSourceDebugWebSocket（incoming 拉取、subscribe 回调、AppModule.rssSources.getByKey）。
 * 可证范围：帧序列/错误串/关闭码/取消（case s05–s07）；失效范围：真实 Ktor 背压与并发连接。
 */
import type { RssSource } from '../../data/entities/RssSource';
import { Debug, DebugEvent, DebugEventKind, DebugSession } from '../../model/Debug';
import { CoroutineScope } from '../../help/coroutine/Coroutine';
import { AppModule } from '../../di/AppModule';
import { GSON } from '../../utils/GsonExtensions';
import { isJson } from '../../utils/StringExtensions';
import {
  asGsonStringMap, cannotEmptyText, CloseReason, CloseReasonCodes, WebSocketFrame,
} from './WebSocketSession';
import type { WebSocketServerSession } from './WebSocketSession';

export class RssSourceDebugWebSocket {
  private readonly session: WebSocketServerSession;
  private debugSession: DebugSession | null = null;
  private readonly scope: CoroutineScope = new CoroutineScope('legado:web:rssSourceDebug');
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
            if (tag === null || tag.trim().length === 0) {
              await this.session.send(cannotEmptyText());
              await this.session.close(new CloseReason(CloseReasonCodes.NORMAL, '调试结束'));
              break;
            }
            const source: RssSource | null = await AppModule.rssSources.getByKey(tag);
            if (source !== null) {
              const current: DebugSession = Debug.startDebugRss(this.scope, source);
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
