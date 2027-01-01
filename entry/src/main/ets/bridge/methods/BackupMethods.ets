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
 * | `backup.import` | 无（ArkTS 侧统一 picker 选 .json/.zip，按扩展名分派） | `object(cancelled,format,files,skipped,unsupportedFiles,counts,version,exportedAt)` | 统一 picker `BackupService.pickBackupFile`（`['备份文件 (.json, .zip)|.json,.zip']`）→ `.json`：`BackupService.importFromFile(context, uri)` + `BackupService.parse(text)`（旧版单文件备份，`service/BackupService.ets:173-195/:132-142`）；`.zip`：`BackupService.readAndroidZip(context, uri)`（`service/BackupService.ets:206-250`，RestorePlan+RestoreDataParser 既有解析）；`counts.readConfig` 为 0/1、版式对象不外传。不复制第二套解析。上游 `help/storage/Restore.kt:127-416` / `Restore.restore`（pin 2e2c63c）；doc 依据 `BackupRouteScreen.ets:71/:130/:135` |
 *
 * 批 4b 口径：
 *   - `backup.export` 冻结为全量备份：不暴露 doc 原计划的 `bookmarks/rules/config` 三开关（`BackupRouteScreen` 本身也只做全量导出；BackupExporter 恒按全量写包，空类别记 `skippedEmptyFiles`、未支持类别记 `unsupportedFiles`）。
 *   - 两方法保存/选择框取消统一返回 `cancelled:true` + 空路径/零计数（不伪造成功）；写盘失败/坏文件/不支持的扩展名走 err 信封（fail-closed）。
 *   - `backup.import` 统一 projection 字段：`format`（`zip`|`json`；取消时为空串）、`files`/`skipped`（zip 为 RestorePlan 实解析/缺失清单，json 为 `[]`）、`unsupportedFiles`（`[{fileName,reason}]`，json 为 `[]`）、`counts`（`books/bookmarks/markings/groups/bookSources/rssSources/replaceRules/txtTocRules/readConfig` 九项整数计数）、`version`/`exportedAt`（json 的 `BackupData` 字段；zip 为 0）。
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
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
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

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function backupMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'bookmark.list', params: 'limit:int?, cursor:string?', returns: 'object(items:Bookmark[],total,nextCursor)', handler: new BookmarkListHandler() },
    { name: 'backup.export', params: '', returns: 'object(cancelled,uri,fileName,bytes,writtenFiles,skippedEmptyFiles,unsupportedFiles)', handler: new BackupExportHandler() },
    { name: 'backup.import', params: '', returns: 'object(cancelled,format,files,skipped,unsupportedFiles,counts,version,exportedAt)', handler: new BackupImportHandler() }
  ];
}
