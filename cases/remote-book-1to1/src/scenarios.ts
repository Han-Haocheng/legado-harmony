// cases/remote-book-1to1/src/scenarios.ts —— #795 远程书 1:1 依赖补齐：产品真身重放（js-ts）。
// 读 prepare.mjs 产出的 .tmp/tree 语料（15 个产品 .ets 真身复制），产出
// out/case/remote-book-1to1/actual.json（apk2hap golden 格式 [{scenario,pages:[{text}]}]）。
// 期望值来自上游源码（RemoteBookRepository.kt / Server.kt / BookExtensions.kt / AnalyzeUrl.kt /
// AppWebDav.kt :124-163），在行内硬断言（checkRow），不是从 actual 反推。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const imp = (rel: string) => import(pathToFileURL(join(TREE, rel)).href);
const STUB: any = await imp('__replay__/stubs.ts');
const SERVER: any = await imp('entry/src/main/ets/data/entities/Server.ts');
const REPO: any = await imp('entry/src/main/ets/data/repository/RemoteBookRepository.ts');
const APPW: any = await imp('entry/src/main/ets/help/AppWebDav.ts');
const AU: any = await imp('entry/src/main/ets/model/analyzeRule/AnalyzeUrl.ts');
const BE: any = await imp('entry/src/main/ets/help/book/BookExtensions.ts');
const RWD: any = await imp('entry/src/main/ets/model/remote/RemoteBookWebDav.ts');

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];
function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) if (item.scenario === name) box = item;
  if (box === undefined) { box = { scenario: name, pages: [] }; scenarios.push(box); }
  box.pages.push({ text: text });
}
function row(scenario: string, label: string, actual: unknown, expected: unknown): void {
  const a = JSON.stringify(actual);
  const e = JSON.stringify(expected);
  if (a !== e) throw new Error('期望不符 [' + scenario + '] ' + label + ': actual=' + a + ' expected=' + e);
  rec(scenario, String(actual));
}
async function errOf(fn: () => Promise<unknown>): Promise<string> {
  try { await fn(); return 'NO_ERROR'; } catch (e: any) { return String(e && e.message ? e.message : e); }
}

// ---------- 公共替身：ServerDao / AppWebDav / 导入落库 / 落库保存 ----------
const serverRows = new Map<number, any>();
const daoLog: string[] = [];
const fakeDao: any = {
  async observeAll(): Promise<any[]> { return Array.from(serverRows.values()); },
  async get(id: number): Promise<any> { daoLog.push(String(id)); return serverRows.get(id) ?? null; },
  async insert(server: any): Promise<void> { serverRows.set(server.id, server); },
  async update(server: any): Promise<void> { serverRows.set(server.id, server); },
  async delete(server: any): Promise<void> { serverRows.delete(server.id); },
  async deleteById(id: number): Promise<void> { serverRows.delete(id); },
  async deleteDefault(): Promise<void> {},
};
const appWebDav: any = { defaultBookWebDav: null };
let remoteServerId: number | null = null;
let importCalls: string[] = [];
let importBooks: any[] = [];
const saveCalls: any[] = [];
const repo: any = new REPO.RemoteBookRepository({
  serverDao: fakeDao,
  appWebDav: appWebDav,
  remoteServerId: (): number | null => remoteServerId,
  importFiles: async (uri: string): Promise<any[]> => { importCalls.push(uri); return importBooks; },
  saveBook: async (book: any): Promise<void> => { saveCalls.push(book); },
});
function mkServer(id: number, type: string, config: string | null): any {
  const s = new SERVER.Server();
  s.id = id; s.name = 'S' + id; s.type = type; s.config = config;
  return s;
}
function cfgText(c: any): string {
  return c === null ? 'null' : c.url + '|' + c.username + '|' + c.password;
}
function mkBook(origin: string, type: number = 0): any {
  const b = new STUB.Book('file:///old', origin);
  b.type = type;
  b.lastCheckTime = 0;
  return b;
}
function wdText(w: any): string {
  if (w === null) return 'null';
  if (w.tag !== undefined) return 'default:' + w.tag;
  return w.rootBookUrl + '|' + w.authorization.username + '|' + w.authorization.password + '|' + String(w.serverID);
}

// ============ s01 Server.getWebDavConfig（Server.kt:46-55） ============
{
  const S = 's01_server_getWebDavConfig';
  row(S, 'webdav.full', cfgText(mkServer(1, 'WEBDAV', '{"url":"https://dav.example.com/books/","username":"alice","password":"pw"}').getWebDavConfig()), 'https://dav.example.com/books/|alice|pw');
  row(S, 'webdav.nullConfig', cfgText(mkServer(1, 'WEBDAV', null).getWebDavConfig()), 'null');
  row(S, 'webdav.badJson', cfgText(mkServer(1, 'WEBDAV', '{bad').getWebDavConfig()), 'null');
  row(S, 'webdav.otherType', cfgText(mkServer(1, 'OTHER', '{"url":"u","username":"a","password":"p"}').getWebDavConfig()), 'null');
  row(S, 'webdav.emptyObject', cfgText(mkServer(1, 'WEBDAV', '{}').getWebDavConfig()), '||');
  row(S, 'webdav.missingFields', cfgText(mkServer(1, 'WEBDAV', '{"url":"u"}').getWebDavConfig()), 'u||');
  row(S, 'webdav.jsonArray', cfgText(mkServer(1, 'WEBDAV', '[]').getWebDavConfig()), 'null');
  row(S, 'webdav.jsonNull', cfgText(mkServer(1, 'WEBDAV', 'null').getWebDavConfig()), 'null');
}

// ============ s02 BookExtensions.getRemoteUrl（BookExtensions.kt:295-300） ============
{
  const S = 's02_book_getRemoteUrl';
  row(S, 'remote.webdav', BE.getRemoteUrl(mkBook('webDav::https://dav.example.com/a.epub')), 'https://dav.example.com/a.epub');
  row(S, 'remote.local', BE.getRemoteUrl(mkBook('loc_book')), null);
  row(S, 'remote.prefixOnly', BE.getRemoteUrl(mkBook('webDav::')), '');
  row(S, 'remote.http', BE.getRemoteUrl(mkBook('https://source.example.com')), null);
  row(S, 'remote.notPrefix', BE.getRemoteUrl(mkBook('xwebDav::u')), null);
}

// ============ s03 AnalyzeUrl.serverID（AnalyzeUrl.kt:141/279/918/1037-1043） ============
{
  const S = 's03_analyzeurl_serverID';
  row(S, 'serverID.string', AU.AnalyzeUrl.create('https://example.com/a,{"serverID":"42"}').serverID, 42);
  row(S, 'serverID.number', AU.AnalyzeUrl.create('https://example.com/a,{"serverID":7}').serverID, 7);
  row(S, 'serverID.trimmed', AU.AnalyzeUrl.create('https://example.com/a,{"serverID":" 9 "}').serverID, 9);
  row(S, 'serverID.blank', AU.AnalyzeUrl.create('https://example.com/a,{"serverID":""}').serverID, null);
  row(S, 'serverID.absent', AU.AnalyzeUrl.create('https://example.com/a').serverID, null);
  row(S, 'serverID.nonNumeric', AU.AnalyzeUrl.create('https://example.com/a,{"serverID":"abc"}').serverID, null);
  row(S, 'serverID.negative', AU.AnalyzeUrl.create('https://example.com/a,{"serverID":-3}').serverID, -3);
  const post = AU.AnalyzeUrl.create('https://example.com/a,{"method":"POST","serverID":12}');
  row(S, 'serverID.withPost', post.serverID + '|' + post.url + '|' + post.urlNoQuery, '12|https://example.com/a|https://example.com/a');
  const get = AU.AnalyzeUrl.create('https://example.com/a?x=1,{"method":"GET","serverID":5}');
  row(S, 'serverID.withGetQuery', get.serverID + '|' + get.url + '|' + get.urlNoQuery, '5|https://example.com/a?x=1|https://example.com/a');
}

// ============ s04 AppWebDav.upConfig / defaultBookWebDav（AppWebDav.kt:124-163） ============
{
  const S = 's04_appwebdav_upConfig';
  const settings = new STUB.BackupSettings();
  const gateway: any = { currentSettings: settings };
  const app = APPW.AppWebDav.of(gateway);
  const root = 'https://dav.example.com/dav/sub/';
  row(S, 'initial', app.configState.kind + '|' + app.isOk + '|' + String(app.defaultBookWebDav === null), 'Idle|false|true');
  STUB.WebDavStubState.reset();
  await app.upConfig();
  row(S, 'unconfigured.state', app.configState.kind + '|' + app.isOk + '|' + String(app.defaultBookWebDav === null) + '|' + app.isConfigured + '|' + STUB.WebDavStubState.calls.length, 'Unconfigured|false|true|false|0');
  settings.webDavUrl = 'https://dav.example.com/dav';
  settings.webDavAccount = 'alice';
  settings.webDavPassword = 'pw';
  settings.webDavDir = 'sub';
  STUB.WebDavStubState.reset();
  await app.upConfig();
  row(S, 'ready.calls', STUB.WebDavStubState.calls.join(','), [
    'check:' + root,
    'makeAsDir:' + root,
    'makeAsDir:' + root + 'bookProgress/',
    'makeAsDir:' + root + 'books/',
    'makeAsDir:' + root + 'background/',
    'makeAsDir:' + root + 'books/',
  ].join(','));
  row(S, 'ready.state', app.configState.kind + '|' + app.isOk + '|' + String(app.defaultBookWebDav !== null) + '|' + app.isConfigured, 'Ready|true|true|true');
  row(S, 'ready.default', app.defaultBookWebDav.rootBookUrl + '|' + app.defaultBookWebDav.authorization.username + '|' + app.defaultBookWebDav.authorization.password + '|' + String(app.defaultBookWebDav.serverID), root + 'books/|alice|pw|null');
  const before = STUB.WebDavStubState.calls.length;
  const prev = app.defaultBookWebDav;
  await app.upConfig();
  row(S, 'unchanged', (STUB.WebDavStubState.calls.length - before) + '|' + String(app.defaultBookWebDav === prev) + '|' + app.configState.kind, '0|true|Ready');
  settings.webDavPassword = 'bad';
  STUB.WebDavStubState.reset();
  STUB.WebDavStubState.checkResult = false;
  await app.upConfig();
  row(S, 'failedCheck.state', app.configState.kind + '|' + String(app.configState.message) + '|' + app.isOk + '|' + String(app.defaultBookWebDav === null), 'Failed|WebDAV 授权校验失败（401）：账号或密码错误|false|true');
  row(S, 'failedCheck.calls', STUB.WebDavStubState.calls.join(','), 'check:' + root);
  STUB.WebDavStubState.calls = [];
  await app.upConfig();
  row(S, 'failedRetryCalls', STUB.WebDavStubState.calls.join(','), 'check:' + root);
  settings.webDavPassword = 'pw2';
  STUB.WebDavStubState.reset();
  STUB.WebDavStubState.checkResult = true;
  STUB.WebDavStubState.failMakeAsDirOn = 'books';
  await app.upConfig();
  row(S, 'failedMkcol.state', app.configState.kind + '|' + app.isOk + '|' + String(app.defaultBookWebDav === null), 'Failed|false|true');
  row(S, 'failedMkcol.calls', STUB.WebDavStubState.calls.join(','), ['check:' + root, 'makeAsDir:' + root, 'makeAsDir:' + root + 'bookProgress/', 'makeAsDir:' + root + 'books/'].join(','));
  settings.webDavAccount = '';
  STUB.WebDavStubState.reset();
  await app.upConfig();
  row(S, 'cleared', app.configState.kind + '|' + app.isOk + '|' + String(app.defaultBookWebDav === null) + '|' + STUB.WebDavStubState.calls.length, 'Unconfigured|false|true|0');
}

// ============ s05 RemoteBookRepository.getWebDav / createWebDav / getDefaultBookWebDav ============
{
  const S = 's05_repository_webdav_chain';
  serverRows.set(42, mkServer(42, 'WEBDAV', '{"url":"https://srv42.example.com/books/","username":"u42","password":"p42"}'));
  serverRows.set(7, mkServer(7, 'WEBDAV', '{"url":"https://srv7.example.com/books/","username":"u7","password":"p7"}'));
  serverRows.set(99, mkServer(99, 'WEBDAV', 'not-json'));
  serverRows.set(98, mkServer(98, 'OTHER', '{"url":"https://srv98.example.com/books/","username":"u98","password":"p98"}'));
  appWebDav.defaultBookWebDav = { tag: 'def' };
  remoteServerId = null;
  STUB.WebDavStubState.reset();
  daoLog.length = 0;
  const r1 = await repo.getWebDav(mkBook('webDav::https://x/a.epub,{"serverID":42}'));
  row(S, 'getWebDav.byRemoteServer', wdText(r1), 'https://srv42.example.com/books/|u42|p42|42');
  row(S, 'getWebDav.byRemoteServer.side', daoLog.join(',') + '|' + STUB.WebDavStubState.calls.join(','), '42|makeAsDir:https://srv42.example.com/books/');
  remoteServerId = 7;
  daoLog.length = 0;
  const r2 = await repo.getWebDav(mkBook('webDav::https://x/a.epub,{"serverID":999}'));
  row(S, 'getWebDav.fallbackCurrent', wdText(r2) + '|' + daoLog.join(','), 'https://srv7.example.com/books/|u7|p7|7|999,7');
  remoteServerId = null;
  const r3 = await repo.getWebDav(mkBook('webDav::https://x/a.epub,{"serverID":999}'));
  row(S, 'getWebDav.fallbackDefault', wdText(r3), 'default:def');
  remoteServerId = 7;
  const r4 = await repo.getWebDav(mkBook('loc_book'));
  row(S, 'getWebDav.noRemoteUrl', wdText(r4), 'https://srv7.example.com/books/|u7|p7|7');
  const r5 = await repo.getWebDav(mkBook('webDav::https://x/a.epub,{"serverID":-1}'));
  row(S, 'getWebDav.defaultIdSkipsFirst', wdText(r5), 'https://srv7.example.com/books/|u7|p7|7');
  remoteServerId = null;
  const r6 = await repo.getWebDav(mkBook('webDav::https://x/a.epub,{"serverID":99}'));
  row(S, 'getWebDav.invalidConfig', wdText(r6), 'default:def');
  const r7 = await repo.getWebDav(mkBook('webDav::https://x/a.epub,{"serverID":98}'));
  row(S, 'getWebDav.nonWebdavType', wdText(r7), 'default:def');
  row(S, 'createWebDav.hit', wdText(await repo.createWebDav(42)), 'https://srv42.example.com/books/|u42|p42|42');
  row(S, 'createWebDav.missing', wdText(await repo.createWebDav(12345)), 'null');
  row(S, 'createWebDav.invalidConfig', wdText(await repo.createWebDav(99)), 'null');
  row(S, 'getDefaultBookWebDav.nonNull', wdText(repo.getDefaultBookWebDav()), 'default:def');
  appWebDav.defaultBookWebDav = null;
  row(S, 'getDefaultBookWebDav.null', wdText(repo.getDefaultBookWebDav()), 'null');
  appWebDav.defaultBookWebDav = { tag: 'def' };
}

// ============ s06 RemoteBookRepository.loadBooks / downloadBook / importRemoteBookToShelf ============
{
  const S = 's06_repository_import_chain';
  const wdLog: string[] = [];
  const fakeWd: any = {
    rootBookUrl: 'https://dav.example.com/books/',
    serverID: 42,
    async getRemoteBookList(path: string): Promise<any[]> { wdLog.push('list:' + path); return ['rb-1', 'rb-2']; },
    async downloadRemoteBook(rb: any): Promise<string> { wdLog.push('dl:' + rb.path); return 'file:///saved/' + rb.filename; },
  };
  const rb: any = { filename: 'a.epub', path: 'https://dav.example.com/books/a.epub' };
  const listRoot = await repo.loadBooks(fakeWd, null);
  row(S, 'loadBooks.nullPath', listRoot.join(',') + '|' + wdLog[wdLog.length - 1], 'rb-1,rb-2|list:https://dav.example.com/books/');
  const listSub = await repo.loadBooks(fakeWd, 'https://dav.example.com/books/sub');
  row(S, 'loadBooks.givenPath', listSub.join(',') + '|' + wdLog[wdLog.length - 1], 'rb-1,rb-2|list:https://dav.example.com/books/sub');
  const dl = await repo.downloadBook(fakeWd, rb);
  row(S, 'downloadBook.result', dl + '|' + wdLog[wdLog.length - 1], 'file:///saved/a.epub|dl:https://dav.example.com/books/a.epub');
  const bookA: any = new STUB.Book('file:///saved/a.epub', 'loc_book');
  importCalls = []; importBooks = [bookA]; saveCalls.length = 0;
  const imported = await repo.importRemoteBookToShelf(fakeWd, rb);
  row(S, 'import.origin', imported.origin, 'webDav::https://dav.example.com/books/a.epub,{\n  "serverID": 42\n}');
  row(S, 'import.side', String(imported === bookA) + '|' + importCalls.join(',') + '|' + saveCalls.length + '|' + String(saveCalls[0] === bookA), 'true|file:///saved/a.epub|1|true');
  const fakeWdNull: any = Object.assign({}, fakeWd, { serverID: null });
  const bookB: any = new STUB.Book('file:///saved/a.epub', 'loc_book');
  importCalls = []; importBooks = [bookB]; saveCalls.length = 0;
  const importedB = await repo.importRemoteBookToShelf(fakeWdNull, rb);
  row(S, 'import.serverIdNull', importedB.origin + '|' + saveCalls.length, 'webDav::https://dav.example.com/books/a.epub|1');
  importCalls = []; importBooks = []; saveCalls.length = 0;
  const importedNone = await repo.importRemoteBookToShelf(fakeWd, rb);
  row(S, 'import.emptyBooks', importedNone + '|' + saveCalls.length + '|' + importCalls.join(','), 'null|0|file:///saved/a.epub');
}

// ============ s07 RemoteBookRepository.refreshLocalBook / syncBookFromRemote / uploadBook ============
{
  const S = 's07_repository_book_ops';
  const proto = RWD.RemoteBookWebDav.prototype;
  const ctl: any = { log: [] as string[], getRemoteBookResult: null, downloadUri: '', uploadCalled: false, uploadBook: null };
  proto.getRemoteBook = async function(path: string): Promise<any> { ctl.log.push('getRemoteBook:' + path); return ctl.getRemoteBookResult; };
  proto.downloadRemoteBook = async function(rb: any): Promise<string> { ctl.log.push('downloadRemoteBook:' + rb.filename); return ctl.downloadUri; };
  proto.upload = async function(book: any): Promise<void> { ctl.uploadCalled = true; ctl.uploadBook = book; ctl.log.push('upload:' + book.bookUrl); };
  remoteServerId = null;
  appWebDav.defaultBookWebDav = null;
  row(S, 'refresh.notLocal', await repo.refreshLocalBook(mkBook('https://src.example.com', 8)), false);
  row(S, 'refresh.localNoRemote', await repo.refreshLocalBook(mkBook('loc_book', 0)), false);
  const noWd = await errOf(() => repo.refreshLocalBook(mkBook('webDav::https://x/a.epub,{"serverID":999}', 0)));
  row(S, 'refresh.noWebDav', noWd, 'webDav没有配置');
  const remoteUrl = 'https://dav.example.com/books/a.epub,{"serverID":42}';
  const b1 = mkBook('webDav::' + remoteUrl, 0);
  ctl.getRemoteBookResult = null; ctl.log.length = 0;
  const refreshedMissing = await repo.refreshLocalBook(b1);
  row(S, 'refresh.remoteMissing', refreshedMissing + '|' + b1.origin + '|' + ctl.log.join(','), 'true|loc_book|getRemoteBook:' + remoteUrl);
  const b2 = mkBook('webDav::' + remoteUrl, 0); b2.lastCheckTime = 100; b2.bookUrl = 'file:///old';
  ctl.getRemoteBookResult = { filename: 'a.epub', path: 'https://dav.example.com/books/a.epub', lastModify: 200 };
  ctl.downloadUri = 'content://media/books/a.epub'; ctl.log.length = 0;
  const refreshedContent = await repo.refreshLocalBook(b2);
  row(S, 'refresh.contentScheme', refreshedContent + '|' + b2.bookUrl + '|' + b2.lastCheckTime + '|' + ctl.log.join(','), 'true|content://media/books/a.epub|200|getRemoteBook:' + remoteUrl + ',downloadRemoteBook:a.epub');
  const b3 = mkBook('webDav::' + remoteUrl, 0); b3.lastCheckTime = 100; b3.bookUrl = 'file:///old';
  ctl.downloadUri = 'file:///saved/a.epub'; ctl.log.length = 0;
  const refreshedFile = await repo.refreshLocalBook(b3);
  row(S, 'refresh.fileScheme', refreshedFile + '|' + b3.bookUrl + '|' + b3.lastCheckTime, 'true|/saved/a.epub|200');
  const b4 = mkBook('webDav::' + remoteUrl, 0); b4.lastCheckTime = 200; b4.bookUrl = 'file:///old';
  ctl.getRemoteBookResult = { filename: 'a.epub', path: 'https://dav.example.com/books/a.epub', lastModify: 200 }; ctl.log.length = 0;
  const refreshedStale = await repo.refreshLocalBook(b4);
  row(S, 'refresh.notModified', refreshedStale + '|' + b4.bookUrl + '|' + ctl.log.join(','), 'false|file:///old|getRemoteBook:' + remoteUrl);
  row(S, 'sync.notRemote', await errOf(() => repo.syncBookFromRemote(mkBook('loc_book', 0))), '不是远程书籍');
  row(S, 'sync.noWebDav', await errOf(() => repo.syncBookFromRemote(mkBook('webDav::https://x/a.epub,{"serverID":999}', 0))), 'webDav没有配置');
  ctl.getRemoteBookResult = null;
  row(S, 'sync.remoteMissing', await errOf(() => repo.syncBookFromRemote(mkBook('webDav::' + remoteUrl, 0))), '远程文件不存在');
  const srcBook = mkBook('webDav::' + remoteUrl, 0); srcBook.durChapterIndex = 3; srcBook.durChapterPos = 40; srcBook.order = 7; srcBook.group = 2;
  ctl.getRemoteBookResult = { filename: 'a.epub', path: 'https://dav.example.com/books/a.epub', lastModify: 300 };
  ctl.downloadUri = 'file:///saved/a.epub';
  const newBook: any = new STUB.Book('file:///new', 'loc_book');
  importCalls = []; importBooks = [newBook]; ctl.log.length = 0;
  const synced = await repo.syncBookFromRemote(srcBook);
  row(S, 'sync.success', String(synced === newBook) + '|' + synced.durChapterIndex + '|' + synced.durChapterPos + '|' + synced.order + '|' + synced.group + '|' + importCalls.join(',') + '|' + ctl.log.join(','), 'true|3|40|7|2|file:///saved/a.epub|getRemoteBook:' + remoteUrl + ',downloadRemoteBook:a.epub');
  importCalls = []; importBooks = [];
  row(S, 'sync.importEmpty', await errOf(() => repo.syncBookFromRemote(mkBook('webDav::' + remoteUrl, 0))), '导入失败');
  row(S, 'upload.noWebDav', await errOf(() => repo.uploadBook(mkBook('webDav::https://x/a.epub,{"serverID":999}', 0))), '未配置webDav');
  const upBook = mkBook('webDav::' + remoteUrl, 0); upBook.lastCheckTime = 0; upBook.bookUrl = 'file:///old';
  ctl.uploadCalled = false; ctl.uploadBook = null; ctl.log.length = 0;
  await repo.uploadBook(upBook);
  row(S, 'upload.success', ctl.uploadCalled + '|' + String(ctl.uploadBook === upBook) + '|' + String(upBook.lastCheckTime > 0) + '|' + ctl.log.join(','), 'true|true|true|upload:file:///old');
}

const target = join(CASE_DIR, '../../out/case/remote-book-1to1/actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios) + '\n');
process.stdout.write(JSON.stringify({ scenarios: scenarios.length, items: scenarios.reduce((n, s) => n + s.pages.length, 0) }) + '\n');
