// cases/model-remote-m5/src/scenarios.ts —— model 批 M-5（#678）产品真身重放。
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品 11 个 .ets 复制出的 .ts。
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const STUB: any = await import(pathToFileURL(join(TREE, '__replay__/stubs.ts')).href);
const RB: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/remote/RemoteBook.ts')).href);
const RWD: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/remote/RemoteBookWebDav.ts')).href);
const PARA: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/ParagraphBubbleSource.ts')).href);
const CACHE: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/CacheBookModel.ts')).href);
const CMODELS: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/cache/CacheDownloadModels.ts')).href);
const CSTORE: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/cache/CacheDownloadStateStore.ts')).href);
const EXC: any = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/exception/ConcurrentException.ts')).href);

const { Book, BookChapter, BookSource, WebDavFile, Authorization, WebDavStubState,
  CacheDownloadRepository, FakeRepoState, planSuccess, planFailure, planPending, Logger, BubbleSettings } = STUB;
const RemoteBook = RB.RemoteBook;
const RemoteBookWebDav = RWD.RemoteBookWebDav;
const ParagraphBubbleSource = PARA.ParagraphBubbleSource;
const CacheBookModel = CACHE.CacheBookModel;
const mergePendingReadRequest = CACHE.mergePendingReadRequest;
const CacheDownloadRequest = CMODELS.CacheDownloadRequest;
const CacheDownloadSource = CMODELS.CacheDownloadSource;
const ChapterSelectionSingle = CMODELS.ChapterSelectionSingle;
const CacheDownloadStateStore = CSTORE.CacheDownloadStateStore;

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];
function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) if (item.scenario === name) box = item;
  if (box === undefined) { box = { scenario: name, pages: [] }; scenarios.push(box); }
  box.pages.push({ text: text });
}
function esc(s: string | null | undefined): string {
  if (s === null || s === undefined) return 'null';
  let out = '';
  for (const ch of s) {
    if (ch === '"') out += '\\"';
    else if (ch === '\\') out += '\\\\';
    else if (ch === '\n') out += '\\n';
    else if (ch.charCodeAt(0) < 0x20) {
      let h = ch.charCodeAt(0).toString(16);
      while (h.length < 4) h = '0' + h;
      out += '\\u' + h;
    } else out += ch;
  }
  return out;
}
const SCOPE: any = { name: 'test' };
const IO_CONTEXT: any = { name: 'Dispatchers.IO' };
async function settle(): Promise<void> {
  for (let i = 0; i < 80; i++) await Promise.resolve();
}
const sleep = (ms: number): Promise<void> => new Promise<void>((r: () => void) => setTimeout(r, ms));

const WebState: any = {
  onShelf: new Set<string>(),
  networkAvailable: true,
  defaultBookTreeUri: null as string | null,
  savedFiles: [] as string[],
  updateCalls: 0,
  lastOrigin: null as string | null,
};

class TestPlatform {
  currentBookUrl: string | null = null;
  downloaded: Set<number> = new Set<number>();
  failMap: Map<number, number> = new Map<number, number>();
  finishCalls: string[] = [];
  contents: Map<string, string> = new Map<string, string>();
  imageCounts: Map<number, number> = new Map<number, number>();
  networkAvailable(): boolean { return WebState.networkAvailable; }
  async defaultBookTreeUri(): Promise<string | null> { return WebState.defaultBookTreeUri; }
  async saveBookFile(input: Uint8Array, fileName: string): Promise<string> {
    WebState.savedFiles.push(fileName + '|' + new TextDecoder('utf-8').decode(input));
    return 'file:///saved/' + fileName;
  }
  async updateBook(book: any): Promise<void> {
    WebState.updateCalls++;
    WebState.lastOrigin = book.origin;
  }
  isContentScheme(uri: string): boolean { return uri.startsWith('content://'); }
  uriPath(uri: string): string | null { return uri.startsWith('file://') ? uri.substring(7) : null; }
  async readContentBytes(uri: string): Promise<Uint8Array> {
    return WebDavStubState.contentBytesByUri.get(uri) ?? new Uint8Array(0);
  }
  readBookIsCurrent(bookUrl: string): boolean { return this.currentBookUrl === bookUrl; }
  readBookContentLoadFinish(book: any, chapter: any, content: string, resetPageOffset: boolean,
    canceled: boolean, preserveReadAloudPosition: boolean): void {
    this.finishCalls.push('finish|book=' + book.bookUrl + '|ch=' + chapter.index + '|content=' + content +
      '|reset=' + resetPageOffset + '|canceled=' + canceled + '|preserve=' + preserveReadAloudPosition);
  }
  readBookAddDownloaded(index: number): void { this.downloaded.add(index); }
  readBookRemoveFailed(index: number): void { this.failMap.delete(index); }
  readBookIncrementFailed(index: number): void {
    this.failMap.set(index, (this.failMap.get(index) ?? 0) + 1);
  }
  bookHelpGetContent(book: any, chapter: any): string | null {
    return this.contents.get(book.bookUrl + '#' + chapter.index) ?? null;
  }
  bookHelpCountImagesInContent(chapter: any, content: string): number {
    const configured = this.imageCounts.get(chapter.index);
    if (configured !== undefined) return configured;
    const matches = content.match(/<img/g);
    return matches ? matches.length : 0;
  }
}

class TestHost {
  stateStore = new CacheDownloadStateStore();
  cacheBookMap: Map<string, any> = new Map<string, any>();
  successCalls: string[] = [];
  queueEvents: string[] = [];
  removedEvents: string[] = [];
  explicitEvents: string[] = [];
  downloadingEvents: string[] = [];
  errorEvents: string[] = [];
  cachedChapters: number[] = [];
  incrementSuccessCount(bookUrl: string, chapterIndex: number): number {
    this.successCalls.push(bookUrl + ':' + chapterIndex);
    return this.successCalls.length;
  }
  onTaskQueuesChanged(bookUrl: string): void { this.queueEvents.push(bookUrl); }
  onTaskRemoved(bookUrl: string, clearState: boolean = false): void {
    this.removedEvents.push(bookUrl + ':' + clearState);
  }
  onExplicitBookQueued(bookUrl: string): void { this.explicitEvents.push(bookUrl); }
  emitDownloadingIndices(bookUrl: string, indices: Set<number>): void {
    this.downloadingEvents.push(Array.from(indices).sort((a: number, b: number) => a - b).join(','));
  }
  emitDownloadError(bookUrl: string, indices: Set<number>): void {
    this.errorEvents.push(Array.from(indices).sort((a: number, b: number) => a - b).join(','));
  }
  emitChapterCached(chapter: any): void { this.cachedChapters.push(chapter.index); }
  errorIndices(bookUrl: string): Set<number> {
    return this.stateStore.bookState(bookUrl)?.failedIndices ?? new Set<number>();
  }
}

RemoteBook.installShelfPort({
  isOnBookShelf: (fileName: string): boolean => WebState.onShelf.has(fileName),
});
RemoteBookWebDav.installPlatform(new TestPlatform());

function resetAll(): void {
  FakeRepoState.reset();
  WebDavStubState.reset();
  WebState.onShelf.clear();
  WebState.networkAvailable = true;
  WebState.defaultBookTreeUri = null;
  WebState.savedFiles.length = 0;
  WebState.updateCalls = 0;
  WebState.lastOrigin = null;
  Logger.logs.length = 0;
  BubbleSettings.forceSoftwareParagraphBubble = false;
}

function diagBrief(d: any): string {
  return 'w=' + d.waitingChapterCount + '|r=' + d.runningChapterCount + '|t=' + d.trackedChapterTaskCount +
    '|loading=' + d.isLoading + '|retry=' + d.waitingRetry;
}
function countsBrief(model: any): string {
  const c = model.queueCounts();
  return c.first.toString() + ',' + c.second.toString();
}
function setBrief(s: Set<number>): string {
  return Array.from(s).sort((a: number, b: number) => a - b).join(',');
}
function bookStateBrief(host: any, bookUrl: string): string {
  const s = host.stateStore.bookState(bookUrl);
  if (s === null || s === undefined) return 'null';
  return 'waiting=' + s.waitingCount + '|running=' + setBrief(s.runningIndices) +
    '|paused=' + setBrief(s.pausedIndices) +
    '|failed=' + setBrief(s.failedIndices) +
    '|ok=' + s.successCount + '|msg=' + (s.failureMessage ?? 'null') +
    '|progress=' + s.chapterProgress.size;
}
function stateSummary(s: any): string {
  return 'run=' + s.isRunning + '|w=' + s.totalWaiting + '|r=' + s.totalRunning + '|p=' + s.totalPaused +
    '|f=' + s.totalFailure + '|s=' + s.totalSuccess + '|books=' + s.books.size;
}
function specBrief(spec: any): string {
  if (spec === null || spec === undefined) return 'null';
  return spec.displayText + '|' + spec.status + '|' + (spec.displayColor ?? 'null');
}
function mkBook(bookUrl: string, name: string): any {
  const book = new Book();
  book.bookUrl = bookUrl;
  book.name = name;
  return book;
}
function mkChapter(bookUrl: string, index: number, title: string, isVolume: boolean = false): any {
  const ch = new BookChapter(index, title, isVolume, bookUrl);
  FakeRepoState.chapters.set(FakeRepoState.key(bookUrl, index), ch);
  return ch;
}
function newModel(host: any, book: any, platform: any): any {
  return new CacheBookModel(new BookSource('source://s'), book, host, new CacheDownloadRepository(), platform);
}

// ---------- s01 RemoteBook ----------
resetAll();
{
  const dir = new RemoteBook('folderA', 'dav://root/folderA/', 0, 1000);
  rec('s01_remote_book', 'dir=' + dir.filename + '|' + dir.path + '|' + dir.size + '|' +
    dir.lastModify + '|' + dir.contentType + '|' + dir.isOnBookShelf + '|' + dir.isDir);
  const file = new RemoteBook('x.txt', 'dav://root/x.txt', 10, 20, 'txt', true);
  rec('s01_remote_book', 'file=' + file.filename + '|' + file.contentType + '|' + file.isOnBookShelf + '|' + file.isDir);
  const dirFile = new WebDavFile('sub', 'dav://root/sub/', 0, 500, true);
  const fromDir = RemoteBook.fromWebDavFile(dirFile);
  rec('s01_remote_book', 'fromDir=' + fromDir.filename + '|' + fromDir.contentType + '|' + fromDir.isOnBookShelf + '|' + fromDir.isDir);
  WebState.onShelf.add('a.epub');
  WebState.onShelf.add('b.epub');
  const fromFile = RemoteBook.fromWebDavFile(new WebDavFile('a.epub', 'dav://root/a.epub', 123, 999, false));
  rec('s01_remote_book', 'fromFile=' + fromFile.filename + '|' + fromFile.path + '|' + fromFile.size + '|' +
    fromFile.lastModify + '|' + fromFile.contentType + '|' + fromFile.isOnBookShelf + '|' + fromFile.isDir);
  const noDot = RemoteBook.fromWebDavFile(new WebDavFile('README', 'dav://root/README', 70, 800, false));
  rec('s01_remote_book', 'noDot=' + noDot.contentType + '|' + noDot.isOnBookShelf);
  const multiDot = RemoteBook.fromWebDavFile(new WebDavFile('b.tar.gz', 'dav://root/b.tar.gz', 5, 6, false));
  rec('s01_remote_book', 'multiDot=' + multiDot.contentType);
}

// ---------- s02 RemoteBookManager 方法形状 ----------
{
  const src = readFileSync(join(TREE, 'entry/src/main/ets/model/remote/RemoteBookManager.ts'), 'utf8');
  const methods: string[] = [];
  const re = /^\s+(\w+)\(([^)]*)\):\s*Promise<[^>]*>\s*\{\s*throw new Error\("abstract method"\);\s*\}/gm;
  let m: RegExpExecArray | null = null;
  while ((m = re.exec(src)) !== null) {
    const name = m[1];
    const params = m[2].trim().length === 0 ? 0 : m[2].split(',').length;
    methods.push(name + '|' + params);
  }
  methods.sort();
  for (const line of methods) rec('s02_remote_manager_shape', line);
}

// ---------- s03 RemoteBookWebDav 列目录 ----------
resetAll();
{
  WebDavStubState.listFilesByPath.set('dav://root/books/', [
    new WebDavFile('sub', 'dav://root/books/sub/', 0, 100, true),
    new WebDavFile('a.txt', 'dav://root/books/a.txt', 10, 200, false),
    new WebDavFile('b.epub', 'dav://root/books/b.epub', 20, 300, false),
    new WebDavFile('c.azw3', 'dav://root/books/c.azw3', 30, 400, false),
    new WebDavFile('d.zip', 'dav://root/books/d.zip', 40, 500, false),
    new WebDavFile('e.cbz', 'dav://root/books/e.cbz', 50, 600, false),
    new WebDavFile('f.jpg', 'dav://root/books/f.jpg', 60, 700, false),
    new WebDavFile('noext', 'dav://root/books/noext', 70, 800, false),
  ]);
  WebState.onShelf.add('a.txt');
  WebState.onShelf.add('b.epub');
  WebState.networkAvailable = true;
  const manager = new RemoteBookWebDav('dav://root/', new Authorization('u', 'p'));
  await manager.init();
  rec('s03_webdav_list', 'makeAsDir=' + WebDavStubState.makeAsDirCalls.join(','));
  const books = await manager.getRemoteBookList('dav://root/books/');
  rec('s03_webdav_list', 'count=' + books.length);
  for (const b of books) {
    rec('s03_webdav_list', 'item=' + b.filename + '|' + b.contentType + '|' + b.isDir + '|' + b.isOnBookShelf);
  }
  WebState.networkAvailable = false;
  let networkErr = 'none';
  try { await manager.getRemoteBookList('dav://root/books/'); } catch (e) { networkErr = (e as Error).message; }
  rec('s03_webdav_list', 'networkErr=' + networkErr);
}

// ---------- s04 RemoteBookWebDav 取单书 ----------
resetAll();
{
  const path = 'dav://root/books/b.epub';
  WebDavStubState.fileByPath.set(path, new WebDavFile('b.epub', path, 20, 300, false));
  WebState.onShelf.add('b.epub');
  const manager = new RemoteBookWebDav('dav://root/', new Authorization('u', 'p'));
  await manager.init();
  const book = await manager.getRemoteBook(path);
  rec('s04_webdav_get_book', 'found=' + (book === null ? 'null' :
    book.filename + '|' + book.path + '|' + book.contentType + '|' + book.isOnBookShelf));
  const missing = await manager.getRemoteBook('dav://root/books/missing.epub');
  rec('s04_webdav_get_book', 'missing=' + (missing === null ? 'null' : missing.filename));
  WebState.networkAvailable = false;
  let networkErr = 'none';
  try { await manager.getRemoteBook(path); } catch (e) { networkErr = (e as Error).message; }
  rec('s04_webdav_get_book', 'networkErr=' + networkErr);
}

// ---------- s05 RemoteBookWebDav 下载 ----------
resetAll();
{
  const path = 'dav://root/books/a.txt';
  WebDavStubState.downloadBytesByPath.set(path, new TextEncoder().encode('HELLO'));
  const manager = new RemoteBookWebDav('dav://root/', new Authorization('u', 'p'));
  await manager.init();
  const rb = new RemoteBook('a.txt', path, 5, 1, 'txt', false);
  WebState.networkAvailable = false;
  let noTree = 'none';
  try { await manager.downloadRemoteBook(rb); } catch (e) { noTree = (e as Error).message; }
  rec('s05_webdav_download', 'noTree=' + noTree + '|saved=' + WebState.savedFiles.length);
  WebState.defaultBookTreeUri = 'content://tree';
  let noNet = 'none';
  try { await manager.downloadRemoteBook(rb); } catch (e) { noNet = (e as Error).message; }
  rec('s05_webdav_download', 'noNet=' + noNet);
  WebState.networkAvailable = true;
  const uri = await manager.downloadRemoteBook(rb);
  rec('s05_webdav_download', 'uri=' + uri);
  rec('s05_webdav_download', 'saved=' + WebState.savedFiles.join(';'));
}

// ---------- s06 RemoteBookWebDav 上传 ----------
resetAll();
{
  WebDavStubState.contentBytesByUri.set('content://local/book.epub', new TextEncoder().encode('CON'));
  const manager = new RemoteBookWebDav('dav://root/books/', new Authorization('u', 'p'), 42);
  await manager.init();
  const book = mkBook('content://local/book.epub', 'n');
  book.originName = 'book.epub';
  book.origin = 'old';
  await manager.upload(book);
  rec('s06_webdav_upload', 'contentUpload=' + WebDavStubState.uploadContent.join(';'));
  rec('s06_webdav_upload', 'contentOrigin=' + book.origin);
  rec('s06_webdav_upload', 'contentUpdates=' + WebState.updateCalls + '|' + WebState.lastOrigin);
  const manager2 = new RemoteBookWebDav('dav://root/books/', new Authorization('u', 'p'), null);
  await manager2.init();
  const book2 = mkBook('file:///storage/books/b.epub', 'n2');
  book2.originName = 'b.epub';
  book2.origin = 'old2';
  await manager2.upload(book2);
  rec('s06_webdav_upload', 'fileUploads=' + WebDavStubState.uploadFiles.join(';'));
  rec('s06_webdav_upload', 'fileOrigin=' + book2.origin);
  rec('s06_webdav_upload', 'fileUpdates=' + WebState.updateCalls + '|' + WebState.lastOrigin);
  WebState.networkAvailable = false;
  let netErr = 'none';
  try { await manager.upload(book2); } catch (e) { netErr = (e as Error).message; }
  rec('s06_webdav_upload', 'netErr=' + netErr);
}

// ---------- s07 RemoteBookWebDav 删除 ----------
resetAll();
{
  const manager = new RemoteBookWebDav('dav://root/books/', new Authorization('u', 'p'));
  await manager.init();
  await manager.delete('dav://root/books/a.txt');
  rec('s07_webdav_delete', 'deleted=' + WebDavStubState.deleteCalls.join(';'));
  WebState.networkAvailable = false;
  let netErr = 'none';
  try { await manager.delete('dav://root/books/a.txt'); } catch (e) { netErr = (e as Error).message; }
  rec('s07_webdav_delete', 'netErr=' + netErr);
}

// ---------- s08 ParagraphBubbleSource 原生气泡 ----------
resetAll();
{
  rec('s08_paragraph_native', 'p1=' + specBrief(ParagraphBubbleSource.parse('dp:12')));
  rec('s08_paragraph_native', 'p2=' + specBrief(ParagraphBubbleSource.parse('dp:3,{"displayText":"标题","status":"emphasis","displayColor":"#ff0000"}')));
  rec('s08_paragraph_native', 'p3=' + specBrief(ParagraphBubbleSource.parse('dp:5,{"num":"7","count":"8","text":"9","label":"10"}')));
  rec('s08_paragraph_native', 'p4=' + specBrief(ParagraphBubbleSource.parse('dp:5,{"count":"8","text":"9"}')));
  rec('s08_paragraph_native', 'p5=' + specBrief(ParagraphBubbleSource.parse('dp:5,{"text":"9","label":"10"}')));
  rec('s08_paragraph_native', 'p6=' + specBrief(ParagraphBubbleSource.parse('dp:5,{"label":"10"}')));
  rec('s08_paragraph_native', 'p7=' + specBrief(ParagraphBubbleSource.parse('dp:4,{"color":"#123"}')));
  rec('s08_paragraph_native', 'p8=' + specBrief(ParagraphBubbleSource.parse('dp:6,{"displayText":"","num":"2"}')));
  rec('s08_paragraph_native', 'p9=' + specBrief(ParagraphBubbleSource.parse('   ')));
  rec('s08_paragraph_native', 'p10=' + specBrief(ParagraphBubbleSource.parse('dp:')));
  rec('s08_paragraph_native', 'p11=' + specBrief(ParagraphBubbleSource.parse('DP:8')));
  rec('s08_paragraph_native', 'c1=' + ParagraphBubbleSource.isParagraphComment('dp:12'));
  rec('s08_paragraph_native', 'c2=' + ParagraphBubbleSource.isParagraphComment('dp:3,{"type":"cmt"}'));
  rec('s08_paragraph_native', 'c3=' + ParagraphBubbleSource.isParagraphComment('https://x/y.jpg,{"click":"showCmt(1)"}'));
  rec('s08_paragraph_native', 'c4=' + ParagraphBubbleSource.isParagraphComment('https://x/y.jpg,{"pclick":"showComment(1)"}'));
  rec('s08_paragraph_native', 'c5=' + ParagraphBubbleSource.isParagraphComment('https://x/y.jpg,{"click":"paragraph"}'));
  rec('s08_paragraph_native', 'c6=' + ParagraphBubbleSource.isParagraphComment('https://x/y.jpg'));
  rec('s08_paragraph_native', 'c7=' + ParagraphBubbleSource.isParagraphComment('https://x/y.jpg,{"type":"review"}'));
  rec('s08_paragraph_native', 'c8=' + ParagraphBubbleSource.isParagraphComment('https://x/y.jpg,{"type":"nope"}'));
}

// ---------- s09 ParagraphBubbleSource bubble:// 方案 ----------
resetAll();
{
  rec('s09_paragraph_scheme', 's1=' + specBrief(ParagraphBubbleSource.parse('bubble://paragraph?displayText=%E7%AC%AC%201&status=emphasis&displayColor=%23abc')));
  rec('s09_paragraph_scheme', 's2=' + specBrief(ParagraphBubbleSource.parse('bubble://paragraph?num=3')));
  rec('s09_paragraph_scheme', 's3=' + specBrief(ParagraphBubbleSource.parse('bubble://paragraph?displayText=&num=4')));
  rec('s09_paragraph_scheme', 's4=' + specBrief(ParagraphBubbleSource.parse('bubble://paragraph?color=%23123')));
  rec('s09_paragraph_scheme', 's5=' + specBrief(ParagraphBubbleSource.parse('bubble://paragraph?DisplayText=Hi&STATUS=warn')));
  rec('s09_paragraph_scheme', 's6=' + specBrief(ParagraphBubbleSource.parse('bubble://paragraph?displayText=a+b')));
  rec('s09_paragraph_scheme', 's7=' + specBrief(ParagraphBubbleSource.parse('bubble://paragraph')));
  rec('s09_paragraph_scheme', 's8=' + specBrief(ParagraphBubbleSource.parse('bubble://paragraph?displayText=')));
  rec('s09_paragraph_scheme', 'c1=' + ParagraphBubbleSource.isParagraphComment('bubble://paragraph'));
  rec('s09_paragraph_scheme', 'c2=' + ParagraphBubbleSource.isParagraphComment('bubble://paragraph?x=1'));
}

// ---------- s10 ParagraphBubbleSource 强制软件气泡 ----------
resetAll();
{
  BubbleSettings.forceSoftwareParagraphBubble = true;
  const b64Markup = Buffer.from('<svg><text>3</text></svg>', 'utf8').toString('base64');
  const svgSrc = 'data:image/svg+xml;base64,' + b64Markup + ',{"style":"TEXT","type":"cmt"}';
  rec('s10_paragraph_forced', 'svgBase64=' + specBrief(ParagraphBubbleSource.parse(svgSrc)));
  const plainSrc = 'data:image/svg+xml,%3Csvg%3E%3Ctext%3E9%3C%2Ftext%3E%3C%2Fsvg%3E,{"style":"TEXT","type":"comment"}';
  rec('s10_paragraph_forced', 'svgPlain=' + specBrief(ParagraphBubbleSource.parse(plainSrc)));
  rec('s10_paragraph_forced', 'textParam=' + specBrief(ParagraphBubbleSource.parse('https://img/x.png?displayText=7,{"style":"TEXT","pclick":"showComment(1)"}')));
  rec('s10_paragraph_forced', 'colorParam=' + specBrief(ParagraphBubbleSource.parse('https://img/x.png?displayText=Lo&color=%23f00,{"style":"TEXT","click":"showCmt(1)"}')));
  rec('s10_paragraph_forced', 'styleRow=' + specBrief(ParagraphBubbleSource.parse('https://img/x.png,{"style":"ROW","type":"cmt","displayText":"X"}')));
  rec('s10_paragraph_forced', 'noText=' + specBrief(ParagraphBubbleSource.parse('https://img/x.png,{"style":"TEXT","type":"foo","click":"bar"}')));
  rec('s10_paragraph_forced', 'commentSvg=' + ParagraphBubbleSource.isParagraphComment(svgSrc));
  BubbleSettings.forceSoftwareParagraphBubble = false;
  rec('s10_paragraph_forced', 'forceOff=' + specBrief(ParagraphBubbleSource.parse(svgSrc)));
}

// ---------- s11 CacheBookModel 基础状态 ----------
resetAll();
{
  const host = new TestHost();
  const book = mkBook('book://b1', 'Book1');
  const platform = new TestPlatform();
  const model = newModel(host, book, platform);
  rec('s11_cachebook_basic', 'init=' + diagBrief(model.diagnostics()) + '|run=' + model.isRun() +
    '|stop=' + model.isStop() + '|queued=' + model.hasQueuedDownloads() +
    '|runnable=' + model.hasRunnableDownloads() + '|launchable=' + model.hasLaunchableChapters() +
    '|paused=' + model.isPaused() + '|pausedCount=' + model.pausedCount());
  model.addDownload(1, 3);
  rec('s11_cachebook_basic', 'add=' + countsBrief(model) + '|explicit=' + host.explicitEvents.length +
    '|queueEvents=' + host.queueEvents.length + '|inMap=' + (host.cacheBookMap.get(book.bookUrl) === model));
  model.setLoading();
  rec('s11_cachebook_basic', 'loading=' + diagBrief(model.diagnostics()) + '|run=' + model.isRun() +
    '|runnable=' + model.hasRunnableDownloads() + '|launchable=' + model.hasLaunchableChapters() +
    '|queueEvents=' + host.queueEvents.length);
  rec('s11_cachebook_basic', 'flags=wait2:' + model.isWaiting(2) + '|down2:' + model.isDownloading(2) +
    '|pausedCount:' + model.pausedCount() + '|pausedIndices:' + setBrief(model.pausedIndices()));
  model.addDownload(5);
  rec('s11_cachebook_basic', 'addSingle=' + countsBrief(model));
  model.addRequest(new CacheDownloadRequest(book.bookUrl, new ChapterSelectionSingle(7), CacheDownloadSource.Manual));
  rec('s11_cachebook_basic', 'addManual=' + countsBrief(model) + '|explicit=' +
    host.explicitEvents.join(',') + '|waiting7=' + model.isWaiting(7) +
    '|diag=' + diagBrief(model.diagnostics()));
  rec('s11_cachebook_basic', 'remove2=' + model.removeDownload(2) + '|' + bookStateBrief(host, book.bookUrl));
  rec('s11_cachebook_basic', 'remove99=' + model.removeDownload(99));
  model.stop();
  rec('s11_cachebook_basic', 'stop=' + diagBrief(model.diagnostics()) + '|run=' + model.isRun() +
    '|stop=' + model.isStop() + '|queued=' + model.hasQueuedDownloads() +
    '|state=' + bookStateBrief(host, book.bookUrl) + '|removed=' + host.removedEvents.join(','));
  rec('s11_cachebook_basic', 'noops=pause:' + model.pause() + '|resume:' + model.resume() +
    '|pauseDl0:' + model.pauseDownload(0) + '|resumeDl0:' + model.resumeDownload(0) +
    '|remove0:' + model.removeDownload(0));
  rec('s11_cachebook_basic', 'events=queue:' + host.queueEvents.length + '|lastDownloading=' +
    (host.downloadingEvents.length > 0 ? host.downloadingEvents[host.downloadingEvents.length - 1] : 'none') +
    '|errors=' + host.errorEvents.join(';'));
}

// ---------- s12 CacheBookModel 下载成功 ----------
resetAll();
{
  const host = new TestHost();
  const book = mkBook('book://b1', 'Book1');
  const platform = new TestPlatform();
  const model = newModel(host, book, platform);
  mkChapter(book.bookUrl, 0, 'T0');
  mkChapter(book.bookUrl, 1, 'T1');
  FakeRepoState.enqueue(FakeRepoState.cacheContentPlans, 0, planSuccess('C0'));
  FakeRepoState.enqueue(FakeRepoState.cacheContentPlans, 1, planSuccess('C1'));
  FakeRepoState.calls.length = 0;
  model.addDownload(0, 1);
  await model.downloadNext(SCOPE, IO_CONTEXT);
  await settle();
  rec('s12_cachebook_success', 'after1=' + bookStateBrief(host, book.bookUrl) + '|counts=' + countsBrief(model) +
    '|diag=' + diagBrief(model.diagnostics()) + '|hostOk=' + host.successCalls.join(',') +
    '|cached=' + host.cachedChapters.join(',') + '|removed=' + host.removedEvents.join(','));
  await model.downloadNext(SCOPE, IO_CONTEXT);
  await settle();
  rec('s12_cachebook_success', 'after2=' + bookStateBrief(host, book.bookUrl) + '|counts=' + countsBrief(model) +
    '|diag=' + diagBrief(model.diagnostics()) + '|hostOk=' + host.successCalls.join(',') +
    '|cached=' + host.cachedChapters.join(',') + '|removed=' + host.removedEvents.join(','));
  rec('s12_cachebook_success', 'final=run:' + model.isRun() + '|stop:' + model.isStop() +
    '|state=' + stateSummary(host.stateStore.state) + '|calls=' + FakeRepoState.calls.join(','));
}

// ---------- s13 CacheBookModel 跳过路径 ----------
{
  resetAll();
  const host = new TestHost();
  const book = mkBook('book://b2', 'Book2');
  const platform = new TestPlatform();
  const model = newModel(host, book, platform);
  model.addDownload(0);
  await model.downloadNext(SCOPE, IO_CONTEXT);
  await settle();
  rec('s13_cachebook_skips', 'missing=' + diagBrief(model.diagnostics()) + '|' + bookStateBrief(host, book.bookUrl) +
    '|removed=' + host.removedEvents.join(',') + '|cached=' + host.cachedChapters.join(',') +
    '|ok=' + host.successCalls.length + '|calls=' + FakeRepoState.calls.join(','));

  resetAll();
  const hostV = new TestHost();
  const bookV = mkBook('book://b3', 'Book3');
  const platformV = new TestPlatform();
  const modelV = newModel(hostV, bookV, platformV);
  mkChapter(bookV.bookUrl, 0, 'V', true);
  modelV.addDownload(0);
  await modelV.downloadNext(SCOPE, IO_CONTEXT);
  await settle();
  rec('s13_cachebook_skips', 'volume=' + diagBrief(modelV.diagnostics()) + '|' + bookStateBrief(hostV, bookV.bookUrl) +
    '|cached=' + hostV.cachedChapters.join(',') + '|calls=' + FakeRepoState.calls.join(','));

  resetAll();
  const hostI = new TestHost();
  const bookI = mkBook('book://b4', 'Book4');
  const platformI = new TestPlatform();
  const modelI = newModel(hostI, bookI, platformI);
  mkChapter(bookI.bookUrl, 0, 'I0');
  FakeRepoState.hasImage.add(FakeRepoState.key(bookI.bookUrl, 0));
  modelI.addDownload(0);
  await modelI.downloadNext(SCOPE, IO_CONTEXT);
  await settle();
  rec('s13_cachebook_skips', 'hasImage=' + bookStateBrief(hostI, bookI.bookUrl) +
    '|removed=' + hostI.removedEvents.join(',') + '|calls=' + FakeRepoState.calls.join(','));

  resetAll();
  const hostC = new TestHost();
  const bookC = mkBook('book://b5', 'Book5');
  const platformC = new TestPlatform();
  const modelC = newModel(hostC, bookC, platformC);
  mkChapter(bookC.bookUrl, 0, 'C0');
  FakeRepoState.hasContent.add(FakeRepoState.key(bookC.bookUrl, 0));
  platformC.contents.set(FakeRepoState.key(bookC.bookUrl, 0), '<img src=1><img src=2>');
  FakeRepoState.enqueue(FakeRepoState.imageTaskPlans, 0, planSuccess(undefined));
  modelC.addDownload(0);
  await modelC.downloadNext(SCOPE, IO_CONTEXT);
  await settle();
  rec('s13_cachebook_skips', 'hasContent=' + bookStateBrief(hostC, bookC.bookUrl) +
    '|ok=' + hostC.successCalls.join(',') + '|cached=' + hostC.cachedChapters.join(',') +
    '|removed=' + hostC.removedEvents.join(',') + '|calls=' + FakeRepoState.calls.join(','));
}

// ---------- s14 CacheBookModel 失败重试 / 并发异常 ----------
{
  resetAll();
  const host = new TestHost();
  const book = mkBook('book://b6', 'Book6');
  const platform = new TestPlatform();
  const model = newModel(host, book, platform);
  mkChapter(book.bookUrl, 0, 'T0');
  for (let i = 1; i <= 3; i++) {
    FakeRepoState.enqueue(FakeRepoState.cacheContentPlans, 0, planFailure(new Error('boom')));
  }
  model.addDownload(0);
  await model.downloadNext(SCOPE, IO_CONTEXT);
  await sleep(1100);
  await settle();
  rec('s14_cachebook_retry', 'after1=' + bookStateBrief(host, book.bookUrl) +
    '|diag=' + diagBrief(model.diagnostics()) + '|counts=' + countsBrief(model) +
    '|calls=' + FakeRepoState.calls.length);
  await model.downloadNext(SCOPE, IO_CONTEXT);
  await sleep(2100);
  await settle();
  rec('s14_cachebook_retry', 'after2=' + bookStateBrief(host, book.bookUrl) +
    '|diag=' + diagBrief(model.diagnostics()) + '|counts=' + countsBrief(model) +
    '|calls=' + FakeRepoState.calls.length);
  await model.downloadNext(SCOPE, IO_CONTEXT);
  await settle();
  rec('s14_cachebook_retry', 'after3=' + bookStateBrief(host, book.bookUrl) +
    '|diag=' + diagBrief(model.diagnostics()) + '|counts=' + countsBrief(model) +
    '|calls=' + FakeRepoState.calls.length);
  rec('s14_cachebook_retry', 'logs=' + Logger.logs.join(';'));
  rec('s14_cachebook_retry', 'removed=' + host.removedEvents.join(','));

  resetAll();
  const hostC = new TestHost();
  const bookC = mkBook('book://b7', 'Book7');
  const platformC = new TestPlatform();
  const modelC = newModel(hostC, bookC, platformC);
  mkChapter(bookC.bookUrl, 0, 'T0');
  const concErr = new EXC.ConcurrentException('conc', 5);
  FakeRepoState.enqueue(FakeRepoState.cacheContentPlans, 0, planFailure(concErr));
  modelC.addDownload(0);
  await modelC.downloadNext(SCOPE, IO_CONTEXT);
  await settle();
  rec('s14_cachebook_retry', 'concurrent=' + bookStateBrief(hostC, bookC.bookUrl) +
    '|diag=' + diagBrief(modelC.diagnostics()) + '|calls=' + FakeRepoState.calls.length +
    '|logs=' + Logger.logs.length);
}

// ---------- s15 CacheBookModel 整书暂停/恢复 + 单章暂停 ----------
resetAll();
{
  const host = new TestHost();
  const book = mkBook('book://b8', 'Book8');
  const platform = new TestPlatform();
  const model = newModel(host, book, platform);
  mkChapter(book.bookUrl, 0, 'T0');
  mkChapter(book.bookUrl, 1, 'T1');
  mkChapter(book.bookUrl, 2, 'T2');
  FakeRepoState.enqueue(FakeRepoState.cacheContentPlans, 0, planPending());
  model.addDownload(0, 2);
  await model.downloadNext(SCOPE, IO_CONTEXT);
  await settle();
  rec('s15_cachebook_pause', 'running=' + diagBrief(model.diagnostics()) + '|counts=' + countsBrief(model) +
    '|state=' + bookStateBrief(host, book.bookUrl));
  rec('s15_cachebook_pause', 'pause=' + model.pause());
  await settle();
  rec('s15_cachebook_pause', 'paused=' + 'paused:' + model.isPaused() +
    '|pausedIdx:' + setBrief(model.pausedIndices()) +
    '|pausedCh1:' + model.isPausedChapter(1) + '|pausedCount:' + model.pausedCount() +
    '|counts:' + countsBrief(model) + '|state:' + bookStateBrief(host, book.bookUrl) +
    '|diag:' + diagBrief(model.diagnostics()) + '|queued:' + model.hasQueuedDownloads() +
    '|runnable:' + model.hasRunnableDownloads() + '|launchable:' + model.hasLaunchableChapters());
  rec('s15_cachebook_pause', 'resume=' + model.resume());
  rec('s15_cachebook_pause', 'resumed=' + 'paused:' + model.isPaused() +
    '|pausedIdx:' + setBrief(model.pausedIndices()) +
    '|counts:' + countsBrief(model) + '|state:' + bookStateBrief(host, book.bookUrl) +
    '|launchable:' + model.hasLaunchableChapters());
  rec('s15_cachebook_pause', 'pauseDl1=' + model.pauseDownload(1));
  rec('s15_cachebook_pause', 'paused1=' + 'pausedIdx:' + setBrief(model.pausedIndices()) +
    '|pausedCh1:' + model.isPausedChapter(1) + '|pausedCount:' + model.pausedCount() +
    '|counts:' + countsBrief(model) + '|state:' + bookStateBrief(host, book.bookUrl));
  rec('s15_cachebook_pause', 'pauseDl9=' + model.pauseDownload(9));
  rec('s15_cachebook_pause', 'resumeDl1=' + model.resumeDownload(1));
  rec('s15_cachebook_pause', 'resumed1=' + 'pausedIdx:' + setBrief(model.pausedIndices()) +
    '|pausedCh1:' + model.isPausedChapter(1) + '|pausedCount:' + model.pausedCount() +
    '|counts:' + countsBrief(model) + '|state:' + bookStateBrief(host, book.bookUrl));
  rec('s15_cachebook_pause', 'resumeDl1Again=' + model.resumeDownload(1));
  rec('s15_cachebook_pause', 'pauseDl2=' + model.pauseDownload(2));
  rec('s15_cachebook_pause', 'removePaused2=' + model.removeDownload(2) + '|' + countsBrief(model) +
    '|' + bookStateBrief(host, book.bookUrl) + '|' + diagBrief(model.diagnostics()));
  model.stop();
  rec('s15_cachebook_pause', 'stopped=' + 'stop:' + model.isStop() + '|paused:' + model.isPaused() +
    '|counts:' + countsBrief(model) + '|state:' + bookStateBrief(host, book.bookUrl) +
    '|diag:' + diagBrief(model.diagnostics()));
}

// ---------- s16 CacheBookModel 阅读器下载 / downloadAwait ----------
{
  resetAll();
  const host = new TestHost();
  const book = mkBook('book://b9', 'Book9');
  const platform = new TestPlatform();
  const model = newModel(host, book, platform);
  const ch = mkChapter(book.bookUrl, 0, 'T0');
  platform.currentBookUrl = book.bookUrl;
  FakeRepoState.hasImage.add(FakeRepoState.key(book.bookUrl, 0));
  FakeRepoState.enqueue(FakeRepoState.downloadTaskPlans, 0, planSuccess('CONTENT9'));
  const started = model.download(SCOPE, ch, { permits: 2 }, true, true);
  await settle();
  rec('s16_cachebook_reader', 'dlStart=' + started + '|finish=' + platform.finishCalls.join(';') +
    '|downloaded=' + Array.from(platform.downloaded).join(',') +
    '|failed=' + (platform.failMap.get(0) ?? 0) +
    '|state=' + bookStateBrief(host, book.bookUrl) + '|hostOk=' + host.successCalls.join(',') +
    '|cached=' + host.cachedChapters.join(',') + '|diag=' + diagBrief(model.diagnostics()) +
    '|calls=' + FakeRepoState.calls.join(','));

  resetAll();
  const hostA = new TestHost();
  const bookA = mkBook('book://b10', 'Book10');
  const platformA = new TestPlatform();
  const modelA = newModel(hostA, bookA, platformA);
  const chA = mkChapter(bookA.bookUrl, 0, 'T0');
  FakeRepoState.hasImage.add(FakeRepoState.key(bookA.bookUrl, 0));
  FakeRepoState.enqueue(FakeRepoState.downloadAwaitPlans, 0, planSuccess('AWAIT10'));
  const retA = await modelA.downloadAwait(chA);
  rec('s16_cachebook_reader', 'awaitOk=' + esc(retA) + '|state=' + bookStateBrief(hostA, bookA.bookUrl) +
    '|downloaded=' + Array.from(platformA.downloaded).join(',') + '|hostOk=' + hostA.successCalls.join(',') +
    '|diag=' + diagBrief(modelA.diagnostics()) + '|calls=' + FakeRepoState.calls.join(','));

  resetAll();
  const hostE = new TestHost();
  const bookE = mkBook('book://b11', 'Book11');
  const platformE = new TestPlatform();
  const modelE = newModel(hostE, bookE, platformE);
  const chE = mkChapter(bookE.bookUrl, 0, 'T0');
  FakeRepoState.hasImage.add(FakeRepoState.key(bookE.bookUrl, 0));
  FakeRepoState.enqueue(FakeRepoState.downloadAwaitPlans, 0, planFailure(new Error('awfail')));
  const retE = await modelE.downloadAwait(chE);
  rec('s16_cachebook_reader', 'awaitErr=' + esc(retE) + '|state=' + bookStateBrief(hostE, bookE.bookUrl) +
    '|failedMap=' + (platformE.failMap.get(0) ?? 0) + '|hostOk=' + hostE.successCalls.length +
    '|calls=' + FakeRepoState.calls.join(','));

  resetAll();
  const hostX = new TestHost();
  const bookX = mkBook('book://b12', 'Book12');
  const platformX = new TestPlatform();
  const modelX = newModel(hostX, bookX, platformX);
  const chX = mkChapter(bookX.bookUrl, 0, 'T0');
  FakeRepoState.hasImage.add(FakeRepoState.key(bookX.bookUrl, 0));
  const cancelErr = new Error('cancel');
  cancelErr.name = 'CancellationException';
  FakeRepoState.enqueue(FakeRepoState.downloadAwaitPlans, 0, planFailure(cancelErr));
  const retX = await modelX.downloadAwait(chX);
  rec('s16_cachebook_reader', 'awaitCancel=' + esc(retX) + '|state=' + bookStateBrief(hostX, bookX.bookUrl) +
    '|failedMap=' + (platformX.failMap.get(0) ?? 0) + '|hostOk=' + hostX.successCalls.length +
    '|calls=' + FakeRepoState.calls.join(','));

  resetAll();
  const hostF = new TestHost();
  const bookF = mkBook('book://b13', 'Book13');
  const platformF = new TestPlatform();
  const modelF = newModel(hostF, bookF, platformF);
  const chF = mkChapter(bookF.bookUrl, 0, 'T0');
  platformF.currentBookUrl = bookF.bookUrl;
  FakeRepoState.hasImage.add(FakeRepoState.key(bookF.bookUrl, 0));
  FakeRepoState.enqueue(FakeRepoState.downloadTaskPlans, 0, planFailure(new Error('netfail')));
  const startedF = modelF.download(SCOPE, chF, null, false, true);
  await settle();
  rec('s16_cachebook_reader', 'dlErr=' + startedF + '|finish=' + platformF.finishCalls.join(';') +
    '|failedMap=' + (platformF.failMap.get(0) ?? 0) +
    '|state=' + bookStateBrief(hostF, bookF.bookUrl) + '|hostOk=' + hostF.successCalls.length +
    '|diag=' + diagBrief(modelF.diagnostics()) + '|calls=' + FakeRepoState.calls.join(','));
}

// ---------- s17 CacheBookModel pending read request ----------
resetAll();
{
  const host = new TestHost();
  const book = mkBook('book://b14', 'Book14');
  const platform = new TestPlatform();
  const model = newModel(host, book, platform);
  const ch = mkChapter(book.bookUrl, 0, 'T0');
  platform.currentBookUrl = book.bookUrl;
  FakeRepoState.hasImage.add(FakeRepoState.key(book.bookUrl, 0));
  FakeRepoState.enqueue(FakeRepoState.downloadTaskPlans, 0, planPending());
  const first = model.download(SCOPE, ch, null, true, false);
  await settle();
  const second = model.download(SCOPE, ch, null, false, true);
  rec('s17_reader_pending', 'first=' + first + '|second=' + second + '|callsAfterSecond=' +
    FakeRepoState.calls.join(','));
  FakeRepoState.pendingDownloadTasks.get(0)!.complete('RES');
  await settle();
  rec('s17_reader_pending', 'finish=' + platform.finishCalls.join(';') +
    '|state=' + bookStateBrief(host, book.bookUrl) +
    '|downloaded=' + Array.from(platform.downloaded).join(',') +
    '|hostOk=' + host.successCalls.join(',') + '|diag=' + diagBrief(model.diagnostics()) +
    '|calls=' + FakeRepoState.calls.join(','));
}

// ---------- s18 mergePendingReadRequest ----------
{
  const a = mergePendingReadRequest(null, true, true);
  rec('s18_merge_pending', 'a=' + a.resetPageOffset + '|' + a.preserveReadAloudPosition);
  const b = mergePendingReadRequest(new (CACHE.PendingReadRequest)(true, false), false, false);
  rec('s18_merge_pending', 'b=' + b.resetPageOffset + '|' + b.preserveReadAloudPosition);
  const c = mergePendingReadRequest(new (CACHE.PendingReadRequest)(false, true), true, true);
  rec('s18_merge_pending', 'c=' + c.resetPageOffset + '|' + c.preserveReadAloudPosition);
  const d = mergePendingReadRequest(new (CACHE.PendingReadRequest)(true, true), false, false);
  rec('s18_merge_pending', 'd=' + d.resetPageOffset + '|' + d.preserveReadAloudPosition);
  const e = mergePendingReadRequest(new (CACHE.PendingReadRequest)(false, true), false, true);
  rec('s18_merge_pending', 'e=' + e.resetPageOffset + '|' + e.preserveReadAloudPosition);
}

const target = join(CASE_DIR, '../../out/case/model-remote-m5/actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios) + '\n');
process.stdout.write(JSON.stringify(scenarios) + '\n');
// 产品 CacheBookTask.timeout 的 120000ms 定时器在 Node 重放中不会自动清（平台无 unref 概念）：
// 场景输出完毕后显式退出，避免进程被未触发的 timeout 挂住；不影响场景断言。
process.exit(0);
