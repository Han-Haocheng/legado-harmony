import { socket } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { Logger } from '../utils/AppLog';

/** CR / LF 字节值，解析循环里反复用到 */
const BYTE_CR: number = 13;
const BYTE_LF: number = 10;
/** 请求头上限，超过直接 400（防止恶意连接把内存撑爆） */
const MAX_HEAD_BYTES: number = 16 * 1024;
/** 请求体上限 */
const MAX_BODY_BYTES: number = 4 * 1024 * 1024;
/** 单次 send 的分片大小：一次塞太大的 ArrayBuffer 在部分设备上会被截断 */
const SEND_CHUNK_BYTES: number = 64 * 1024;
/** 端口被占用时最多顺延尝试的个数 */
const PORT_TRY_COUNT: number = 20;

const encoder: util.TextEncoder = new util.TextEncoder();
const decoder: util.TextDecoder = new util.TextDecoder('utf-8');

/**
 * 已解析的 HTTP 请求。
 * 头和 query 都用小写键的 Map 保存，取用走 header() / query()，避免大小写差异。
 */
export class HttpRequest {
  method: string = 'GET';
  /** 不含 query 的路径，已做百分号解码 */
  path: string = '/';
  rawQuery: string = '';
  version: string = 'HTTP/1.1';
  headers: Map<string, string> = new Map<string, string>();
  queryParams: Map<string, string> = new Map<string, string>();
  body: Uint8Array = new Uint8Array(0);
  /** 客户端地址，仅用于日志 */
  remote: string = '';

  header(name: string): string {
    const value: string | undefined = this.headers.get(name.toLowerCase());
    return value === undefined ? '' : value;
  }

  query(name: string): string {
    const value: string | undefined = this.queryParams.get(name);
    return value === undefined ? '' : value;
  }

  /** 上游 Ktor 默认 keep-alive；HTTP/1.0 需要显式 Connection: keep-alive */
  isKeepAlive(): boolean {
    const connectionHeader: string = this.header('connection').toLowerCase();
    if (connectionHeader.includes('close')) {
      return false;
    }
    if (this.version === 'HTTP/1.0') {
      return connectionHeader.includes('keep-alive');
    }
    return true;
  }
}

/** 待发送的响应。body 一律按字节保存，文本走 text()/json() 编码成 UTF-8 */
export class HttpResponse {
  status: number = 200;
  contentType: string = 'text/plain; charset=utf-8';
  body: Uint8Array = new Uint8Array(0);
  /** 额外响应头，形如 'Cache-Control: no-store' */
  headers: string[] = [];

  static text(status: number, contentType: string, body: string): HttpResponse {
    const response: HttpResponse = new HttpResponse();
    response.status = status;
    response.contentType = contentType;
    response.body = encoder.encodeInto(body);
    return response;
  }

  static json(status: number, body: string): HttpResponse {
    return HttpResponse.text(status, 'application/json; charset=utf-8', body);
  }

  static bytes(status: number, contentType: string, body: Uint8Array): HttpResponse {
    const response: HttpResponse = new HttpResponse();
    response.status = status;
    response.contentType = contentType;
    response.body = body;
    return response;
  }
}

/** 路由处理函数：拿到请求返回响应，抛错由 HttpServer 兜底成 500 */
export type HttpHandler = (request: HttpRequest) => Promise<HttpResponse>;

/** 解析结果：0 数据不足 / 1 解析成功 / 2 报文非法 */
class ParseResult {
  state: number = 0;
  request: HttpRequest = new HttpRequest();
  consumed: number = 0;
  error: string = '';
}

/** chunked 解码结果 */
class ChunkedResult {
  complete: boolean = false;
  bad: boolean = false;
  body: Uint8Array = new Uint8Array(0);
  consumed: number = 0;
}

/** 单条 TCP 连接的收发状态 */
class ClientState {
  conn: socket.TCPSocketConnection;
  buffer: Uint8Array = new Uint8Array(0);
  /** 正在串行处理该连接的请求，新到的数据只追加不进循环 */
  draining: boolean = false;
  closed: boolean = false;
  id: number;

  constructor(conn: socket.TCPSocketConnection, id: number) {
    this.conn = conn;
    this.id = id;
  }
}

/** 拼两个字节数组 */
function concatBytes(left: Uint8Array, right: Uint8Array): Uint8Array {
  if (left.length === 0) {
    return right;
  }
  if (right.length === 0) {
    return left;
  }
  const merged: Uint8Array = new Uint8Array(left.length + right.length);
  merged.set(left, 0);
  merged.set(right, left.length);
  return merged;
}

/** 丢弃已消费的前缀 */
function dropPrefix(buffer: Uint8Array, count: number): Uint8Array {
  if (count >= buffer.length) {
    return new Uint8Array(0);
  }
  return buffer.slice(count);
}

/** 找 CRLF，返回 CR 的下标，找不到返回 -1 */
function findCrlf(buffer: Uint8Array, from: number): number {
  for (let i = from; i + 1 < buffer.length; i++) {
    if (buffer[i] === BYTE_CR && buffer[i + 1] === BYTE_LF) {
      return i;
    }
  }
  return -1;
}

/** 找头部结束位置（\r\n\r\n 之后的第一个字节），找不到返回 -1 */
function findHeadEnd(buffer: Uint8Array): number {
  for (let i = 0; i + 3 < buffer.length; i++) {
    if (buffer[i] === BYTE_CR && buffer[i + 1] === BYTE_LF && buffer[i + 2] === BYTE_CR
      && buffer[i + 3] === BYTE_LF) {
      return i + 4;
    }
  }
  return -1;
}

/** %XX 与 + 的解码（URL 组件语义） */
function decodeComponent(text: string): string {
  if (text.length === 0) {
    return '';
  }
  let out: string = '';
  let i: number = 0;
  while (i < text.length) {
    const ch: string = text.charAt(i);
    if (ch === '+') {
      out += ' ';
      i++;
      continue;
    }
    if (ch === '%' && i + 2 < text.length) {
      const code: number = Number.parseInt(text.substring(i + 1, i + 3), 16);
      if (!Number.isNaN(code)) {
        out += String.fromCharCode(code);
        i += 3;
        continue;
      }
    }
    out += ch;
    i++;
  }
  return out;
}

/** 解析 query 串到 Map，同名参数取第一个 */
function parseQuery(rawQuery: string): Map<string, string> {
  const params: Map<string, string> = new Map<string, string>();
  if (rawQuery.length === 0) {
    return params;
  }
  const pairs: string[] = rawQuery.split('&');
  for (const pair of pairs) {
    if (pair.length === 0) {
      continue;
    }
    const index: number = pair.indexOf('=');
    const key: string = index < 0 ? pair : pair.substring(0, index);
    const value: string = index < 0 ? '' : pair.substring(index + 1);
    const decodedKey: string = decodeComponent(key);
    if (!params.has(decodedKey)) {
      params.set(decodedKey, decodeComponent(value));
    }
  }
  return params;
}

/** 简单 chunked 解码：只在完整报文已到达时返回，否则让调用方继续等数据 */
function decodeChunked(buffer: Uint8Array, start: number): ChunkedResult {
  const result: ChunkedResult = new ChunkedResult();
  const collected: number[] = [];
  let pos: number = start;
  while (true) {
    const lineEnd: number = findCrlf(buffer, pos);
    if (lineEnd < 0) {
      return result;
    }
    const sizeText: string = decoder.decodeToString(buffer.slice(pos, lineEnd)).split(';')[0].trim();
    const size: number = Number.parseInt(sizeText, 16);
    if (Number.isNaN(size) || size < 0) {
      result.bad = true;
      return result;
    }
    pos = lineEnd + 2;
    if (size === 0) {
      // 0 块之后是可选 trailer，以空行结束
      while (true) {
        const trailerEnd: number = findCrlf(buffer, pos);
        if (trailerEnd < 0) {
          return result;
        }
        const empty: boolean = trailerEnd === pos;
        pos = trailerEnd + 2;
        if (empty) {
          const body: Uint8Array = new Uint8Array(collected.length);
          for (let i = 0; i < collected.length; i++) {
            body[i] = collected[i];
          }
          result.complete = true;
          result.body = body;
          result.consumed = pos;
          return result;
        }
      }
    }
    if (buffer.length < pos + size + 2) {
      return result;
    }
    for (let i = 0; i < size; i++) {
      collected.push(buffer[pos + i]);
    }
    pos = pos + size + 2;
  }
}

/**
 * 解析一条完整请求。数据不足时返回 state=0，调用方继续等下一批字节；
 * 报文非法返回 state=2，调用方回 400 并断开。
 */
function parseRequest(buffer: Uint8Array): ParseResult {
  const result: ParseResult = new ParseResult();
  const headEnd: number = findHeadEnd(buffer);
  if (headEnd < 0) {
    if (buffer.length > MAX_HEAD_BYTES) {
      result.state = 2;
      result.error = '请求头超过 ' + MAX_HEAD_BYTES.toString() + ' 字节';
    }
    return result;
  }
  if (headEnd > MAX_HEAD_BYTES) {
    result.state = 2;
    result.error = '请求头超过 ' + MAX_HEAD_BYTES.toString() + ' 字节';
    return result;
  }
  const headText: string = decoder.decodeToString(buffer.slice(0, headEnd - 4));
  const lines: string[] = headText.split('\r\n');
  if (lines.length === 0) {
    result.state = 2;
    result.error = '空请求行';
    return result;
  }
  const requestLine: string[] = lines[0].split(' ');
  if (requestLine.length < 3) {
    result.state = 2;
    result.error = '请求行格式错误';
    return result;
  }
  const request: HttpRequest = new HttpRequest();
  request.method = requestLine[0].toUpperCase();
  request.version = requestLine[2];
  const target: string = requestLine[1];
  const queryIndex: number = target.indexOf('?');
  const rawPath: string = queryIndex < 0 ? target : target.substring(0, queryIndex);
  request.rawQuery = queryIndex < 0 ? '' : target.substring(queryIndex + 1);
  request.path = decodeComponent(rawPath);
  request.queryParams = parseQuery(request.rawQuery);
  for (let i = 1; i < lines.length; i++) {
    const line: string = lines[i];
    if (line.length === 0) {
      continue;
    }
    const colon: number = line.indexOf(':');
    if (colon <= 0) {
      continue;
    }
    request.headers.set(line.substring(0, colon).trim().toLowerCase(), line.substring(colon + 1).trim());
  }
  const transfer: string = request.header('transfer-encoding').toLowerCase();
  if (transfer.includes('chunked')) {
    const chunked: ChunkedResult = decodeChunked(buffer, headEnd);
    if (chunked.bad) {
      result.state = 2;
      result.error = 'chunked 报文非法';
      return result;
    }
    if (!chunked.complete) {
      if (buffer.length > MAX_BODY_BYTES) {
        result.state = 2;
        result.error = '请求体超过 ' + MAX_BODY_BYTES.toString() + ' 字节';
      }
      return result;
    }
    request.body = chunked.body;
    result.consumed = chunked.consumed;
  } else {
    const lengthText: string = request.header('content-length');
    let length: number = 0;
    if (lengthText.length > 0) {
      length = Number.parseInt(lengthText, 10);
      if (Number.isNaN(length) || length < 0) {
        result.state = 2;
        result.error = 'Content-Length 非法';
        return result;
      }
    }
    if (length > MAX_BODY_BYTES) {
      result.state = 2;
      result.error = '请求体超过 ' + MAX_BODY_BYTES.toString() + ' 字节';
      return result;
    }
    if (buffer.length < headEnd + length) {
      return result;
    }
    request.body = length === 0 ? new Uint8Array(0) : buffer.slice(headEnd, headEnd + length);
    result.consumed = headEnd + length;
  }
  result.state = 1;
  result.request = request;
  return result;
}

/** 状态码对应的 reason phrase，只覆盖本服务会用到的 */
function reasonPhrase(status: number): string {
  if (status === 200) {
    return 'OK';
  }
  if (status === 204) {
    return 'No Content';
  }
  if (status === 400) {
    return 'Bad Request';
  }
  if (status === 403) {
    return 'Forbidden';
  }
  if (status === 404) {
    return 'Not Found';
  }
  if (status === 405) {
    return 'Method Not Allowed';
  }
  if (status === 413) {
    return 'Payload Too Large';
  }
  if (status === 500) {
    return 'Internal Server Error';
  }
  if (status === 501) {
    return 'Not Implemented';
  }
  return 'OK';
}

/**
 * 在 TCPSocketServer 上实现的极简 HTTP/1.1 服务端。
 *
 * 只做本应用需要的部分：请求行 + 头 + Content-Length / chunked 体、keep-alive 复用、
 * 静态文件与 JSON 响应。不做 TLS、不做 multipart、不做 Range/分块传输编码响应。
 */
export class HttpServer {
  private handler: HttpHandler;
  private preferredPort: number;
  private server: socket.TCPSocketServer | null = null;
  private clients: Map<number, ClientState> = new Map<number, ClientState>();
  private port: number = 0;
  private running: boolean = false;
  private nextClientId: number = 1;

  constructor(preferredPort: number, handler: HttpHandler) {
    this.preferredPort = preferredPort;
    this.handler = handler;
  }

  isRunning(): boolean {
    return this.running;
  }

  getPort(): number {
    return this.port;
  }

  /**
   * 绑定端口并开始 accept。端口被占用时顺延 PORT_TRY_COUNT 个端口，
   * 返回真正生效的端口号。其他错误原样抛出。
   */
  async start(): Promise<number> {
    if (this.running) {
      return this.port;
    }
    let lastError: Error | null = null;
    for (let offset = 0; offset < PORT_TRY_COUNT; offset++) {
      const port: number = this.preferredPort + offset;
      const server: socket.TCPSocketServer = socket.constructTCPSocketServerInstance();
      const address: socket.NetAddress = { address: '0.0.0.0', port: port, family: 1 };
      try {
        await server.listen(address);
      } catch (err) {
        const code: number = (err as BusinessError).code;
        if (lastError === null) {
          lastError = err as Error;
        }
        Logger.warn('HttpServer listen ' + port.toString() + ' failed: ' + code.toString());
        // 端口占用（2303198）顺延下一个；其他错误也一并顺延，全部失败时抛第一个错误，
        // 免得真实原因被最后一个端口的报错盖掉
        continue;
      }
      // on('connect') 只能在 listen 成功后注册
      server.on('connect', (conn: socket.TCPSocketConnection) => {
        this.accept(conn);
      });
      server.on('error', (err: BusinessError) => {
        Logger.error('HttpServer server error: ' + err.code.toString() + ' ' + err.message);
      });
      this.server = server;
      // bind 失败时系统可能随机分配端口，以 getLocalAddress 为准
      this.port = await HttpServer.resolvePort(server, port);
      this.running = true;
      Logger.info('HttpServer listening on 0.0.0.0:' + this.port.toString());
      return this.port;
    }
    throw lastError === null ? new Error('HttpServer listen failed') : lastError;
  }

  private static async resolvePort(server: socket.TCPSocketServer, fallback: number): Promise<number> {
    try {
      const local: socket.NetAddress = await server.getLocalAddress();
      let port:number = local.port ?? 0;
      return port > 0 ? port : fallback;
    } catch (err) {
      Logger.warn('HttpServer getLocalAddress failed: ' + JSON.stringify(err));
      return fallback;
    }
  }

  /** 停止监听并关掉现有连接 */
  async stop(): Promise<void> {
    this.running = false;
    const states: ClientState[] = [];
    this.clients.forEach((state: ClientState) => {
      states.push(state);
    });
    this.clients.clear();
    for (const state of states) {
      await this.closeClient(state);
    }
    const server: socket.TCPSocketServer | null = this.server;
    this.server = null;
    if (server !== null) {
      try {
        await server.close();
      } catch (err) {
        Logger.warn('HttpServer close failed: ' + JSON.stringify(err));
      }
    }
    Logger.info('HttpServer stopped');
  }

  /** 新连接：注册 message/close/error，连接状态按 clientId 存表 */
  private accept(conn: socket.TCPSocketConnection): void {
    const id: number = this.nextClientId;
    this.nextClientId++;
    const state: ClientState = new ClientState(conn, id);
    this.clients.set(id, state);
    conn.on('message', (info: socket.SocketMessageInfo) => {
      this.onMessage(state, info);
    });
    conn.on('close', () => {
      state.closed = true;
      this.clients.delete(id);
    });
    conn.on('error', (err: BusinessError) => {
      Logger.warn('HttpServer client ' + id.toString() + ' error: ' + err.message);
      state.closed = true;
      this.clients.delete(id);
    });
  }

  private onMessage(state: ClientState, info: socket.SocketMessageInfo): void {
    if (state.closed || info.message.byteLength === 0) {
      return;
    }
    state.buffer = concatBytes(state.buffer, new Uint8Array(info.message));
    if (state.draining) {
      return;
    }
    this.drain(state);
  }

  /** 串行处理该连接缓冲里的所有完整请求；处理期间新到的字节只追加 */
  private async drain(state: ClientState): Promise<void> {
    state.draining = true;
    try {
      while (!state.closed) {
        const parsed: ParseResult = parseRequest(state.buffer);
        if (parsed.state === 0) {
          break;
        }
        if (parsed.state === 2) {
          Logger.warn('HttpServer bad request: ' + parsed.error);
          const badResponse: HttpResponse =
            HttpResponse.text(400, 'text/plain; charset=utf-8', 'Bad Request: ' + parsed.error);
          await this.writeResponse(state, badResponse, false, false);
          await this.closeClient(state);
          break;
        }
        state.buffer = dropPrefix(state.buffer, parsed.consumed);
        const request: HttpRequest = parsed.request;
        const keepAlive: boolean = request.isKeepAlive();
        let response: HttpResponse;
        try {
          response = await this.handler(request);
        } catch (err) {
          Logger.error('HttpServer handler failed: ' + JSON.stringify(err));
          response = HttpResponse.json(500, '{"isSuccess":false,"errorMsg":"服务端内部错误","data":null}');
        }
        Logger.info('HttpServer ' + request.method + ' ' + request.path + ' -> ' + response.status.toString());
        await this.writeResponse(state, response, keepAlive, request.method === 'HEAD');
        if (!keepAlive) {
          await this.closeClient(state);
          break;
        }
      }
    } catch (err) {
      Logger.error('HttpServer drain failed: ' + JSON.stringify(err));
      await this.closeClient(state);
    } finally {
      state.draining = false;
    }
  }

  /** 状态行 + 头 + 体，按 SEND_CHUNK_BYTES 分片发送 */
  private async writeResponse(state: ClientState, response: HttpResponse, keepAlive: boolean,
    headOnly: boolean): Promise<void> {
    let head: string = 'HTTP/1.1 ' + response.status.toString() + ' ' + reasonPhrase(response.status) + '\r\n';
    head += 'Content-Type: ' + response.contentType + '\r\n';
    head += 'Content-Length: ' + response.body.length.toString() + '\r\n';
    head += 'Connection: ' + (keepAlive ? 'keep-alive' : 'close') + '\r\n';
    for (const line of response.headers) {
      head += line + '\r\n';
    }
    head += '\r\n';
    const headBytes: Uint8Array = encoder.encodeInto(head);
    const frame: Uint8Array = headOnly ? headBytes : concatBytes(headBytes, response.body);
    let offset: number = 0;
    while (offset < frame.length) {
      const end: number = Math.min(offset + SEND_CHUNK_BYTES, frame.length);
      const slice: Uint8Array = frame.slice(offset, end);
      await state.conn.send({ data: slice.buffer });
      offset = end;
    }
  }

  private async closeClient(state: ClientState): Promise<void> {
    if (state.closed) {
      return;
    }
    state.closed = true;
    this.clients.delete(state.id);
    try {
      await state.conn.close();
    } catch (err) {
      Logger.warn('HttpServer close client failed: ' + JSON.stringify(err));
    }
  }
}
