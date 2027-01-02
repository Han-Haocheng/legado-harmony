// cases/misc-m4-web/src/scenarios.ts —— 其余逻辑根批 M-4（#741）重放：
// 与 harness/Main.kt 逐场景逐行同构；被测逻辑 = .tmp/tree 下的产品真身 .ets 转 .ts
// （AssetsWeb / BookSourceDebugWebSocket / RssSourceDebugWebSocket / BookSearchWebSocket / KtorServer /
//  WebSocketProtocol / HttpServer；协作方 Debug、AppModule、SearchBooksUseCase、控制器、WebService 走 __stubs 边界替身）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const ETS = resolve(CASE_DIR, '.tmp/tree/entry/src/main/ets');

async function load(rel: string): Promise<any> {
  return await import(pathToFileURL(join(ETS, rel + '.ts')).href);
}
async function loadRaw(file: string): Promise<any> {
  return await import(pathToFileURL(join(ETS, file)).href);
}

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];
function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) if (item.scenario === name) box = item;
  if (box === undefined) { box = { scenario: name, pages: [] }; scenarios.push(box); }
  box.pages.push({ text });
}
function enc(text: string): Uint8Array { return new Uint8Array(Buffer.from(text, 'utf8')); }
function hexText(text: string): string { return Buffer.from(text, 'utf8').toString('hex'); }
function hexBytes(bytes: Uint8Array): string { return Buffer.from(bytes).toString('hex'); }
function concatBytes(parts: Uint8Array[]): Uint8Array {
  let total = 0;
  for (const p of parts) total += p.length;
  const out = new Uint8Array(total);
  let off = 0;
  for (const p of parts) { out.set(p, off); off += p.length; }
  return out;
}

function makeSession(frames: string[]): any {
  const queue = frames.map((t: string): any => ({ isText: true, text: t }));
  const sent: string[] = [];
  const closed: string[] = [];
  const incoming = {
    async next(): Promise<any> {
      // 重放恒定性：每取一帧前让出微任务，使后台搜索任务按 Kotlin 同步 launch 的口径先跑完
      for (let i = 0; i < 100; i++) { await Promise.resolve(); }
      return queue.length > 0 ? queue.shift() : null;
    },
  };
  const session = {
    incoming,
    async send(message: string): Promise<void> { sent.push(message); },
    async close(reason: any): Promise<void> { closed.push(reason.code + ':' + reason.reason); },
  };
  return { session, sent, closed };
}

async function main(): Promise<void> {
  const debugMod = await loadRaw('__stubs/debug.ts');
  const appModuleMod = await loadRaw('__stubs/app_module.ts');
  const Debug = debugMod.Debug;
  const AppModule = appModuleMod.AppModule;
  const EV: any = { Message: 'Message', SearchSource: 'SearchSource', InfoSource: 'InfoSource', TocSource: 'TocSource',
    ContentSource: 'ContentSource', Error: 'Error', Completed: 'Completed' };

  // ---------------- s01 AssetsWeb ----------------
  {
    const { AssetsWeb } = await load('web/utils/AssetsWeb');
    const s = 's01_assets_web';
    const assets = new Map<string, Uint8Array>();
    assets.set('web/index.html', enc('<html>index</html>'));
    assets.set('web/assets/app.js', enc('console.log(1);'));
    assets.set('custom/index.html', enc('custom'));
    const opened: string[] = [];
    AssetsWeb.setAssetOpener((path: string): Uint8Array => {
      opened.push(path);
      if (!assets.has(path)) throw new Error('missing ' + path);
      return assets.get(path) as Uint8Array;
    });
    const w = new AssetsWeb('web');
    const mimePaths = ['index.html', 'a.HTM', 'app.js', 'style.css', 'favicon.ico', 'cover.jpg',
      'pic.PNG', 'icon.svg', 'data.json', 'noext', 'dir.with.dot/file', 'file.txt'];
    for (const path of mimePaths) { rec(s, 'mime:' + path + '=' + w.getMimeType(path)); }
    let r: Uint8Array | null = w.getInputStream('index.html');
    rec(s, 'in:index.html=' + (r === null ? 'null' : Buffer.from(r).toString('utf8')));
    rec(s, 'opened=' + opened.join('|'));
    r = w.getInputStream('//assets//app.js');
    rec(s, 'in:assets/app.js=' + (r === null ? 'null' : Buffer.from(r).toString('utf8')));
    rec(s, 'opened=' + opened.join('|'));
    r = w.getInputStream('/x.css');
    rec(s, 'in:x.css=' + (r === null ? 'null' : Buffer.from(r).toString('utf8')));
    rec(s, 'opened=' + opened.join('|'));
    r = w.getInputStream('../../etc/passwd');
    rec(s, 'in:passwd=' + (r === null ? 'null' : Buffer.from(r).toString('utf8')));
    rec(s, 'opened=' + opened.join('|'));
    const emptyRoot = new AssetsWeb('');
    r = emptyRoot.getInputStream('index.html');
    rec(s, 'in:emptyroot=' + (r === null ? 'null' : Buffer.from(r).toString('utf8')));
    rec(s, 'opened=' + opened.join('|'));
    const customRoot = new AssetsWeb('custom/');
    r = customRoot.getInputStream('//index.html');
    rec(s, 'in:customroot=' + (r === null ? 'null' : Buffer.from(r).toString('utf8')));
    rec(s, 'opened=' + opened.join('|'));
  }

  // ---------------- s02–s04 BookSourceDebugWebSocket ----------------
  {
    const { BookSourceDebugWebSocket } = await load('web/socket/BookSourceDebugWebSocket');
    const s2 = 's02_book_debug_invalid_json';
    Debug.reset(); AppModule.bookSourcesMap.clear();
    let sess = makeSession(['not json', '{"tag":"t1","key":"k1"}']);
    await new BookSourceDebugWebSocket(sess.session).handle();
    rec(s2, 'case=non_json|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));
    Debug.reset();
    sess = makeSession(['[1,2]', '{"tag":"t1","key":"k1"}']);
    await new BookSourceDebugWebSocket(sess.session).handle();
    rec(s2, 'case=json_array|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));
    rec(s2, 'starts=' + Debug.starts.join('|') + '|cancels=' + Debug.cancellations.join('|'));

    const s3 = 's03_book_debug_empty_fields';
    const payloads: [string, string][] = [
      ['{"tag":"","key":"k1"}', 'empty_tag'],
      ['{"key":"k1"}', 'missing_tag'],
      ['{"tag":"   ","key":"k1"}', 'blank_tag'],
      ['{"tag":"t1","key":""}', 'empty_key'],
      ['{"tag":"t1"}', 'missing_key'],
    ];
    for (const [payload, label] of payloads) {
      Debug.reset();
      const one = makeSession([payload]);
      await new BookSourceDebugWebSocket(one.session).handle();
      rec(s3, 'case=' + label + '|sent=' + one.sent.join('¦') + '|closed=' + one.closed.join('¦'));
    }

    const s4 = 's04_book_debug_flow';
    Debug.reset();
    AppModule.bookSourcesMap.set('bs1', { bookSourceUrl: 'bs1', bookSourceName: '书源一' });
    Debug.bookScript.set('book:bs1|k1', [
      { kind: EV.Message, message: 'm1' },
      { kind: EV.InfoSource, message: 'payload-skip' },
      { kind: EV.TocSource, message: 'toc' },
      { kind: EV.Message, message: 'm2' },
      { kind: EV.Completed, message: 'done' },
    ]);
    let flow = makeSession(['{"tag":"bs1","key":"k1"}']);
    await new BookSourceDebugWebSocket(flow.session).handle();
    rec(s4, 'case=terminal_flow|sent=' + flow.sent.join('¦') + '|closed=' + flow.closed.join('¦'));
    rec(s4, 'starts=' + Debug.starts.join('|') + '|cancels=' + Debug.cancellations.join('|'));

    Debug.reset();
    AppModule.bookSourcesMap.set('bs1', { bookSourceUrl: 'bs1', bookSourceName: '书源一' });
    Debug.bookScript.set('book:bs1|k1', [{ kind: EV.Message, message: 'a' }]);
    flow = makeSession(['{"tag":"bs1","key":"k1"}', 'not-json']);
    await new BookSourceDebugWebSocket(flow.session).handle();
    rec(s4, 'case=second_frame_invalid|sent=' + flow.sent.join('¦') + '|closed=' + flow.closed.join('¦'));
    rec(s4, 'starts=' + Debug.starts.join('|') + '|cancels=' + Debug.cancellations.join('|'));

    Debug.reset();
    flow = makeSession(['{"tag":"missing","key":"k1"}', '{"tag":"bs1","key":"k2"}']);
    await new BookSourceDebugWebSocket(flow.session).handle();
    rec(s4, 'case=missing_then_found|sent=' + flow.sent.join('¦') + '|closed=' + flow.closed.join('¦'));
    rec(s4, 'starts=' + Debug.starts.join('|') + '|cancels=' + Debug.cancellations.join('|'));

    Debug.reset();
    AppModule.bookSourcesMap.set('123', { bookSourceUrl: '123', bookSourceName: '数字源' });
    Debug.bookScript.set('book:123|true', [{ kind: EV.Message, message: 'coerced' }]);
    flow = makeSession(['{"tag": 123, "key": true}']);
    await new BookSourceDebugWebSocket(flow.session).handle();
    rec(s4, 'case=gson_coerce|sent=' + flow.sent.join('¦') + '|closed=' + flow.closed.join('¦'));
    rec(s4, 'starts=' + Debug.starts.join('|') + '|cancels=' + Debug.cancellations.join('|'));
    AppModule.bookSourcesMap.clear();
  }

  // ---------------- s05 RssSourceDebugWebSocket ----------------
  {
    const { RssSourceDebugWebSocket } = await load('web/socket/RssSourceDebugWebSocket');
    const s = 's05_rss_debug';
    Debug.reset(); AppModule.rssSourcesMap.clear();
    let sess = makeSession(['not json']);
    await new RssSourceDebugWebSocket(sess.session).handle();
    rec(s, 'case=non_json|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));
    sess = makeSession(['{"tag":"  "}']);
    await new RssSourceDebugWebSocket(sess.session).handle();
    rec(s, 'case=blank_tag|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));
    Debug.reset();
    AppModule.rssSourcesMap.set('rs1', { sourceUrl: 'rs1', sourceName: '订阅一' });
    Debug.rssScript.set('rss:rs1', [
      { kind: EV.Message, message: 'r1' },
      { kind: EV.SearchSource, message: 'skip' },
      { kind: EV.ContentSource, message: 'skip2' },
      { kind: EV.Error, message: 'r-err' },
    ]);
    sess = makeSession(['{"tag":"rs1"}']);
    await new RssSourceDebugWebSocket(sess.session).handle();
    rec(s, 'case=terminal_flow|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));
    rec(s, 'starts=' + Debug.starts.join('|') + '|cancels=' + Debug.cancellations.join('|'));
    Debug.reset();
    Debug.rssScript.set('rss:rs1', [{ kind: EV.Message, message: 'r2' }]);
    sess = makeSession(['[1,2]', '{"tag":"rs1"}', '{"tag":"missing"}']);
    await new RssSourceDebugWebSocket(sess.session).handle();
    rec(s, 'case=array_ignored_then_found|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));
    rec(s, 'starts=' + Debug.starts.join('|') + '|cancels=' + Debug.cancellations.join('|'));
    AppModule.rssSourcesMap.clear();
  }

  // ---------------- s06/s07 BookSearchWebSocket ----------------
  {
    const { BookSearchWebSocket } = await load('web/socket/BookSearchWebSocket');
    const su = await loadRaw('__stubs/search_usecase.ts');
    const SearchRunEvent = su.SearchRunEvent;
    const SearchBooksUseCase = su.SearchBooksUseCase;
    const BookSearchControl = su.BookSearchControl;
    const s = 's06_book_search';
    const useCase = new SearchBooksUseCase();
    const gateway: any = { currentSettings: { threadCount: 7 } };
    const prefValues = new Map<string, any>([['search_scope', 'group-g'], ['match_mode', 1]]);
    let prefReads: string[] = [];
    const prefs: any = {
      async getString(key: string, def: string): Promise<string> {
        prefReads.push('pref:' + key);
        return prefValues.has(key) ? prefValues.get(key) : def;
      },
      async getInt(key: string, def: number): Promise<number> {
        prefReads.push('pref:' + key);
        return prefValues.has(key) ? prefValues.get(key) : def;
      },
    };
    BookSearchWebSocket.configure(useCase, gateway, prefs);
    const mkBook = (bookUrl: string, name: string = '', author: string = '', time: number = 0): any => ({
      bookUrl, origin: '', originName: '', type: 8, name, author, kind: null, coverUrl: null, intro: null,
      wordCount: null, latestChapterTitle: null, tocUrl: '', time, variable: null, originOrder: 0,
      chapterWordCountText: null, chapterWordCount: -1, respondTime: -1, infoHtml: null, tocHtml: null,
    });
    const mkProgress = (books: any[], resultCount: number, processed: number, total: number): any =>
      new SearchRunEvent('progress', books, [], resultCount, processed, total, false, false);
    const mkFinished = (isEmpty: boolean): any => new SearchRunEvent('finished', [], [], 0, 0, 0, isEmpty, false);

    BookSearchControl.totalResumes = 0;
    let sess = makeSession(['not json']);
    await new BookSearchWebSocket(sess.session).handle();
    rec(s, 'case=non_json|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));
    sess = makeSession(['{"key":"   "}']);
    await new BookSearchWebSocket(sess.session).handle();
    rec(s, 'case=blank_key|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));
    sess = makeSession(['{"other":"x"}']);
    await new BookSearchWebSocket(sess.session).handle();
    rec(s, 'case=missing_key|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));

    useCase.requests.length = 0;
    prefReads = [];
    useCase.script = (_req: any): any[] => [
      new SearchRunEvent('started'),
      mkProgress([mkBook('u1', 'B1', 'A', 100), mkBook('u2', 'B2', '', 200)], 2, 1, 2),
      mkProgress([mkBook('u1', '', '', 100), mkBook('u3', '', '', 300)], 3, 2, 2),
      mkFinished(false),
    ];
    sess = makeSession(['{"key":" sword "}']);
    await new BookSearchWebSocket(sess.session).handle();
    rec(s, 'case=happy|sends=' + sess.sent.length + '|closed=' + sess.closed.join('¦'));
    sess.sent.forEach((text: string, i: number): void => { rec(s, 'case=happy|send[' + i + ']=' + text); });
    rec(s, 'case=happy|reads=' + prefReads.join('|') + '|resumes=' + BookSearchControl.totalResumes);
    rec(s, 'case=happy|exec=' + useCase.requests.join('|'));

    useCase.requests.length = 0; prefReads = []; BookSearchControl.totalResumes = 0;
    useCase.script = (req: any): any[] => [
      mkProgress([mkBook('u1', '', '', 1)], 1, 1, 1),
      mkFinished(false),
    ];
    sess = makeSession(['{"key":"alpha"}', '{"key":"beta"}']);
    await new BookSearchWebSocket(sess.session).handle();
    rec(s, 'case=two_searches|sends=' + sess.sent.length + '|closed=' + sess.closed.join('¦'));
    rec(s, 'case=two_searches|reads=' + prefReads.join('|') + '|resumes=' + BookSearchControl.totalResumes);
    rec(s, 'case=two_searches|exec=' + useCase.requests.join('|'));

    useCase.requests.length = 0; prefReads = [];
    useCase.script = (_req: any): any[] => [new SearchRunEvent('started'), mkFinished(true)];
    sess = makeSession(['{"key":"empty"}']);
    await new BookSearchWebSocket(sess.session).handle();
    rec(s, 'case=finished_no_progress|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));

    useCase.script = null;
    useCase.throwMessage = 'boom';
    sess = makeSession(['{"key":"err"}']);
    await new BookSearchWebSocket(sess.session).handle();
    rec(s, 'case=throw|sent=' + sess.sent.join('¦') + '|closeCodes=' + sess.closed.map((c: string): string => c.split(':')[0]).join(','));
    useCase.throwMessage = null;

    const s7 = 's07_book_search_array';
    useCase.script = (_req: any): any[] => [mkFinished(false)];
    sess = makeSession(['[1,2]', '{"key":"after"}']);
    await new BookSearchWebSocket(sess.session).handle();
    rec(s7, 'case=array_ignored_then_search|sent=' + sess.sent.join('¦') + '|closed=' + sess.closed.join('¦'));
  }

  // ---------------- s08–s10 KtorServer ----------------
  {
    const httpMod = await load('web/HttpServer');
    const { KtorServer } = await load('web/KtorServer');
    const ctrl = await loadRaw('__stubs/controllers.ts');
    const cacheDir = join(CASE_DIR, '.tmp/ktor-cache');
    mkdirSync(cacheDir, { recursive: true });
    const assetMap = new Map<string, Uint8Array>();
    assetMap.set('web/index.html', enc('<html>index</html>'));
    assetMap.set('web/assets/app.js', enc('console.log(1);'));
    const fakeContext: any = {
      resourceManager: {
        getRawFileContentSync(path: string): Uint8Array {
          if (!assetMap.has(path)) throw new Error('missing asset: ' + path);
          return assetMap.get(path) as Uint8Array;
        },
      },
      filesDir: '/sandbox/files', cacheDir, tempDir: '/sandbox/temp',
    };
    const ktor = new KtorServer(1122, fakeContext);
    const makeReq = (method: string, path: string, bodyText?: string, params?: Record<string, string>,
      headers?: Record<string, string>): any => {
      const req = new httpMod.HttpRequest();
      req.method = method;
      req.path = path;
      req.rawQuery = '';
      req.headers = new Map();
      req.queryParams = new Map();
      if (params) for (const k of Object.keys(params)) req.queryParams.set(k, params[k]);
      if (headers) for (const k of Object.keys(headers)) req.headers.set(k.toLowerCase(), headers[k]);
      req.body = bodyText === undefined ? new Uint8Array(0) : enc(bodyText);
      return req;
    };
    const textOf = (resp: any): string => Buffer.from(resp.body).toString('utf8');
    const s7 = 's08_ktor_routes';
    const postPaths = ['/saveBookSource', '/saveBookSources', '/deleteBookSources', '/saveBook',
      '/deleteBook', '/saveBookProgress', '/saveReadConfig', '/saveRssSource', '/saveRssSources',
      '/deleteRssSources', '/saveReplaceRule', '/deleteReplaceRule', '/testReplaceRule'];
    for (const path of postPaths) {
      ctrl.resetControllers();
      const body = '{"p":"' + path + '"}';
      const resp = await ktor.handleRequest(makeReq('POST', path, body));
      rec(s7, 'POST ' + path + ' -> ' + resp.status + ' | ' + textOf(resp) + ' | ' + ctrl.controllerCalls.join('|'));
    }
    const getPaths = ['/getBookSource', '/getBookSources', '/getBookshelf', '/getChapterList', '/refreshToc',
      '/getBookContent', '/cover', '/image', '/getReadConfig', '/getRssSource', '/getRssSources', '/getReplaceRules'];
    for (const path of getPaths) {
      ctrl.resetControllers();
      const resp = await ktor.handleRequest(makeReq('GET', path, undefined, { url: 'u1' }));
      rec(s7, 'GET ' + path + ' -> ' + resp.status + ' | ' + textOf(resp) + ' | ' + ctrl.controllerCalls.join('|'));
    }
    ctrl.resetControllers();
    let resp = await ktor.handleRequest(makeReq('POST', '/unknownPost', '{}'));
    rec(s7, 'POST /unknownPost -> ' + resp.status + ' | ' + textOf(resp));
    resp = await ktor.handleRequest(makeReq('GET', '/getBookSource', undefined, { url: 'a,b' }));
    rec(s7, 'GET multivalue -> ' + resp.status + ' | ' + textOf(resp) + ' | ' + ctrl.controllerCalls.join('|'));

    const s8 = 's09_ktor_static_errors';
    for (const path of ['/', '/index.html', '/assets/app.js', '/missing.js']) {
      resp = await ktor.handleRequest(makeReq('GET', path));
      const ctype = resp.status === 200 ? resp.contentType : '';
      rec(s8, 'GET ' + path + ' -> ' + resp.status + ' | ' + ctype + ' | ' + textOf(resp));
    }
    ctrl.resetControllers();
    resp = await ktor.handleRequest(makeReq('GET', '/cover'));
    rec(s8, 'GET /cover(empty) -> ' + resp.status + ' | ' + textOf(resp) + ' | ' + ctrl.controllerCalls.join('|'));
    ctrl.resetControllers(); ctrl.failNextController();
    resp = await ktor.handleRequest(makeReq('POST', '/saveBook', '{}'));
    rec(s8, 'POST fail -> ' + resp.status + ' | ' + textOf(resp));
    ctrl.resetControllers(); ctrl.failNextController();
    resp = await ktor.handleRequest(makeReq('GET', '/getBookshelf', undefined, { url: 'u1' }));
    rec(s8, 'GET fail -> ' + resp.status + ' | ' + textOf(resp));
    ctrl.resetControllers();
    resp = await ktor.handleRequest(makeReq('POST', '/addLocalBook', ''));
    rec(s8, 'POST /addLocalBook(empty) -> ' + resp.status + ' | ' + textOf(resp) + ' | ' + ctrl.controllerCalls.join('|'));
    ctrl.resetControllers();
    const boundary = 'bound';
    let mpBody = '';
    mpBody += '--' + boundary + '\r\nContent-Disposition: form-data; name="fileName"\r\n\r\nbook.txt\r\n';
    mpBody += '--' + boundary + '\r\nContent-Disposition: form-data; name="fileData"; filename="book.txt"\r\nContent-Type: application/octet-stream\r\n\r\nhello-book\r\n';
    mpBody += '--' + boundary + '--\r\n';
    resp = await ktor.handleRequest(makeReq('POST', '/addLocalBook', mpBody, undefined,
      { 'content-type': 'multipart/form-data; boundary=' + boundary }));
    rec(s8, 'POST /addLocalBook -> ' + resp.status + ' | ' + textOf(resp) + ' | ');
    rec(s8, 'savedFileName=' + ctrl.lastAddLocalBookFileName);

    // s10 ws routes：只替换 HttpServer 的 start/registerWebSocket 两个方法（不触网），跑真实 startWebSocket 注册面
    const proto = httpMod.HttpServer.prototype;
    const origStart = proto.start;
    const origRegister = proto.registerWebSocket;
    const wsPaths: string[] = [];
    proto.start = async function (): Promise<number> { return 1123; };
    proto.registerWebSocket = function (path: string, _handler: any): void { wsPaths.push(path); };
    const ktorWs = new KtorServer(1122, fakeContext);
    await ktorWs.startWebSocket(1123);
    proto.start = origStart;
    proto.registerWebSocket = origRegister;
    rec('s10_ktor_ws_routes', 'wsRoutes=' + wsPaths.join(','));
  }

  // ---------------- s11 RFC 6455 协议层（产品 WebSocketProtocol vs 本案参考） ----------------
  {
    const WP = await load('web/socket/WebSocketProtocol');
    const s = 's11_ws_protocol_reference';
    rec(s, 'accept:rfc=' + WP.websocketAcceptKey('dGhlIHNhbXBsZSBub25jZQ=='));
    rec(s, 'accept:rfc2=' + WP.websocketAcceptKey('x3JJHMbDL1EzLkh9GBhXDw=='));
    rec(s, 'accept:short=' + WP.websocketAcceptKey('abc'));
    const upgrade = 'HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: '
      + WP.websocketAcceptKey('dGhlIHNhbXBsZSBub25jZQ==') + '\r\n\r\n';
    rec(s, 'upgrade:hex=' + hexText(upgrade));
    rec(s, 'frame:text_hello=' + hexBytes(WP.encodeWebSocketFrame(1, enc('hello'), false, null)));
    rec(s, 'frame:masked_hello=' + hexBytes(WP.encodeWebSocketFrame(1, enc('Hello'), true, new Uint8Array([0x37, 0xfa, 0x21, 0x3d]))));
    const f130 = WP.encodeWebSocketFrame(1, enc('a'.repeat(130)), false, null);
    rec(s, 'frame:len130_header=' + hexBytes(f130.slice(0, 4)) + '|total=' + f130.length);
    const f70000 = WP.encodeWebSocketFrame(1, enc('b'.repeat(70000)), false, null);
    rec(s, 'frame:len70000_header=' + hexBytes(f70000.slice(0, 10)) + '|total=' + f70000.length);
    const closePayload = WP.encodeClosePayload(1000, 'bye');
    rec(s, 'frame:close_bye=' + hexBytes(WP.encodeWebSocketFrame(8, closePayload, true, new Uint8Array([5, 6, 7, 8]))));
    const f1 = WP.encodeWebSocketFrame(1, enc('Hello'), true, new Uint8Array([0x37, 0xfa, 0x21, 0x3d]));
    const f2 = WP.encodeWebSocketFrame(1, enc('世界'), true, new Uint8Array([1, 2, 3, 4]));
    const f3 = WP.encodeWebSocketFrame(8, closePayload, true, new Uint8Array([5, 6, 7, 8]));
    const combined = concatBytes([f1, f2, f3]);
    const decoded = WP.decodeWebSocketFrames(combined, true);
    rec(s, 'decode:count=' + decoded.frames.length + '|consumed=' + decoded.consumed);
    decoded.frames.forEach((f: any, i: number): void => {
      rec(s, 'decode[' + i + ']=op=' + f.opcode + ',fin=' + f.fin + ',masked=' + f.masked + ',hex=' + hexBytes(f.payload));
    });
    const unmasked = WP.decodeWebSocketFrames(WP.encodeWebSocketFrame(1, enc('hello'), false, null), true);
    rec(s, 'decode:unmasked_error=' + (unmasked.frames.length === 0 && unmasked.error));
    const partial = combined.slice(0, f1.length + 3);
    const partialDecoded = WP.decodeWebSocketFrames(partial, true);
    rec(s, 'decode:partial_count=' + partialDecoded.frames.length + '|partial_consumed=' + partialDecoded.consumed);
  }

  const target = join(REPO, 'out', 'case', 'misc-m4-web', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, item: Scenario): number => n + item.pages.length, 0), target }) + '\n');
}

main().catch((err: unknown): void => {
  process.stderr.write('scenarios(misc-m4-web): ' + String(err) + '\n');
  process.exit(1);
});
