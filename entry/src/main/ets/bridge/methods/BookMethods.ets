/*
 * methods/BookMethods.ets —— 书籍管理 / 导入 1 点（issue #571 批 1c，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §书籍管理 / 导入 / 详情编辑）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `remoteServer.list` | `limit?,cursor?` | `{items:[{id,name,type,config,sortNumber}],total,nextCursor}` | `AppModule.remoteBookRepository.flowServers()`（同 `ui/book/import/RemoteBookScreen.ets:67`） | `data/repository/RemoteBookRepository.kt:141-143`（flowServers → `serverDao.observeAll()`）+ `data/dao/ServerDao.kt:10-11`（observeAll，ORDER BY sortNumber）+ `data/entities/Server.kt:16-23` |
 *
 * 纯投影：只读 servers 台账，不写任何数据。行内 `config` 为 WebDAV 配置 JSON（含凭据），
 * 与 doc 的 `Server[]` 实体返回类型对齐；Flutter 侧不得直接显示/回显（同批 1b `cloudTts.list` 口径）。
 *
 * ===== 批 3c 写路径 2 点（issue #571 c 类；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | 上游依据（文件:行） | canonical |
 * |---|---|---|---|---|
 * | `remoteServer.save` | `server:object` | `Server` | `data/repository/RemoteBookRepository.kt:149-151`（saveServer → serverDao.insert，Room REPLACE）+ `data/dao/ServerDao.kt:19-20`（@Insert REPLACE）+ `ui/book/import/remote/RemoteBookViewModel.kt:519-527` + `ui/book/import/remote/RemoteBookScreen.kt:555-562`（Server(name = name) + config JSON，name/url 非空）；doc 依据 `RemoteBookScreen.ets:107-133` | `AppModule.remoteBookRepository.saveServer(server)` + `getServer(id)` 回读（`data/repository/RemoteBookRepository.ets:37-45` → `data/ServerDaoImpl.ets:34-48`）；字段：id 缺省取 now（同 Server 实体默认），name/type/config/sortNumber 缺省取实体默认、present 严格校验类型；name 去空白非空校验（原样落库，同上游 Screen），type 仅 WEBDAV；config 为 string|null（上游 Screen 已拼 JSON 串） |
 * | `remoteServer.delete` | `server:object` | `{removed}` | `data/repository/RemoteBookRepository.kt:153-155`（deleteServer → serverDao.delete）+ `data/dao/ServerDao.kt:25-26`（@Delete 按主键 id）+ `ui/book/import/remote/RemoteBookViewModel.kt:529-533` + `ServerConfigViewModel.kt:30-41`；doc 依据 `RemoteBookScreen.ets:127-149` | `AppModule.remoteBookRepository.getServer(id)` 判存在 → `deleteServer(server)`（`data/repository/RemoteBookRepository.ets:37-49`）；`server` 至少含 id，返回 `removed` 0/1（按删除前行是否存在） |
 *
 * 批 3c 口径：`server` 非 Map 由 handler 走 `BUS_BAD_REQUEST`；字段类型错/缺 name 走 `ARKTS_ERROR` err 信封（fail-closed，不静默补脏数据）。
 *
 * ===== 批 4b 文件导入/导出 2 点（issue #571；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | canonical / 上游依据（文件:行） |
 * |---|---|---|---|
 * | `book.importLocal` | `uris?:string[]`（既有 picker URI / 路径；省略或空 → ImportService 既有 picker 入口 `importLocalBooks`） | `Book[]`（9 字段行投影，同 `shelf.listBooks`） | `AppModule.importer.importGivenFiles(uris)` / `importLocalBooks()`（`service/ImportService.ets:114-134`；同 `ui/book/import/ImportBookScreen.ets:236-238`；doc 依据同处）；底层为 `service/localBook/import/**`（上游 `LocalBook.kt`，pin 2e2c63c） |
 * | `book.export` | `bookUrl:string, format:string(txt/epub), uri?:string`（缺省 → DocumentSave 保存框） | `object(cancelled,uri,fileName,format,bytes)` | `AppModule.bookExportService.planExport` + `assembleTxt/assembleEpub`（`service/bookexport/BookExportService.ets`；同 `ui/book/manage/BookshelfManageController.ets:1223-1268` 导出执行）+ 保存（`uri` 优先，缺省 `DocumentViewPicker.save`）。上游 `service/ExportBookService.kt` 导出编排 + `feature/bookexport/BookExportOptions.kt:25`（exportTypeFor）+ `help/book/BookExtensions.kt:635`（getExportFileName）；在线/图片书由 `planExport` fail-closed（`BookExportService.ets:55-62`） |
 *
 * 批 4b 口径：路径/URI 优先，不开 `file.*` 分片辅助点、不跨桥传字节；`book.importLocal` 复用 ImportService 唯一流水线（不复制解析/入库）；
 * `book.export` 仅本地 txt/epub，保存框取消返回 `cancelled:true`（不写文件），`bytes` 为实际写出字节数；本方法不改书行（不写 books 表）。
 */

import { fileIo, picker } from '@kit.CoreFileKit';
import { AppModule } from '../../di/AppModule';
import { Server } from '../../data/entities/Server';
import { Book } from '../../data/entities/Book';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { BookExportSettings } from '../../help/config/settings/BookExportSettings';
import { SettingsGateways } from '../../help/config/settings/SettingsGateways';
import { BookExportPlan, BookExportService } from '../../service/bookexport/BookExportService';
import { arktsCodeOf, asBusMap, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramInt, paramString, paramStringArray } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

function serverRow(server: Server): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('id', server.id);
  row.set('name', server.name);
  row.set('type', server.type);
  row.set('config', server.config);
  row.set('sortNumber', server.sortNumber);
  return row;
}

async function runRemoteServerList(params: BusMap): Promise<BusMap> {
  const servers: Server[] = await AppModule.remoteBookRepository.flowServers();
  const rows: Array<Object> = [];
  for (let i = 0; i < servers.length; i++) {
    rows.push(serverRow(servers[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

class RemoteServerListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runRemoteServerList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

// ===== 批 3c：远程服务器写路径 2 点（见文件头契约表）=====

function intFieldOf(entry: BusMap, key: string, fallback: number): number {
  if (!entry.has(key)) {
    return fallback;
  }
  const value: number | null = paramInt(entry, key);
  if (value === null) {
    throw new Error('字段 ' + key + ' 需要数字');
  }
  return value;
}

function optionalServerIdOf(entry: BusMap, fallback: number): number {
  if (!entry.has('id')) {
    return fallback;
  }
  const raw: Object | null | undefined = entry.get('id');
  if (raw === undefined || raw === null) {
    return fallback;
  }
  const value: number | null = paramInt(entry, 'id');
  if (value === null) {
    throw new Error('字段 server.id 需要数字');
  }
  return Math.trunc(value);
}

function requiredServerIdOf(entry: BusMap): number {
  if (!entry.has('id')) {
    throw new Error('remoteServer.delete 需要 server.id');
  }
  const raw: Object | null | undefined = entry.get('id');
  if (raw === undefined || raw === null) {
    throw new Error('remoteServer.delete 需要 server.id');
  }
  const value: number | null = paramInt(entry, 'id');
  if (value === null) {
    throw new Error('字段 server.id 需要数字');
  }
  return Math.trunc(value);
}

function serverTypeOf(entry: BusMap): string {
  if (!entry.has('type')) {
    return 'WEBDAV';
  }
  const raw: Object | null | undefined = entry.get('type');
  if (raw === undefined || raw === null) {
    return 'WEBDAV';
  }
  if (typeof raw !== 'string') {
    throw new Error('字段 server.type 需要字符串');
  }
  const type: string = raw as string;
  if (type !== 'WEBDAV') {
    throw new Error('server.type 仅支持 WEBDAV：' + type);
  }
  return type;
}

function serverConfigOf(entry: BusMap): string | null {
  if (!entry.has('config')) {
    return null;
  }
  const raw: Object | null | undefined = entry.get('config');
  if (raw === undefined || raw === null) {
    return null;
  }
  if (typeof raw !== 'string') {
    throw new Error('字段 server.config 需要字符串或 null');
  }
  return raw as string;
}

/** remoteServer.save（上游 RemoteBookRepository.kt:149-151 + RemoteBookScreen.kt:555-562；回读落库行） */
async function runRemoteServerSave(server: BusMap): Promise<BusMap> {
  const name: string | null = paramString(server, 'name');
  if (name === null) {
    throw new Error('remoteServer.save 需要 server.name');
  }
  if (name.trim().length === 0) {
    throw new Error('服务器名称不能为空');
  }
  const entity: Server = new Server();
  entity.id = optionalServerIdOf(server, Date.now());
  entity.name = name;
  entity.type = serverTypeOf(server);
  entity.config = serverConfigOf(server);
  entity.sortNumber = intFieldOf(server, 'sortNumber', 0);
  await AppModule.remoteBookRepository.saveServer(entity);
  const saved: Server | null = await AppModule.remoteBookRepository.getServer(entity.id);
  if (saved === null) {
    throw new Error('remoteServer.save 未落库：id=' + entity.id);
  }
  return serverRow(saved);
}

/** remoteServer.delete（上游 RemoteBookRepository.kt:153-155 + ServerDao.kt:25-26；removed = 删除前行是否存在 0/1） */
async function runRemoteServerDelete(server: BusMap): Promise<BusMap> {
  const id: number = requiredServerIdOf(server);
  const existing: Server | null = await AppModule.remoteBookRepository.getServer(id);
  const payload: BusMap = new Map<string, Object | null>();
  if (existing === null) {
    payload.set('removed', 0);
    return payload;
  }
  await AppModule.remoteBookRepository.deleteServer(existing);
  payload.set('removed', 1);
  return payload;
}

class RemoteServerSaveHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const server: BusMap | null = asBusMap(params.get('server'));
    if (server === null) {
      err('BUS_BAD_REQUEST', 'remoteServer.save 需要 server 为 Map', null);
      return;
    }
    runRemoteServerSave(server).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class RemoteServerDeleteHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    const server: BusMap | null = asBusMap(params.get('server'));
    if (server === null) {
      err('BUS_BAD_REQUEST', 'remoteServer.delete 需要 server 为 Map', null);
      return;
    }
    runRemoteServerDelete(server).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

// ===== 批 4b：book.importLocal / book.export =====

/** 书籍行投影（9 字段，与 ShelfMethods.bookRow / shelf.getBook 口径一致） */
function bookRow(book: Book): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('bookUrl', book.bookUrl);
  row.set('name', book.name);
  row.set('author', book.author);
  row.set('coverUrl', book.coverUrl);
  row.set('latestChapterTitle', book.latestChapterTitle);
  row.set('durChapterIndex', book.durChapterIndex);
  row.set('durChapterPos', book.durChapterPos);
  row.set('group', book.group);
  row.set('type', book.type);
  return row;
}

/** book.importLocal：uris 缺省/空 → ImportService 既有 picker 入口；否则 importGivenFiles（同一流水线） */
async function runBookImportLocal(params: BusMap): Promise<Array<BusMap>> {
  const uris: string[] = paramStringArray(params, 'uris');
  const books: Book[] = uris.length === 0
    ? await AppModule.importer.importLocalBooks()
    : await AppModule.importer.importGivenFiles(uris);
  const rows: Array<BusMap> = [];
  for (let i = 0; i < books.length; i++) {
    rows.push(bookRow(books[i]));
  }
  return rows;
}

class BookImportLocalHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runBookImportLocal(params).then((rows: Array<BusMap>): void => { ok(rows); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

function cancelledBookExportPayload(plan: BookExportPlan): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('cancelled', true);
  payload.set('uri', '');
  payload.set('fileName', plan.fileName);
  payload.set('format', plan.format);
  payload.set('bytes', 0);
  return payload;
}

/**
 * book.export：planExport（format 覆盖 exportType）→ assembleTxt/assembleEpub → 保存（uri 优先，缺省保存框）。
 * 在线书 / 图片书由 planExport 抛错（fail-closed）；保存框取消返回 cancelled=true。不写 books 表（同原导出行无书行改动）。
 */
async function runBookExport(params: BusMap): Promise<BusMap> {
  const bookUrl: string = (paramString(params, 'bookUrl') ?? '').trim();
  if (bookUrl === '') {
    throw new Error('book.export 需要 bookUrl');
  }
  const formatRaw: string = (paramString(params, 'format') ?? '').trim().toLowerCase();
  if (formatRaw !== 'txt' && formatRaw !== 'epub') {
    throw new Error('book.export format 仅支持 txt/epub：' + formatRaw);
  }
  const book: Book | null = await AppModule.books.getBook(bookUrl);
  if (book === null) {
    throw new Error('book.export 书籍不存在：' + bookUrl);
  }
  const settings: BookExportSettings = SettingsGateways.bookExport.currentSettings.clone();
  settings.exportType = formatRaw === 'epub' ? 1 : 0;
  const service: BookExportService = AppModule.bookExportService;
  const plan: BookExportPlan = service.planExport(book, settings);
  let target: string = (paramString(params, 'uri') ?? '').trim();
  if (target.length === 0) {
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [plan.fileName];
    options.fileSuffixChoices = [plan.suffix];
    const uris: string[] = await new picker.DocumentViewPicker(AppModule.context).save(options);
    if (uris.length === 0) {
      return cancelledBookExportPayload(plan);
    }
    target = uris[0];
  }
  const rules: ReplaceRule[] = await AppModule.replaceRules.getAll();
  const bytes: Uint8Array = plan.format === 'epub'
    ? await service.assembleEpub(book, settings, rules)
    : await service.assembleTxt(book, settings, rules);
  const file = fileIo.openSync(target,
    fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
  try {
    // 同 BookshelfManageController.exportBooks：异步 write 避免大文件同步写盘触发 THREAD_BLOCK_3S
    await fileIo.write(file.fd, bytes.buffer as ArrayBuffer, { length: bytes.byteLength });
  } finally {
    fileIo.closeSync(file);
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('cancelled', false);
  payload.set('uri', target);
  payload.set('fileName', plan.fileName);
  payload.set('format', plan.format);
  payload.set('bytes', bytes.byteLength);
  return payload;
}

class BookExportHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runBookExport(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function bookMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'remoteServer.list', params: 'limit:int?, cursor:string?', returns: 'object(items:Server[],total,nextCursor)', handler: new RemoteServerListHandler() },
    { name: 'remoteServer.save', params: 'server:object', returns: 'Server', handler: new RemoteServerSaveHandler() },
    { name: 'remoteServer.delete', params: 'server:object', returns: 'object(removed)', handler: new RemoteServerDeleteHandler() },
    { name: 'book.importLocal', params: 'uris:string[]?', returns: 'Book[]', handler: new BookImportLocalHandler() },
    { name: 'book.export', params: 'bookUrl:string, format:string, uri:string?', returns: 'object(cancelled,uri,fileName,format,bytes)', handler: new BookExportHandler() }
  ];
}
