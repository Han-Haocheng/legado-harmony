/*
 * methods/BackupMethods.ets —— 设置子页 / 备份 1 点（issue #571 批 1c，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §设置子页 / 备份）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `bookmark.list` | `limit?,cursor?` | `{items:[Bookmark],total,nextCursor}` | `AppModule.bookmarks.flowAll()`（同 `ui/main/routes/BackupRouteScreen.ets:48` 导出备份读书签；DAO 面与上游 `BookmarkRepository.flowAll` 同源） | `data/repository/BookmarkRepository.kt:14`（flowAll）+ `data/dao/BookmarkDao.kt:18-19`（ORDER BY bookName, bookAuthor, chapterIndex, chapterPos）+ `data/entities/Bookmark.kt:15-29` |
 *
 * 纯投影：只读书签表，不写任何数据。行投影为 Bookmark 全字段（9 字段）。
 *
 * ===== 批 4b 备份导入/导出 2 点（issue #571；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | canonical / 上游依据（文件:行） |
 * |---|---|---|---|
 * | `backup.export` | 无（冻结为全量备份，不开 bookmarks/rules/config 三开关） | `object(cancelled,uri,fileName,bytes,writtenFiles,skippedEmptyFiles,unsupportedFiles)` | `BackupService.build(bookmarks.flowAll, replaceRules.getAll, settings.loadReadConfig)` → `BackupService.exportZipBackup`（`service/BackupService.ets:159-172`；同 `ui/main/routes/BackupRouteScreen.ets:47-53` 导出源数据）；`BackupExporter.collect` 自行读全量（`help/storage/Backup.ets:250-266`）；`bytes` 由落盘 URI 的 `fileIo.stat` 如实取（`BackupExportResult` 不含字节数）。上游 `help/storage/Backup.kt:152-367`（backup 全量读，pin 2e2c63c） |
 * | `backup.import` | 无（ArkTS 侧统一 picker 选 .json/.zip，按扩展名分派） | `object(cancelled,format,files,skipped,unsupportedFiles,counts,version,exportedAt,restorePayload)` | 统一 picker `BackupService.pickBackupFile`（`['备份文件 (.json, .zip)|.json,.zip']`）→ `.json`：`BackupService.importFromFile(context, uri)` + `BackupService.parse(text)`（旧版单文件备份，`service/BackupService.ets:173-195/:132-142`）；`.zip`：`BackupService.readAndroidZip(context, uri)`（`service/BackupService.ets:206-250`，RestorePlan+RestoreDataParser 既有解析）；`counts.readConfig` 为 0/1、版式对象不外传。不复制第二套解析。上游 `help/storage/Restore.kt:127-416` / `Restore.restore`（pin 2e2c63c）；doc 依据 `BackupRouteScreen.ets:71/:130/:135`；#804 补 `restorePayload`（RestorePayload 形状，取消时 null，可直接作为 `backup.restore` 的 payload） |
 *
 * ===== 批 4c 恢复执行面 1 点（issue #571）=====
 * | 方法 | 入参 | 出参 | canonical / 上游依据（文件:行） |
 * |---|---|---|---|
 * | `backup.restore` | `payload:object`（RestorePayload 形状：books/bookmarks/markings/groups/bookSources/rssSources/replaceRules/txtTocRules/readConfig + presentFiles:string[]） | `object(files,skipped,unsupported,books,bookmarks,markings,groups,bookSources,rssSources,replaceRules,txtTocRules,readConfigApplied,bookSourceResult)`（RestoreResult 投影） | `Restore.apply(payload)`（help/storage/Restore.ets:992-1003，事务内按 buildRestorePlan 顺序落库）+ `RestoreDataParser` 既有解析归一（books/bookmarks/bookMarkings/groups/bookSources/rssSources/replaceRules/txtTocRules/readConfig）；上游 `help/storage/Restore.kt:131-416`（pin 2e2c63c）；doc 依据 `BackupRouteScreen.ets:83-98` |
 *
 * 批 4c 口径：
 *   - `payload` 非 Map 由 handler 走 `BUS_BAD_REQUEST`；`payload.presentFiles` 必填（字符串数组，来自真实读盘/解析的 present 判定；
 *     缺键/非数组/非字符串元素 fail-closed 抛错 → err 信封）；`presentFiles` 决定哪些类别执行（canonical buildRestorePlan 语义，
 *     缺省「没有」的类别不会整表替换）。
 *   - 其余字段缺键按空数组（不写该类别）；给了非数组 / readConfig 非对象或对象数组 → fail-closed 抛错；
 *     行归一不复制第二套：全部交 `RestoreDataParser`（文本入口，canonical 的缺字段兜底/丢弃规则原样生效）。
 *   - 落库在 `Restore.apply` 的 AppDatabase.withTransaction 内（任一步抛错整体回滚并原样透出 → err 信封）；
 *     本方法不调 UI 刷新（MainNavigator.publishReadTheme/requestShelfRefresh/requestSourcesRefresh 属 ArkTS 屏侧动作，
 *     Flutter 侧按 readConfigApplied 自行重读状态）。
 *
 * 批 4b 口径：
 *   - `backup.export` 冻结为全量备份：不暴露 doc 原计划的 `bookmarks/rules/config` 三开关（`BackupRouteScreen` 本身也只做全量导出；BackupExporter 恒按全量写包，空类别记 `skippedEmptyFiles`、未支持类别记 `unsupportedFiles`）。
 *   - 两方法保存/选择框取消统一返回 `cancelled:true` + 空路径/零计数（不伪造成功）；写盘失败/坏文件/不支持的扩展名走 err 信封（fail-closed）。
 *   - `backup.import` 统一 projection 字段：`format`（`zip`|`json`；取消时为空串）、`files`/`skipped`（zip 为 RestorePlan 实解析/缺失清单，json 为 `[]`）、`unsupportedFiles`（`[{fileName,reason}]`，json 为 `[]`）、`counts`（`books/bookmarks/markings/groups/bookSources/rssSources/replaceRules/txtTocRules/readConfig` 九项整数计数）、`version`/`exportedAt`（json 的 `BackupData` 字段；zip 为 0）。
 *   - #804 补（向后兼容加法）：`backup.import` 增补 `restorePayload`（RestorePayload 形状：books/bookmarks/markings/groups/bookSources/rssSources/replaceRules/txtTocRules/readConfig + presentFiles:string[]；取消时 null），Flutter 可把它原样作为 `backup.restore` 的 payload；zip 的 presentFiles 取实际解析成功的包内条目（`data.files`，与 `BackupRouteScreen.doImportAndroid` 的 `new Set<string>(data.files)` 同口径），json 的 presentFiles 为 `[bookmark.json,replaceRule.json,readConfig.json]`（旧 doImport 写这三类）。既有投影字段/语义不变；`backup.restore` 的缺键/坏类型/presentFiles 校验保持 fail-closed。
 */

import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { AppModule } from '../../di/AppModule';
import { Bookmark } from '../../data/entities/Bookmark';
import { ReplaceRule } from '../../data/entities/ReplaceRule';
import { ReadBookConfig } from '../../help/config/ReadBookConfig';
import { BackupExportResult } from '../../help/storage/Backup';
import { AndroidBackupData, BackupData, BackupService } from '../../service/BackupService';
import { UnsupportedCategory } from '../../service/backup/BackupSupport';
import { Restore, RestoreDataParser, RestorePayload, RestoreResult } from '../../help/storage/Restore';
import { arktsCodeOf, asBusMap, asPlainValue, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

function bookmarkRow(bookmark: Bookmark): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('time', bookmark.time);
  row.set('bookName', bookmark.bookName);
  row.set('bookAuthor', bookmark.bookAuthor);
  row.set('bookUrl', bookmark.bookUrl);
  row.set('chapterIndex', bookmark.chapterIndex);
  row.set('chapterPos', bookmark.chapterPos);
  row.set('chapterName', bookmark.chapterName);
  row.set('bookText', bookmark.bookText);
  row.set('content', bookmark.content);
  return row;
}

async function runBookmarkList(params: BusMap): Promise<BusMap> {
  const bookmarks: Bookmark[] = await AppModule.bookmarks.flowAll();
  const rows: Array<Object> = [];
  for (let i = 0; i < bookmarks.length; i++) {
    rows.push(bookmarkRow(bookmarks[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

class BookmarkListHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runBookmarkList(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

// ===== 批 4b：backup.export / backup.import =====

function unsupportedCategoryRow(item: UnsupportedCategory): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('fileName', item.fileName);
  row.set('reason', item.reason);
  return row;
}

function unsupportedCategoriesOf(items: UnsupportedCategory[]): Array<Object> {
  const rows: Array<Object> = [];
  for (let i = 0; i < items.length; i++) {
    rows.push(unsupportedCategoryRow(items[i]));
  }
  return rows;
}

/**
 * JSON 纯数据（JSON.parse 产物 / 实体经 JSON.stringify 后）→ StandardMessageCodec 可编码的 BusMap / 数组。
 * 出参必须是 Map（不能是 class 实例或普通对象）：桥通道只传 Map / Array / 标量。
 */
function plainJsonToBusValue(value: Object | null | undefined): Object | null {
  if (value === undefined || value === null) {
    return null;
  }
  if (value instanceof Array) {
    const items: Object[] = value as Object[];
    const out: Array<Object | null> = [];
    for (let i = 0; i < items.length; i++) {
      out.push(plainJsonToBusValue(items[i]));
    }
    return out;
  }
  if (typeof value === 'object') {
    const record: Record<string, Object> = value as Record<string, Object>;
    const map: BusMap = new Map<string, Object | null>();
    const keys: string[] = Object.keys(record);
    for (let i = 0; i < keys.length; i++) {
      const key: string = keys[i];
      map.set(key, plainJsonToBusValue(record[key]));
    }
    return map;
  }
  return value;
}

/** 实体 / 实体数组 → BusMap / 数组（JSON 往返保留实体全部字段，不手写第二份字段表） */
function entityBusValue(value: Object | null): Object | null {
  if (value === null) {
    return null;
  }
  return plainJsonToBusValue(JSON.parse(JSON.stringify(value)) as Object | null);
}

/**
 * backup.import（zip）回传的 RestorePayload：
 * 形状 = backup.restore 入参；presentFiles 用实际解析成功的包内条目（与 BackupRouteScreen.doImportAndroid 同口径）。
 */
function backupImportZipRestorePayload(data: AndroidBackupData): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('books', entityBusValue(data.books));
  payload.set('bookmarks', entityBusValue(data.bookmarks));
  payload.set('markings', entityBusValue(data.markings));
  payload.set('groups', entityBusValue(data.groups));
  payload.set('bookSources', entityBusValue(data.bookSources));
  payload.set('rssSources', entityBusValue(data.rssSources));
  payload.set('replaceRules', entityBusValue(data.replaceRules));
  payload.set('txtTocRules', entityBusValue(data.txtTocRules));
  payload.set('readConfig', entityBusValue(data.readConfig));
  payload.set('presentFiles', data.files.slice());
  return payload;
}

/**
 * backup.import（json 旧版单文件）回传的 RestorePayload：
 * 旧包只有书签 / 净化规则 / 排版三类（旧 doImport 写这三类），其余类别空数组、靠 presentFiles 不触发落库。
 */
function backupImportJsonRestorePayload(data: BackupData): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('books', []);
  payload.set('bookmarks', entityBusValue(data.bookmarks));
  payload.set('markings', []);
  payload.set('groups', []);
  payload.set('bookSources', []);
  payload.set('rssSources', []);
  payload.set('replaceRules', entityBusValue(data.replaceRules));
  payload.set('txtTocRules', []);
  payload.set('readConfig', entityBusValue(data.readConfig));
  payload.set('presentFiles', ['bookmark.json', 'replaceRule.json', 'readConfig.json']);
  return payload;
}

function cancelledBackupExportPayload(): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('cancelled', true);
  payload.set('uri', '');
  payload.set('fileName', '');
  payload.set('bytes', 0);
  payload.set('writtenFiles', []);
  payload.set('skippedEmptyFiles', []);
  payload.set('unsupportedFiles', []);
  return payload;
}

/** 落盘文件字节数：如实取 stat（BackupExportResult 不带字节数）；stat 失败直接抛出（不伪造 0） */
async function fileBytesOf(uri: string): Promise<number> {
  const file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
  try {
    const stat: fileIo.Stat = await fileIo.stat(file.fd);
    return stat.size;
  } finally {
    await fileIo.close(file);
  }
}

/**
 * backup.export：冻结全量备份。
 * 源数据三项（bookmarks/rules/readConfig）只是喂给 BackupService.build 的入口快照（同 BackupRouteScreen.doExport）；
 * BackupExporter.collect 再读 books/markings/groups/sources/rssSources/txtTocRules 全量，故恒为全量备份，无三开关。
 */
async function runBackupExport(): Promise<BusMap> {
  const bookmarks: Bookmark[] = await AppModule.bookmarks.flowAll();
  const rules: ReplaceRule[] = await AppModule.replaceRules.getAll();
  const config: ReadBookConfig = await AppModule.settings.loadReadConfig();
  const data: BackupData = BackupService.build(bookmarks, rules, config);
  const result: BackupExportResult | null = await BackupService.exportZipBackup(AppModule.context, data);
  if (result === null) {
    return cancelledBackupExportPayload();
  }
  const bytes: number = await fileBytesOf(result.uri);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('cancelled', false);
  payload.set('uri', result.uri);
  payload.set('fileName', result.fileName);
  payload.set('bytes', bytes);
  payload.set('writtenFiles', result.writtenFiles);
  payload.set('skippedEmptyFiles', result.skippedEmptyFiles);
  payload.set('unsupportedFiles', unsupportedCategoriesOf(result.unsupportedFiles));
  return payload;
}

class BackupExportHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runBackupExport().then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

function backupImportCounts(books: number, bookmarks: number, markings: number, groups: number,
  bookSources: number, rssSources: number, replaceRules: number, txtTocRules: number,
  hasReadConfig: boolean): BusMap {
  const counts: BusMap = new Map<string, Object | null>();
  counts.set('books', books);
  counts.set('bookmarks', bookmarks);
  counts.set('markings', markings);
  counts.set('groups', groups);
  counts.set('bookSources', bookSources);
  counts.set('rssSources', rssSources);
  counts.set('replaceRules', replaceRules);
  counts.set('txtTocRules', txtTocRules);
  counts.set('readConfig', hasReadConfig ? 1 : 0);
  return counts;
}

function cancelledBackupImportPayload(): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('cancelled', true);
  payload.set('format', '');
  payload.set('files', []);
  payload.set('skipped', []);
  payload.set('unsupportedFiles', []);
  payload.set('counts', backupImportCounts(0, 0, 0, 0, 0, 0, 0, 0, false));
  payload.set('version', 0);
  payload.set('exportedAt', 0);
  payload.set('restorePayload', null);
  return payload;
}

/** zip（Android 端备份包，AndroidBackupData）→ 统一 projection */
function backupImportZipPayload(data: AndroidBackupData): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('cancelled', false);
  payload.set('format', 'zip');
  payload.set('files', data.files);
  payload.set('skipped', data.skipped);
  payload.set('unsupportedFiles', unsupportedCategoriesOf(data.unsupportedFiles));
  payload.set('counts', backupImportCounts(data.books.length, data.bookmarks.length, data.markings.length,
    data.groups.length, data.bookSources.length, data.rssSources.length, data.replaceRules.length,
    data.txtTocRules.length, data.readConfig !== null));
  payload.set('version', 0);
  payload.set('exportedAt', 0);
  payload.set('restorePayload', backupImportZipRestorePayload(data));
  return payload;
}

/** json（旧版单文件备份，BackupData）→ 统一 projection（无内层文件/未支持类别清单，置空数组） */
function backupImportJsonPayload(data: BackupData): BusMap {
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('cancelled', false);
  payload.set('format', 'json');
  payload.set('files', []);
  payload.set('skipped', []);
  payload.set('unsupportedFiles', []);
  payload.set('counts', backupImportCounts(0, data.bookmarks.length, 0, 0, 0, 0,
    data.replaceRules.length, 0, data.readConfig !== null));
  payload.set('version', data.version);
  payload.set('exportedAt', data.exportedAt);
  payload.set('restorePayload', backupImportJsonRestorePayload(data));
  return payload;
}

/**
 * backup.import（无参）：ArkTS 侧统一 picker 选 .json/.zip → 按扩展名分派（json: importFromFile+parse；
 * zip: readAndroidZip+parse）。不复制第二套解析；坏文件/不支持的扩展名 fail-closed 走 err 信封。
 */
async function runBackupImport(): Promise<BusMap> {
  const context: common.UIAbilityContext = AppModule.context;
  const uri: string | null = await BackupService.pickBackupFile(context);
  if (uri === null) {
    return cancelledBackupImportPayload();
  }
  const pathOnly: string = uri.split('?')[0].split('#')[0].toLowerCase();
  if (pathOnly.endsWith('.zip')) {
    const data: AndroidBackupData | null = await BackupService.readAndroidZip(context, uri);
    if (data === null) {
      return cancelledBackupImportPayload();
    }
    return backupImportZipPayload(data);
  }
  if (pathOnly.endsWith('.json')) {
    const text: string | null = await BackupService.importFromFile(context, uri);
    if (text === null) {
      return cancelledBackupImportPayload();
    }
    const data: BackupData = BackupService.parse(text);
    return backupImportJsonPayload(data);
  }
  throw new Error('backup.import 仅支持 .json / .zip 备份文件：' + uri);
}

class BackupImportHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runBackupImport().then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

// ===== 批 4c：backup.restore（canonical Restore 执行面）=====

/** payload 里的数组字段 → 纯数据 JSON 文本（canonical RestoreDataParser 吃文本）；缺键/null 返回 null */
function restoreArrayText(payload: BusMap, key: string): string | null {
  const value: Object | null | undefined = payload.get(key);
  if (value === undefined || value === null) {
    return null;
  }
  if (!(value instanceof Array)) {
    throw new Error('backup.restore payload.' + key + ' 需要数组');
  }
  const plain: Object | null = asPlainValue(value);
  if (plain === null) {
    throw new Error('backup.restore payload.' + key + ' 无法序列化');
  }
  return JSON.stringify(plain);
}

/** presentFiles：必填字符串数组（canonical 要求来自真实读盘/解析的 present 判定；缺键 fail-closed） */
function restorePresentFilesOf(payload: BusMap): Set<string> {
  const value: Object | null | undefined = payload.get('presentFiles');
  if (value === undefined || value === null) {
    throw new Error('backup.restore payload 需要 presentFiles（字符串数组）');
  }
  if (!(value instanceof Array)) {
    throw new Error('backup.restore payload.presentFiles 需要字符串数组');
  }
  const items: Object[] = value as Object[];
  const present: Set<string> = new Set<string>();
  for (let i = 0; i < items.length; i++) {
    const item: Object = items[i];
    if (typeof item !== 'string') {
      throw new Error('backup.restore payload.presentFiles 需要字符串数组');
    }
    present.add(item as string);
  }
  return present;
}

/** readConfig：对象或对象数组（备份 readConfig.json 是列表，canonical RestoreDataParser.readConfig 取第一份归一） */
function restoreReadConfigOf(payload: BusMap): ReadBookConfig | null {
  const value: Object | null | undefined = payload.get('readConfig');
  if (value === undefined || value === null) {
    return null;
  }
  let items: Object[] = [];
  if (value instanceof Array) {
    items = value as Object[];
  } else if (value instanceof Map) {
    items.push(value);
  } else {
    throw new Error('backup.restore payload.readConfig 需要对象或对象数组');
  }
  const plain: Object | null = asPlainValue(items);
  if (plain === null) {
    return null;
  }
  return RestoreDataParser.readConfig(JSON.stringify(plain));
}

/** bus payload（RestorePayload 形状）→ canonical RestorePayload（只做 Map→实体，归一全部走 RestoreDataParser） */
function restorePayloadOf(raw: BusMap): RestorePayload {
  const payload: RestorePayload = new RestorePayload();
  payload.presentFiles = restorePresentFilesOf(raw);
  const booksText: string | null = restoreArrayText(raw, 'books');
  if (booksText !== null) {
    payload.books = RestoreDataParser.books(booksText);
  }
  const bookmarksText: string | null = restoreArrayText(raw, 'bookmarks');
  if (bookmarksText !== null) {
    payload.bookmarks = RestoreDataParser.bookmarks(bookmarksText);
  }
  const markingsText: string | null = restoreArrayText(raw, 'markings');
  if (markingsText !== null) {
    payload.markings = RestoreDataParser.bookMarkings(markingsText, payload.books);
  }
  const groupsText: string | null = restoreArrayText(raw, 'groups');
  if (groupsText !== null) {
    payload.groups = RestoreDataParser.groups(groupsText);
  }
  const bookSourcesText: string | null = restoreArrayText(raw, 'bookSources');
  if (bookSourcesText !== null) {
    payload.bookSources = RestoreDataParser.bookSources(bookSourcesText);
  }
  const rssSourcesText: string | null = restoreArrayText(raw, 'rssSources');
  if (rssSourcesText !== null) {
    payload.rssSources = RestoreDataParser.rssSources(rssSourcesText);
  }
  const replaceRulesText: string | null = restoreArrayText(raw, 'replaceRules');
  if (replaceRulesText !== null) {
    payload.replaceRules = RestoreDataParser.replaceRules(replaceRulesText);
  }
  const txtTocRulesText: string | null = restoreArrayText(raw, 'txtTocRules');
  if (txtTocRulesText !== null) {
    payload.txtTocRules = RestoreDataParser.txtTocRules(txtTocRulesText);
  }
  payload.readConfig = restoreReadConfigOf(raw);
  return payload;
}

/** RestoreResult → BusMap 投影（unsupported 行 {fileName,reason} 同 backup.export；bookSourceResult 未落库为 null） */
function restoreResultRow(result: RestoreResult): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('files', result.files);
  row.set('skipped', result.skipped);
  row.set('unsupported', unsupportedCategoriesOf(result.unsupported));
  row.set('books', result.books);
  row.set('bookmarks', result.bookmarks);
  row.set('markings', result.markings);
  row.set('groups', result.groups);
  row.set('bookSources', result.bookSources);
  row.set('rssSources', result.rssSources);
  row.set('replaceRules', result.replaceRules);
  row.set('txtTocRules', result.txtTocRules);
  row.set('readConfigApplied', result.readConfigApplied);
  const bookSourceResult = result.bookSourceResult;
  if (bookSourceResult === null) {
    row.set('bookSourceResult', null);
  } else {
    const bs: BusMap = new Map<string, Object | null>();
    bs.set('total', bookSourceResult.total);
    bs.set('inserted', bookSourceResult.inserted);
    bs.set('updated', bookSourceResult.updated);
    bs.set('skipped', bookSourceResult.skipped);
    bs.set('failed', bookSourceResult.failed);
    bs.set('errors', bookSourceResult.errors);
    bs.set('summary', bookSourceResult.summary());
    row.set('bookSourceResult', bs);
  }
  return row;
}

/** backup.restore：payload（RestorePayload 形状）→ canonical Restore.apply（事务落库）；失败透出 err 信封 */
async function runBackupRestore(params: BusMap): Promise<BusMap> {
  const raw: BusMap | null = asBusMap(params.get('payload'));
  if (raw === null) {
    throw new Error('backup.restore 需要 payload 为 Map');
  }
  const payload: RestorePayload = restorePayloadOf(raw);
  const result: RestoreResult = await Restore.apply(payload);
  return restoreResultRow(result);
}

class BackupRestoreHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    if (asBusMap(params.get('payload')) === null) {
      err('BUS_BAD_REQUEST', 'backup.restore 需要 payload 为 Map', null);
      return;
    }
    runBackupRestore(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function backupMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'bookmark.list', params: 'limit:int?, cursor:string?', returns: 'object(items:Bookmark[],total,nextCursor)', handler: new BookmarkListHandler() },
    { name: 'backup.export', params: '', returns: 'object(cancelled,uri,fileName,bytes,writtenFiles,skippedEmptyFiles,unsupportedFiles)', handler: new BackupExportHandler() },
    { name: 'backup.import', params: '', returns: 'object(cancelled,format,files,skipped,unsupportedFiles,counts,version,exportedAt)', handler: new BackupImportHandler() },
    { name: 'backup.restore', params: 'payload:object', returns: 'object(files,skipped,unsupported,books,bookmarks,markings,groups,bookSources,rssSources,replaceRules,txtTocRules,readConfigApplied,bookSourceResult)', handler: new BackupRestoreHandler() }
  ];
}
