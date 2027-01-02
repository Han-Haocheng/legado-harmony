/**
 * 上游 web/KtorServer.kt（225 行）1:1 转写（B 档平台替身：Ktor embeddedServer/CIO/routing/ContentNegotiation →
 * 本端 web/HttpServer.ets + 本文件路由表；AssetsWeb → web/utils/AssetsWeb.ets；三个 webSocket 路由 → 本端 socket 类）。
 *
 * 路由与行为逐项对齐上游：
 *  - 14 个 POST：/saveBookSource /saveBookSources /deleteBookSources /saveBook /deleteBook /saveBookProgress
 *    /addLocalBook /saveReadConfig /saveRssSource /saveRssSources /deleteRssSources /saveReplaceRule
 *    /deleteReplaceRule /testReplaceRule（handlePost：receiveText → controller → respondReturnData）；
 *  - 12 个 GET：/getBookSource /getBookSources /getBookshelf /getChapterList /refreshToc /getBookContent
 *    /cover /image /getReadConfig /getRssSource /getRssSources /getReplaceRules（handleGet：queryParameters →
 *    controller → 非 null 才 respondReturnData，null 回 404）；
 *  - get("{...}") 静态兜底：path 以 / 结尾补 index.html → AssetsWeb.getInputStream → 命中按 MIME 回字节，否则 404；
 *  - startWebSocket(wsPort)：独立端口注册 /bookSourceDebug /rssSourceDebug /searchBook 三个 WebSocket 路由。
 *
 * 平台边界（四档登记，docs/known-deviations.md「其余逻辑根批 M-4」）：
 *  - embeddedServer(CIO) + routing → HttpServer（TCP）+ handleRequest 的 method/path 分派；
 *  - call.receiveText() → HttpRequest.body 按 UTF-8 解码；call.queryParameters → request.queryParams（同键仅首值）；
 *  - call.respond(ReturnData)（Ktor Gson ContentNegotiation，compact、null 键省略）→ 本文件按 Gson 规则手写
 *    JSON（isSuccess/errorMsg/data，data 为 null 时省略 data 键）；
 *  - call.respondOutputStream(ContentType.parse(mime)) → HttpResponse.bytes(status, mime, bytes)；
 *  - call.respond(HttpStatusCode.NotFound) → 404 空体；call.respond(HttpStatusCode.BadRequest, text) → 400 文本；
 *  - receiveMultipart() → 本文件 multipartBoundary 字节解析（表单 fileName + 文件部件），临时文件落 cacheDir，
 *    再委托 BookController.addLocalBook(parameters, files{fileData=临时文件路径})（同上游 returnData 契约）；
 *  - respondReturnData 的 `data is Bitmap` → Bitmap→PNG 分支未落地（本端 Bitmap 无像素）；data 为 Uint8Array 时按
 *    image/png 回字节（本端 /cover?path= 沙箱代理用），其余走 JSON；
 *  - WebService.serve() 保留调用（本端 WebService.serve() 为 no-op：不驻留后台服务，无空闲超时）；
 *  - 本地扩展：GET /cover?path=<沙箱图片路径> 走沙箱封面代理（旧 service/web/WebApi.ets#serveCover 迁入，
 *    兼容本端 rawfile/web 前端 cover?path= 调用）；无 path 参数时走上游 BookController.getCover。
 * 可证范围：路由表 + 各路由响应（case s13）；失效范围：真实网络/TLS、Ktor ContentNegotiation 对实体字段的
 * 反射型序列化细节、Bitmap 像素编码、真实 multipart 大文件流式上传。
 */
import type { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { HttpRequest, HttpResponse, HttpServer } from './HttpServer';
import { AssetsWeb } from './utils/AssetsWeb';
import { WebService } from '../service/WebService';
import { ReturnData } from '../api/ReturnData';
import { BookController } from '../api/controller/BookController';
import { BookSourceController } from '../api/controller/BookSourceController';
import { RssSourceController } from '../api/controller/RssSourceController';
import { ReplaceRuleController } from '../api/controller/ReplaceRuleController';
import { BookSourceDebugWebSocket } from './socket/BookSourceDebugWebSocket';
import { RssSourceDebugWebSocket } from './socket/RssSourceDebugWebSocket';
import { BookSearchWebSocket } from './socket/BookSearchWebSocket';
import type { WebSocketServerSession } from './socket/WebSocketSession';
import { Logger } from '../utils/AppLog';

const decoder: util.TextDecoder = new util.TextDecoder('utf-8');
const TAG: string = 'KtorServer';
/** 沙箱封面代理允许的图片后缀（旧 WebApi.serveCover 口径） */
const COVER_EXTENSIONS: string[] = ['.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp'];
const MAX_COVER_BYTES: number = 8 * 1024 * 1024;

type PostHandler = (postData: string | null) => Promise<ReturnData>;
type GetHandler = (parameters: Map<string, string[]>) => Promise<ReturnData | null>;

function bytesToLatin1(bytes: Uint8Array): string {
  let out: string = '';
  for (let i: number = 0; i < bytes.length; i++) {
    out += String.fromCharCode(bytes[i]);
  }
  return out;
}

function latin1ToBytes(text: string): Uint8Array {
  const out: Uint8Array = new Uint8Array(text.length);
  for (let i: number = 0; i < text.length; i++) {
    out[i] = text.charCodeAt(i) & 0xff;
  }
  return out;
}

/** multipart/form-data 解析结果 */
class MultipartForm {
  fileName: string | null = null;
  fileOriginalName: string | null = null;
  fileBytes: Uint8Array | null = null;
}

/** 最小 multipart 解析：取 name=fileName 的普通字段与首个文件部件（上游 Ktor receiveMultipart 的覆盖面） */
function parseMultipart(body: Uint8Array, boundary: string): MultipartForm {
  const form: MultipartForm = new MultipartForm();
  const text: string = bytesToLatin1(body);
  const parts: string[] = text.split('--' + boundary);
  for (let i: number = 1; i < parts.length; i++) {
    const part: string = parts[i];
    if (part.startsWith('--')) {
      break;
    }
    const headerEnd: number = part.indexOf('\r\n\r\n');
    if (headerEnd < 0) {
      continue;
    }
    const headerText: string = part.substring(0, headerEnd);
    let content: string = part.substring(headerEnd + 4);
    if (content.endsWith('\r\n')) {
      content = content.substring(0, content.length - 2);
    }
    const nameMatch: RegExpExecArray | null = new RegExp('name="([^"]*)"').exec(headerText);
    const filenameMatch: RegExpExecArray | null = new RegExp('filename="([^"]*)"').exec(headerText);
    const name: string = nameMatch === null ? '' : nameMatch[1];
    if (filenameMatch !== null) {
      if (form.fileBytes === null) {
        form.fileBytes = latin1ToBytes(content);
        form.fileOriginalName = decoder.decodeToString(latin1ToBytes(filenameMatch[1]));
      }
    } else if (name === 'fileName') {
      form.fileName = decoder.decodeToString(latin1ToBytes(content));
    }
  }
  return form;
}

export class KtorServer {
  private readonly port: number;
  private readonly context: common.UIAbilityContext;
  private readonly assetsWeb: AssetsWeb = new AssetsWeb('web');
  private server: HttpServer | null = null;
  private wsServer: HttpServer | null = null;

  constructor(port: number, context: common.UIAbilityContext) {
    this.port = port;
    this.context = context;
    AssetsWeb.setAssetOpener((path: string): Uint8Array | null => {
      try {
        return context.resourceManager.getRawFileContentSync(path);
      } catch (err) {
        return null;
      }
    });
  }

  /** 启动 HTTP 端口（上游 embeddedServer(CIO, port = port)），返回实际绑定端口 */
  async start(): Promise<number> {
    const server: HttpServer = new HttpServer(this.port, (request: HttpRequest): Promise<HttpResponse> => {
      return this.handleRequest(request);
    });
    this.server = server;
    const actualPort: number = await server.start();
    Logger.info(TAG + ' http listening on 0.0.0.0:' + actualPort.toString());
    return actualPort;
  }

  /** 启动 WebSocket 端口（上游 startWebSocket(wsPort)：/bookSourceDebug、/rssSourceDebug、/searchBook） */
  async startWebSocket(wsPort: number): Promise<number> {
    const wsServer: HttpServer = new HttpServer(wsPort, (request: HttpRequest): Promise<HttpResponse> => {
      return Promise.resolve(HttpResponse.text(404, 'text/plain; charset=utf-8', 'Not Found'));
    });
    wsServer.registerWebSocket('/bookSourceDebug', (session: WebSocketServerSession): Promise<void> => {
      return new BookSourceDebugWebSocket(session).handle();
    });
    wsServer.registerWebSocket('/rssSourceDebug', (session: WebSocketServerSession): Promise<void> => {
      return new RssSourceDebugWebSocket(session).handle();
    });
    wsServer.registerWebSocket('/searchBook', (session: WebSocketServerSession): Promise<void> => {
      return new BookSearchWebSocket(session).handle();
    });
    this.wsServer = wsServer;
    const actualPort: number = await wsServer.start();
    Logger.info(TAG + ' websocket listening on 0.0.0.0:' + actualPort.toString());
    return actualPort;
  }

  /** 停止两个端口（上游 server?.stop(0, 0); wsServer?.stop(0, 0)） */
  async stop(): Promise<void> {
    const server: HttpServer | null = this.server;
    this.server = null;
    if (server !== null) {
      await server.stop();
    }
    const wsServer: HttpServer | null = this.wsServer;
    this.wsServer = null;
    if (wsServer !== null) {
      await wsServer.stop();
    }
  }

  /** 路由分派（上游 routing { ... } 的本端承载；公开供 HTTP 处理器与自测直接驱动） */
  async handleRequest(request: HttpRequest): Promise<HttpResponse> {
    if (request.method === 'POST') {
      return this.handlePostRoute(request);
    }
    if (request.method === 'GET') {
      return this.handleGetRoute(request);
    }
    return HttpResponse.text(404, 'text/plain; charset=utf-8', '');
  }

  private async handlePostRoute(request: HttpRequest): Promise<HttpResponse> {
    const path: string = request.path;
    switch (path) {
      case '/saveBookSource':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return BookSourceController.saveSource(postData);
        });
      case '/saveBookSources':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return BookSourceController.saveSources(postData);
        });
      case '/deleteBookSources':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return BookSourceController.deleteSources(postData);
        });
      case '/saveBook':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return BookController.saveBook(postData);
        });
      case '/deleteBook':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return BookController.deleteBook(postData);
        });
      case '/saveBookProgress':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return BookController.saveBookProgress(postData);
        });
      case '/addLocalBook':
        return this.handleAddLocalBook(request);
      case '/saveReadConfig':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return BookController.saveWebReadConfig(postData);
        });
      case '/saveRssSource':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return RssSourceController.saveSource(postData);
        });
      case '/saveRssSources':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return RssSourceController.saveSources(postData);
        });
      case '/deleteRssSources':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return RssSourceController.deleteSources(postData);
        });
      case '/saveReplaceRule':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return ReplaceRuleController.saveRule(postData);
        });
      case '/deleteReplaceRule':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return ReplaceRuleController.delete(postData);
        });
      case '/testReplaceRule':
        return this.handlePost(request, (postData: string | null): Promise<ReturnData> => {
          return ReplaceRuleController.testRule(postData);
        });
      default:
        return HttpResponse.text(404, 'text/plain; charset=utf-8', '');
    }
  }

  private async handleGetRoute(request: HttpRequest): Promise<HttpResponse> {
    const path: string = request.path;
    if (path === '/cover') {
      if (request.query('path').length > 0) {
        return this.serveCover(request);
      }
      return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
        return BookController.getCover(parameters);
      });
    }
    switch (path) {
      case '/getBookSource':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return BookSourceController.getSource(parameters);
        });
      case '/getBookSources':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return BookSourceController.sources();
        });
      case '/getBookshelf':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return BookController.getBookshelf(parameters);
        });
      case '/getChapterList':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return BookController.getChapterList(parameters);
        });
      case '/refreshToc':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return BookController.refreshToc(parameters);
        });
      case '/getBookContent':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return BookController.getBookContent(parameters);
        });
      case '/image':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return BookController.getImg(parameters);
        });
      case '/getReadConfig':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return BookController.getWebReadConfig();
        });
      case '/getRssSource':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return RssSourceController.getSource(parameters);
        });
      case '/getRssSources':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return RssSourceController.sources();
        });
      case '/getReplaceRules':
        return this.handleGet(request, (parameters: Map<string, string[]>): Promise<ReturnData | null> => {
          return ReplaceRuleController.allRules();
        });
      default:
        return this.serveStatic(request);
    }
  }

  private async serveStatic(request: HttpRequest): Promise<HttpResponse> {
    WebService.serve();
    let uri: string = request.path;
    if (uri.endsWith('/')) {
      uri += 'index.html';
    }
    const bytes: Uint8Array | null = this.assetsWeb.getInputStream(uri);
    if (bytes !== null) {
      return HttpResponse.bytes(200, this.assetsWeb.getMimeType(uri), bytes);
    }
    return HttpResponse.text(404, 'text/plain; charset=utf-8', '');
  }

  private async handlePost(request: HttpRequest, block: PostHandler): Promise<HttpResponse> {
    WebService.serve();
    try {
      const postData: string = decoder.decodeToString(request.body);
      const returnData: ReturnData = await block(postData);
      return KtorServer.respondReturnData(returnData);
    } catch (err) {
      Logger.error(TAG + ' handlePost failed: ' + KtorServer.errorMessage(err));
      return KtorServer.respondReturnData(new ReturnData().setErrorMsg(KtorServer.errorMessage(err)));
    }
  }

  private async handleGet(request: HttpRequest, block: GetHandler): Promise<HttpResponse> {
    WebService.serve();
    try {
      const parameters: Map<string, string[]> = new Map<string, string[]>();
      request.queryParams.forEach((value: string, key: string): void => {
        parameters.set(key, [value]);
      });
      const returnData: ReturnData | null = await block(parameters);
      if (returnData !== null) {
        return KtorServer.respondReturnData(returnData);
      }
      return HttpResponse.text(404, 'text/plain; charset=utf-8', '');
    } catch (err) {
      Logger.error(TAG + ' handleGet failed: ' + KtorServer.errorMessage(err));
      return KtorServer.respondReturnData(new ReturnData().setErrorMsg(KtorServer.errorMessage(err)));
    }
  }

  /** 上游 respondReturnData：Bitmap→PNG（本端未落地）、其余 call.respond(returnData)（Gson JSON，null 键省略） */
  private static respondReturnData(returnData: ReturnData): HttpResponse {
    const data: Object | null = returnData.data;
    if (data instanceof Uint8Array) {
      return HttpResponse.bytes(200, 'image/png', data as Uint8Array);
    }
    const payload: Record<string, Object | null> = {};
    payload['isSuccess'] = returnData.isSuccess;
    payload['errorMsg'] = returnData.errorMsg;
    if (data !== null) {
      payload['data'] = data;
    }
    return HttpResponse.json(200, JSON.stringify(payload));
  }

  private static errorMessage(err: Object): string {
    const error: Error = err as Error;
    if (error.message !== undefined && error.message.length > 0) {
      return error.message;
    }
    return 'Unknown error';
  }

  /** 上游 /addLocalBook：解析 multipart（fileName + 文件部件）→ 临时文件 → BookController.addLocalBook */
  private async handleAddLocalBook(request: HttpRequest): Promise<HttpResponse> {
    WebService.serve();
    const contentType: string = request.header('content-type');
    const boundaryIndex: number = contentType.indexOf('boundary=');
    if (boundaryIndex < 0) {
      return HttpResponse.text(400, 'text/plain; charset=utf-8', 'Missing fileName or fileData');
    }
    let boundary: string = contentType.substring(boundaryIndex + 'boundary='.length).trim();
    const semicolon: number = boundary.indexOf(';');
    if (semicolon >= 0) {
      boundary = boundary.substring(0, semicolon).trim();
    }
    if (boundary.startsWith('"') && boundary.endsWith('"')) {
      boundary = boundary.substring(1, boundary.length - 1);
    }
    const form: MultipartForm = parseMultipart(request.body, boundary);
    const fileName: string | null = form.fileName !== null ? form.fileName : form.fileOriginalName;
    if (fileName === null || form.fileBytes === null) {
      return HttpResponse.text(400, 'text/plain; charset=utf-8', 'Missing fileName or fileData');
    }
    const tempFile: string = this.context.cacheDir + '/upload_' + Date.now().toString();
    try {
      const file: fs.File = fs.openSync(tempFile,
        fs.OpenMode.CREATE | fs.OpenMode.READ_WRITE | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, form.fileBytes.buffer);
      } finally {
        fs.closeSync(file);
      }
      const parameters: Map<string, string[]> = new Map<string, string[]>();
      parameters.set('fileName', [fileName]);
      const files: Map<string, string> = new Map<string, string>();
      files.set('fileData', tempFile);
      const returnData: ReturnData = await BookController.addLocalBook(parameters, files);
      return KtorServer.respondReturnData(returnData);
    } catch (err) {
      Logger.error(TAG + ' addLocalBook failed: ' + KtorServer.errorMessage(err));
      return KtorServer.respondReturnData(new ReturnData().setErrorMsg(KtorServer.errorMessage(err)));
    } finally {
      try {
        fs.unlinkSync(tempFile);
      } catch (err) {
        // 临时文件不存在时忽略
      }
    }
  }

  /** 本端扩展：/cover?path=<沙箱图片路径> 封面代理（旧 service/web/WebApi.ets#serveCover 迁入，MIME 走 AssetsWeb） */
  private serveCover(request: HttpRequest): HttpResponse {
    const path: string = request.query('path');
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return HttpResponse.text(404, 'text/plain; charset=utf-8', 'Remote cover is not proxied');
    }
    const lower: string = path.toLowerCase();
    let imageExt: boolean = false;
    for (const ext of COVER_EXTENSIONS) {
      if (lower.endsWith(ext)) {
        imageExt = true;
        break;
      }
    }
    if (!imageExt) {
      return HttpResponse.text(403, 'text/plain; charset=utf-8', 'Only image files are served');
    }
    const sandbox: string = this.context.filesDir;
    const cache: string = this.context.cacheDir;
    const temp: string = this.context.tempDir;
    if (!path.startsWith(sandbox) && !path.startsWith(cache) && !path.startsWith(temp)) {
      return HttpResponse.text(403, 'text/plain; charset=utf-8', 'Path is outside the app sandbox');
    }
    try {
      const stat: fs.Stat = fs.statSync(path);
      const size: number = stat.size;
      if (size <= 0 || size > MAX_COVER_BYTES) {
        return HttpResponse.text(404, 'text/plain; charset=utf-8', 'Cover is empty or too large');
      }
      const file: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      try {
        fs.readSync(file.fd, buffer);
      } finally {
        fs.closeSync(file);
      }
      return HttpResponse.bytes(200, this.assetsWeb.getMimeType(path), new Uint8Array(buffer));
    } catch (err) {
      Logger.warn(TAG + ' cover failed: ' + JSON.stringify(err));
      return HttpResponse.text(404, 'text/plain; charset=utf-8', 'Cover not found');
    }
  }
}
