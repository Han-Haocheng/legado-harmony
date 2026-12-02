/**
 * RSS 调试日志 —— 上游 model/Debug.kt 的 log(sourceUrl, msg, print, isHtml, showTime, state) 门面。
 *
 * 平台边界：上游 Debug 还有「调试源订阅 + 事件流」的 UI 能力（activeSession emit），本端没有调试面板，
 * 这里只把同一批日志点转给 hilog；参数顺序、print 过滤、state 取值全按上游调用点保留，便于逐行对照。
 * 上游 msg 可能是整页 HTML/XML（state=10 时），hilog 单条过长会被截断，这里限制到 MAX_TEXT 字符。
 */
import { Logger } from '../../utils/AppLog';
import { Debug } from '../Debug';

export class RssDebug {
  /** 单条日志上限：整页正文只留前 4000 字符（上游是事件流，不截断） */
  private static readonly MAX_TEXT: number = 4000;

  /**
   * 上游 Debug.log(sourceUrl, msg, print, isHtml, showTime, state)。
   * ArkTS 没有命名参数，调用点按位置传参；state 语义：-1 错误 / 10 搜索源 / 20 详情源 / 1 消息。
   */
  static log(sourceUrl: string | null, msg: string, print: boolean = true,
    isHtml: boolean = false, showTime: boolean = true, state: number = 1): void {
    if (!print) {
      return;
    }
    const tag: string = sourceUrl === null || sourceUrl.length === 0 ? '[rss]' : '[' + sourceUrl + ']';
    const stateTag: string = state === 1 ? '' : 'state=' + state.toString() + ' ';
    const body: string = msg.length > RssDebug.MAX_TEXT
      ? msg.substring(0, RssDebug.MAX_TEXT) + '…(' + msg.length.toString() + ' chars)'
      : msg;
    // 把同一条日志投给 Debug 的会话缓冲：RSS 调试页订阅的是 Debug 侧的 DebugEvent，
    // 只写 hilog 的话调试页永远是空列表（上游 Debug.log 的 debugSource 投递面）。
    // 这里传未截断的 msg（会话侧要完整正文），hilog 仍写截断后的 body。
    Debug.log(sourceUrl, msg, print, isHtml, showTime, state);
    Logger.info(tag + ' ' + stateTag + (isHtml ? '' : '') + body);
  }

  /** 上游 Debug.log(msg) 重载：以当前调试源为标签 */
  static logMessage(msg: string): void {
    RssDebug.log(null, msg);
  }
}
