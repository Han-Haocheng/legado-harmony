import { common } from '@kit.AbilityKit';
import { fileIo as fs } from '@kit.CoreFileKit';
import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { readableCount } from '../ChapterOrder';
import { Logger } from '../../utils/AppLog';
import { HttpRequest, HttpResponse } from '../../web/HttpServer';
import { BookSource } from "../../data/entities/BookSource";

/** 静态资源在 rawfile 里的根目录，见 entry/src/main/resources/rawfile/web/ */
const RAW_PREFIX: string = 'web/';
const INDEX_FILE: string = 'index.html';
/** 封面代理只允许这几个沙箱目录，避免把任意可读文件暴露到局域网 */
const COVER_EXTENSIONS: string[] = ['.jpg', '.jpeg', '.png', '.webp', '.gif', '.bmp'];

/** 书架/详情返回的书籍 JSON，字段名对齐上游 Book.kt（前端 modules/web 的 Book 类型） */
class BookJson {
  bookUrl: string = '';
  tocUrl: string = '';
  origin: string = '';
  originName: string = '';
  name: string = '';
  author: string = '';
  kind: string = '';
  customTag: string = '';
  coverUrl: string = '';
  customCoverUrl: string = '';
  intro: string = '';
  customIntro: string = '';
  remark: string = '';
  charset: string = '';
  type: number = 0;
  group: number = 0;
  isPrivate: boolean = false;
  latestChapterTitle: string = '';
  latestChapterTime: number = 0;
  lastCheckTime: number = 0;
  lastCheckCount: number = 0;
  totalChapterNum: number = 0;
  durChapterTitle: string = '';
  durChapterIndex: number = 0;
  durChapterPos: number = 0;
  durChapterTime: number = 0;
  wordCount: string = '';
  canUpdate: boolean = true;
  order: number = 0;
  originOrder: number = 0;
  variable: string = '';
  syncTime: number = 0;
  addTime: number = 0;
  readTime: number = 0;
  /** 鸿蒙端补充：本地书（前端可据此跳过书源相关操作） */
  isLocal: boolean = false;
}

/** 章节 JSON，字段名对齐上游 BookChapter.kt */
class ChapterJson {
  url: string = '';
  title: string = '';
  isVolume: boolean = false;
  tocLevel: number = 0;
  baseUrl: string = '';
  bookUrl: string = '';
  index: number = 0;
  isVip: boolean = false;
  isPay: boolean = false;
  tag: string = '';
  start: number = -1;
  end: number = -1;
  endPos: number = 0;
}

/** 上游 ReturnData 的等价物：{ isSuccess, errorMsg, data } */
class ApiResult {
  isSuccess: boolean = false;
  errorMsg: string = '';
  data: Object | null = null;
}

/** /api/bookSource 的响应：鸿蒙端还没有书源表，显式说明而不是假装成功 */
class BookSourceListJson {
  supported: boolean = false;
  message: string = '';
  sources: Object[] = [];
}

/** BookSource → 对外 JSON（字段名对齐上游 web 接口） */
function toBookSourceJson(source: BookSource): Object {
  const row: Record<string, string | number | boolean> = {
    'bookSourceUrl': source.bookSourceUrl,
    'bookSourceName': source.bookSourceName,
    'bookSourceGroup': source.bookSourceGroup ?? '',
    'bookSourceType': source.bookSourceType,
    'enabled': source.enabled,
    'customOrder': source.customOrder,
    'enabledExplore': source.enabledExplore,
  };
  return row;
}

function nullable(text: string | null): string {
  return text === null ? '' : text;
}

/**
 * 书籍行 → 对外 JSON。
 *
 * totalChapterNum 换成**可读章数**（卷不占号）：Web 书架显示「共 N 章」，与阅读页、书架、
 * 详情页同一口径；目录没解析过时 readableTotal 传 0，退回书籍行上的总数。
 *
 * durChapterIndex 保持**真实目录下标**不动：前端拿它直接索引 /getChapterList 返回的目录数组
 * （卷也占行），改成可读序号会让「继续阅读」跳到错误的章。
 */
function toBookJson(book: Book, readableTotal: number): BookJson {
  const json: BookJson = new BookJson();
  json.bookUrl = book.bookUrl;
  json.tocUrl = book.tocUrl;
  json.origin = book.origin;
  json.originName = book.originName;
  json.name = book.name;
  json.author = book.author;
  json.kind = nullable(book.kind);
  json.customTag = nullable(book.customTag);
  json.coverUrl = nullable(book.coverUrl);
  json.customCoverUrl = nullable(book.customCoverUrl);
  json.intro = nullable(book.intro);
  json.customIntro = nullable(book.customIntro);
  json.remark = nullable(book.remark);
  json.charset = nullable(book.charset);
  json.type = book.type;
  json.group = book.group;
  json.isPrivate = book.isPrivate;
  json.latestChapterTitle = nullable(book.latestChapterTitle);
  json.latestChapterTime = book.latestChapterTime;
  json.lastCheckTime = book.lastCheckTime;
  json.lastCheckCount = book.lastCheckCount;
  json.totalChapterNum = readableTotal > 0 ? readableTotal : book.totalChapterNum;
  json.durChapterTitle = nullable(book.durChapterTitle);
  json.durChapterIndex = book.durChapterIndex;
  json.durChapterPos = book.durChapterPos;
  json.durChapterTime = book.durChapterTime;
  json.wordCount = nullable(book.wordCount);
  json.canUpdate = book.canUpdate;
  json.order = book.order;
  json.originOrder = book.originOrder;
  json.variable = nullable(book.variable);
  json.syncTime = book.syncTime;
  json.addTime = book.addTime;
  json.readTime = book.readTime;
  json.isLocal = book.origin === 'loc_book' || book.origin.startsWith('webDav::');
  return json;
}

/**
 * 批量装配书籍 JSON：一次取回这些书的目录卷标记（只含 index/isVolume），
 * 用与阅读页相同的换算函数算出可读章数，避免逐本 queryAll 把整本目录读进内存。
 */
async function toBookJsons(books: Book[]): Promise<BookJson[]> {
  const bookUrls: string[] = [];
  for (let i: number = 0; i < books.length; i++) {
    bookUrls.push(books[i].bookUrl);
  }
  let marks: Map<string, BookChapter[]> = new Map<string, BookChapter[]>();
  try {
    marks = await AppModule.chapters.getChapterCacheInfoList(bookUrls);
  } catch (err) {
    // 目录读不出来不影响书架本身：totalChapterNum 退回书籍行上的总数
    Logger.warn('WebApi getChapterCacheInfoList failed: ' + JSON.stringify(err));
  }
  const payload: BookJson[] = [];
  for (let i: number = 0; i < books.length; i++) {
    const book: Book = books[i];
    const chapters: BookChapter[] | undefined = marks.get(book.bookUrl);
    const readableTotal: number = chapters === undefined ? 0 : readableCount(chapters);
    payload.push(toBookJson(book, readableTotal));
  }
  return payload;
}

function toChapterJson(chapter: BookChapter): ChapterJson {
  const json: ChapterJson = new ChapterJson();
  json.url = chapter.url;
  json.title = chapter.title;
  json.isVolume = chapter.isVolume;
  json.tocLevel = chapter.tocLevel;
  json.baseUrl = chapter.baseUrl;
  json.bookUrl = chapter.bookUrl;
  json.index = chapter.index;
  json.isVip = chapter.isVip;
  json.isPay = chapter.isPay;
  json.tag = nullable(chapter.tag);
  json.start = chapter.start === null ? -1 : chapter.start;
  json.end = chapter.end === null ? -1 : chapter.end;
  json.endPos = chapter.endPos;
  return json;
}

/** 按扩展名给 Content-Type，未知一律 octet-stream */
function mimeOf(path: string): string {
  const dot: number = path.lastIndexOf('.');
  const ext: string = dot < 0 ? '' : path.substring(dot + 1).toLowerCase();
  if (ext === 'html' || ext === 'htm') {
    return 'text/html; charset=utf-8';
  }
  if (ext === 'js' || ext === 'mjs') {
    return 'application/javascript; charset=utf-8';
  }
  if (ext === 'css') {
    return 'text/css; charset=utf-8';
  }
  if (ext === 'json') {
    return 'application/json; charset=utf-8';
  }
  if (ext === 'svg') {
    return 'image/svg+xml';
  }
  if (ext === 'png') {
    return 'image/png';
  }
  if (ext === 'jpg' || ext === 'jpeg') {
    return 'image/jpeg';
  }
  if (ext === 'webp') {
    return 'image/webp';
  }
  if (ext === 'gif') {
    return 'image/gif';
  }
  if (ext === 'ico') {
    return 'image/x-icon';
  }
  if (ext === 'woff') {
    return 'font/woff';
  }
  if (ext === 'woff2') {
    return 'font/woff2';
  }
  if (ext === 'ttf') {
    return 'font/ttf';
  }
  if (ext === 'otf') {
    return 'font/otf';
  }
  if (ext === 'txt') {
    return 'text/plain; charset=utf-8';
  }
  return 'application/octet-stream';
}

function okJson(data: Object | null): HttpResponse {
  const result: ApiResult = new ApiResult();
  result.isSuccess = true;
  result.errorMsg = '';
  result.data = data;
  return HttpResponse.json(200, JSON.stringify(result));
}

function failJson(status: number, message: string): HttpResponse {
  const result: ApiResult = new ApiResult();
  result.isSuccess = false;
  result.errorMsg = message;
  result.data = null;
  return HttpResponse.json(status, JSON.stringify(result));
}

function plain(status: number, message: string): HttpResponse {
  return HttpResponse.text(status, 'text/plain; charset=utf-8', message);
}

/**
 * 内置 Web 服务的路由与数据装配。
 *
 * 两组路由：
 *   - /api/*      本端新增的简单 JSON 接口（无信封），见任务约定的最小集
 *   - /getXxx     上游 Ktor 的接口名，返回 { isSuccess, errorMsg, data }，
 *                 让 modules/web 的 Vue 前端不用改代码就能读书架
 * 静态资源来自 rawfile/web/（modules/web 的 dist 产物）。
 */
export class WebApi {
  private context: common.UIAbilityContext;
  /** rawfile 内容缓存：dist 里的文件名带 hash，进程内不会变，重复读没有意义 */
  private static fileCache: Map<string, Uint8Array> = new Map<string, Uint8Array>();

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async handle(request: HttpRequest): Promise<HttpResponse> {
    const path: string = request.path;
    try {
      if (path.startsWith('/api/')) {
        return await this.handleApi(request);
      }
      if (path === '/cover') {
        return this.serveCover(request);
      }
      if (this.isLegacyApi(path)) {
        return await this.handleLegacy(request);
      }
      return this.serveStatic(path);
    } catch (err) {
      Logger.error('WebApi handle ' + path + ' failed: ' + JSON.stringify(err));
      return failJson(500, '服务端内部错误: ' + (err as Error).message);
    }
  }

  /** 上游 Ktor 的路由名（本端只实现只读部分） */
  private isLegacyApi(path: string): boolean {
    return path.startsWith('/get') || path.startsWith('/save') || path.startsWith('/delete')
      || path.startsWith('/add') || path.startsWith('/test') || path.startsWith('/refresh');
  }

  // ---------------- /api/* ----------------

  private async handleApi(request: HttpRequest): Promise<HttpResponse> {
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return failJson(405, '只支持 GET: ' + request.method);
    }
    const path: string = request.path;
    if (path === '/api/bookshelf') {
      const books: Book[] = await AppModule.books.getAll();
      const payload: BookJson[] = await toBookJsons(books);
      return HttpResponse.json(200, JSON.stringify(payload));
    }
    if (path === '/api/book') {
      const bookUrl: string = request.query('url');
      if (bookUrl.length === 0) {
        return failJson(400, '缺少 url 参数');
      }
      const book: Book | null = await AppModule.books.getBook(bookUrl);
      if (book === null) {
        return failJson(404, '书籍不存在: ' + bookUrl);
      }
      const single: BookJson[] = await toBookJsons([book]);
      return HttpResponse.json(200, JSON.stringify(single[0]));
    }
    if (path === '/api/bookSource') {
      // 书源表已实现（data/repository/BookSourceRepository）：这里返回真实数据，
      // 不再用早期阶段的「暂未实现」占位——那会让 Web 前端误判能力边界。
      const sources: BookSource[] = await AppModule.bookSources.getAll();
      const payload: BookSourceListJson = new BookSourceListJson();
      payload.supported = true;
      payload.message = '';
      payload.sources = sources.map((source: BookSource) => toBookSourceJson(source));
      return HttpResponse.json(200, JSON.stringify(payload));
    }
    return failJson(404, '未知接口: ' + path);
  }

  // ---------------- 上游同名接口 ----------------

  private async handleLegacy(request: HttpRequest): Promise<HttpResponse> {
    const path: string = request.path;
    if (request.method !== 'GET' && request.method !== 'HEAD') {
      return failJson(501, '写接口未实现: ' + request.method + ' ' + path);
    }
    if (path === '/getBookshelf') {
      const books: Book[] = await AppModule.books.getAll();
      const payload: BookJson[] = await toBookJsons(books);
      return okJson(payload);
    }
    if (path === '/getBookSources' || path === '/getRssSources' || path === '/getReplaceRules') {
      const empty: Object[] = [];
      return okJson(empty);
    }
    if (path === '/getChapterList') {
      const bookUrl: string = request.query('url');
      if (bookUrl.length === 0) {
        return failJson(400, '缺少 url 参数');
      }
      const chapters: BookChapter[] = await AppModule.chapters.getChapterList(bookUrl);
      const payload: ChapterJson[] = chapters.map((chapter: BookChapter) => toChapterJson(chapter));
      return okJson(payload);
    }
    if (path === '/getReadConfig') {
      // 前端把 data 当 JSON 串再解析一次；本端没有 Web 专用排版配置，回空对象
      return okJson('{}');
    }
    return failJson(501, '接口未实现: ' + path);
  }

  // ---------------- 静态资源 ----------------

  private serveStatic(path: string): HttpResponse {
    let relative: string = path.startsWith('/') ? path.substring(1) : path;
    if (relative.length === 0) {
      relative = INDEX_FILE;
    }
    if (relative.includes('..')) {
      return plain(403, 'Forbidden');
    }
    const bytes: Uint8Array | null = this.readRaw(RAW_PREFIX + relative);
    if (bytes === null) {
      // 前端是单页应用，未知的无扩展名路径回 index.html，其余按 404
      if (relative.indexOf('.') < 0) {
        const index: Uint8Array | null = this.readRaw(RAW_PREFIX + INDEX_FILE);
        if (index !== null) {
          return this.assetResponse(INDEX_FILE, index);
        }
      }
      return plain(404, 'Not Found: ' + path);
    }
    return this.assetResponse(relative, bytes);
  }

  private assetResponse(relative: string, bytes: Uint8Array): HttpResponse {
    const response: HttpResponse = HttpResponse.bytes(200, mimeOf(relative), bytes);
    const isIndex: boolean = relative === INDEX_FILE;
    // 文件名带 hash 的产物可以放心缓存；index.html 必须每次回源，否则换版本后前端不更新
    response.headers.push(isIndex ? 'Cache-Control: no-cache' : 'Cache-Control: max-age=3600');
    return response;
  }

  /** 读 rawfile，读不到返回 null（不是异常） */
  private readRaw(rawPath: string): Uint8Array | null {
    const cached: Uint8Array | undefined = WebApi.fileCache.get(rawPath);
    if (cached !== undefined) {
      return cached;
    }
    try {
      const bytes: Uint8Array = this.context.resourceManager.getRawFileContentSync(rawPath);
      WebApi.fileCache.set(rawPath, bytes);
      return bytes;
    } catch (err) {
      return null;
    }
  }

  // ---------------- 封面代理 ----------------

  /**
   * /cover?path=<沙箱路径>：给 Vue 前端显示本地书封面用。
   * 只放行沙箱目录下的图片文件；远程 URL 不代理（本端没有图片下载缓存）。
   */
  private serveCover(request: HttpRequest): HttpResponse {
    const path: string = request.query('path');
    if (path.length === 0) {
      return plain(400, 'Missing path');
    }
    if (path.startsWith('http://') || path.startsWith('https://')) {
      return plain(404, 'Remote cover is not proxied');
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
      return plain(403, 'Only image files are served');
    }
    const sandbox: string = this.context.filesDir;
    const cache: string = this.context.cacheDir;
    const temp: string = this.context.tempDir;
    if (!path.startsWith(sandbox) && !path.startsWith(cache) && !path.startsWith(temp)) {
      return plain(403, 'Path is outside the app sandbox');
    }
    try {
      const stat: fs.Stat = fs.statSync(path);
      const size: number = stat.size;
      if (size <= 0 || size > 8 * 1024 * 1024) {
        return plain(404, 'Cover is empty or too large');
      }
      const file: fs.File = fs.openSync(path, fs.OpenMode.READ_ONLY);
      const buffer: ArrayBuffer = new ArrayBuffer(size);
      try {
        fs.readSync(file.fd, buffer);
      } finally {
        fs.closeSync(file);
      }
      const response: HttpResponse = HttpResponse.bytes(200, mimeOf(path), new Uint8Array(buffer));
      response.headers.push('Cache-Control: max-age=600');
      return response;
    } catch (err) {
      Logger.warn('WebApi cover failed: ' + JSON.stringify(err));
      return plain(404, 'Cover not found');
    }
  }
}
