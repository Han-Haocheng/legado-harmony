/**
 * 流式（SSE）请求封装：AI 运行时用。
 *
 * 平台能力（SDK 26 `.d.ts` 实测，不是猜的）：
 *  - `HttpRequest.requestInStream(url, options)`（API 10+）发起流式请求；
 *  - `on('dataReceive', Callback<ArrayBuffer>)` 逐块回调；`on('dataEnd')` 结束；
 *  - `on('headersReceive')` 拿响应头（状态码在 requestInStream 的 Promise 里）；
 *  - `off(...)` 注销；`destroy()` 关闭连接（取消流式只能靠它，平台没有 abort 语义）。
 *
 * 与「上游 AiSseUtils.kt」的对应关系：
 *  - 上游用 okhttp `Response.body.source()` 阻塞读行 + 协程 Channel 解决「取消时 socket 还挂着」；
 *  - 本端用平台事件回调 + 增量帧解析器，取消时 `destroy()` 关连接，之后的回调直接丢弃。
 *  - **每请求注册、finally 注销**，不注册长时监听（这是之前 worker 踩过的坑）。
 *
 * 帧解析（RFC 风格，与上游 pumpSse 同语义）：
 *  - 以空行分隔事件；只收集以 `data:` 开头的行，多行 `data:` 用 '\n' 连接；
 *  - `[DONE]` 视为流结束；其它空载荷丢弃；
 *  - 忽略 `event:` / `id:` / 注释行（上游同样忽略，只认 data 行）。
 */
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { IOException } from './IOException';
import { Logger } from '../../utils/AppLog';

/** 一次流式请求 */
export class SseRequest {
  url: string = '';
  method: string = 'POST';
  /** 头（同名只保留最后一个，SSE 请求不需要多值） */
  headers: Map<string, string> = new Map<string, string>();
  /** 请求体（UTF-8 字符串） */
  body: string = '';
  connectTimeoutMs: number = 15000;
  /** 读超时：AI 生成可能几分钟没有新 token，平台上限 300000ms */
  readTimeoutMs: number = 300000;
}

/**
 * 流式回调：函数字段而非接口方法。
 *
 * ArkTS 严格模式不允许用对象字面量实现「带方法的接口」（arkts-no-untyped-obj-literals），
 * 所以这里用可赋值的函数字段：调用方 `new SseListener()` 后逐个赋值即可，行为与接口一致。
 * 三个回调按到达顺序：data -> ... -> complete（或 error，二选一）。
 */
export class SseListener {
  /** 一条完整的 `data:` 载荷（已去前缀、已按多行拼接） */
  onData: (payload: string) => void = () => {};

  /** 传输层失败或非 2xx */
  onError: (error: IOException) => void = () => {};

  /** 正常结束（收到 [DONE] 或 dataEnd） */
  onComplete: () => void = () => {};
}

/** 增量 SSE 帧解析器：喂任意切分的文本块，吐出完整载荷 */
export class SseFrameParser {
  private buffer: string = '';
  private dataLines: string[] = [];
  private done: boolean = false;

  /** 追加一块文本，返回这一块内已完整的载荷 */
  push(chunk: string): string[] {
    const out: string[] = [];
    this.buffer += chunk;
    let index: number = this.buffer.indexOf('\n');
    while (index >= 0) {
      let line: string = this.buffer.substring(0, index);
      this.buffer = this.buffer.substring(index + 1);
      if (line.endsWith('\r')) {
        line = line.substring(0, line.length - 1);
      }
      this.consumeLine(line, out);
      index = this.buffer.indexOf('\n');
    }
    return out;
  }

  /** 流结束时把残留（没有结尾空行的最后一条）也吐出来 */
  flush(): string[] {
    const out: string[] = [];
    if (this.buffer.length > 0) {
      let line: string = this.buffer;
      this.buffer = '';
      if (line.endsWith('\r')) {
        line = line.substring(0, line.length - 1);
      }
      this.consumeLine(line, out);
    }
    this.emit(out);
    return out;
  }

  isDone(): boolean {
    return this.done;
  }

  private consumeLine(line: string, out: string[]): void {
    if (line.length === 0) {
      this.emit(out);
      return;
    }
    if (line.startsWith('data:')) {
      let value: string = line.substring('data:'.length);
      while (value.startsWith(' ')) {
        value = value.substring(1);
      }
      this.dataLines.push(value);
    }
  }

  private emit(out: string[]): void {
    if (this.dataLines.length === 0) {
      return;
    }
    const data: string = this.dataLines.join('\n').trim();
    this.dataLines = [];
    if (data.length === 0) {
      return;
    }
    if (data === '[DONE]') {
      this.done = true;
      return;
    }
    out.push(data);
  }
}

/**
 * 流式请求句柄：`start()` 后持续回调；`cancel()` 关闭连接并停止回调。
 * 生命周期由调用方持有（AI 生成一轮一个实例），不注册任何全局监听。
 */
export class SseCall {
  private readonly request: SseRequest;
  private readonly listener: SseListener;
  private readonly parser: SseFrameParser = new SseFrameParser();
  private readonly decoder: Utf8StreamDecoder = new Utf8StreamDecoder();
  private httpRequest: http.HttpRequest | null = null;
  private canceled: boolean = false;
  private finished: boolean = false;

  constructor(request: SseRequest, listener: SseListener) {
    this.request = request;
    this.listener = listener;
  }

  isCanceled(): boolean {
    return this.canceled;
  }

  /** 取消：关闭连接，后续回调全部丢弃 */
  cancel(): void {
    if (this.canceled) {
      return;
    }
    this.canceled = true;
    const request: http.HttpRequest | null = this.httpRequest;
    if (request !== null) {
      try {
        // destroy() 关闭底层连接：平台没有 abort，这是唯一能中断阻塞读的手段
        request.destroy();
      } catch (err) {
        Logger.warn('sse destroy failed: ' + String(err));
      }
    }
  }

  async start(): Promise<void> {
    const request: http.HttpRequest = http.createHttp();
    this.httpRequest = request;
    const onData = (chunk: ArrayBuffer): void => {
      if (this.canceled || this.finished) {
        return;
      }
      const payloads: string[] = this.parser.push(this.decoder.decode(chunk));
      this.dispatch(payloads);
    };
    const onEnd = (): void => {
      if (this.canceled || this.finished) {
        return;
      }
      // 先把解码器里残留的半个字符吐出来，再冲帧
      const tail: string = this.decoder.drain();
      if (tail.length > 0) {
        this.dispatch(this.parser.push(tail));
      }
      this.dispatch(this.parser.flush());
      this.finish();
    };
    request.on('dataReceive', onData);
    request.on('dataEnd', onEnd);
    const options: http.HttpRequestOptions = {
      method: toMethod(this.request.method),
      header: toHeaderObject(this.request.headers),
      connectTimeout: this.request.connectTimeoutMs,
      readTimeout: this.request.readTimeoutMs,
      usingCache: false
    };
    if (this.request.body.length > 0) {
      options.extraData = this.request.body;
    }
    try {
      const code: number = await request.requestInStream(this.request.url, options);
      if (this.canceled) {
        return;
      }
      if (code < 200 || code >= 300) {
        this.failHttp(code);
        return;
      }
      // requestInStream 正常返回时流已结束；dataEnd 通常已经触发过
      if (!this.finished) {
        this.dispatch(this.parser.flush());
        this.finish();
      }
    } catch (err) {
      if (this.canceled) {
        return;
      }
      const error: IOException = toIOException(err, this.request.url);
      this.finished = true;
      this.listener.onError(error);
    } finally {
      // 每请求注销监听，绝不留长时回调
      try {
        request.off('dataReceive', onData);
        request.off('dataEnd', onEnd);
      } catch (err) {
        // 部分 API 版本 off 不接受回调参数，忽略
      }
    }
  }

  private dispatch(payloads: string[]): void {
    for (const payload of payloads) {
      if (this.canceled || this.finished) {
        return;
      }
      this.listener.onData(payload);
    }
  }

  private finish(): void {
    if (this.finished) {
      return;
    }
    this.finished = true;
    this.listener.onComplete();
  }

  private failHttp(code: number): void {
    this.finished = true;
    this.listener.onError(new IOException('HTTP ' + code.toString()));
  }
}

function toMethod(method: string): http.RequestMethod {
  const upper: string = method.toUpperCase();
  if (upper === 'POST') {
    return http.RequestMethod.POST;
  }
  if (upper === 'GET') {
    return http.RequestMethod.GET;
  }
  return http.RequestMethod.POST;
}

function toHeaderObject(headers: Map<string, string>): Object {
  const out: Record<string, string> = {};
  const keys: string[] = Array.from(headers.keys());
  for (const key of keys) {
    const value: string | undefined = headers.get(key);
    if (value !== undefined) {
      out[key] = value;
    }
  }
  return out;
}

/**
 * 流式字节按 UTF-8 解码（SSE 规定 UTF-8）。
 *
 * 关键点：平台会按任意字节边界切块，一个中文字符（3 字节）可能被切在两次 dataReceive 之间。
 * 用 TextDecoder 的 stream 模式（decodeToString 的 {stream:true}）让解码器自己保留不完整序列，
 * 与 JVM 端「按行读、按 UTF-8 解码」的结果一致；末尾再 drain 一次（stream:false）把残留吐出。
 */
class Utf8StreamDecoder {
  private readonly decoder: util.TextDecoder = util.TextDecoder.create('utf-8');

  decode(chunk: ArrayBuffer): string {
    try {
      const options: util.DecodeToStringOptions = { stream: true };
      return this.decoder.decodeToString(new Uint8Array(chunk), options);
    } catch (err) {
      return '';
    }
  }

  drain(): string {
    try {
      const options: util.DecodeToStringOptions = { stream: false };
      return this.decoder.decodeToString(new Uint8Array(0), options);
    } catch (err) {
      return '';
    }
  }
}

function toIOException(err: Object, url: string): IOException {
  if (err instanceof IOException) {
    return err as IOException;
  }
  const businessError: BusinessError = err as BusinessError;
  const code: number = businessError.code === undefined ? -1 : businessError.code;
  const message: string = businessError.message === undefined
    ? String(err) : businessError.message;
  Logger.warn('sse request failed: ' + url + ' code=' + code.toString() + ' ' + message);
  return new IOException('code=' + code.toString() + ' message=' + message);
}
