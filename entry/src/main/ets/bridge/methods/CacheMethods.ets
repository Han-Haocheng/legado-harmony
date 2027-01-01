/*
 * methods/CacheMethods.ets —— 缓存管理 2 点（issue #571 批 1c `cache.chapters` a 类 + 批 2 `cache.overview` b 类组合）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §缓存管理）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `cache.chapters` | `bookUrl:string, limit?,cursor?` | `{items:[{url,title,isVolume,index}],total,nextCursor}` | `AppModule.bookCacheManageRepository.getChapterCacheInfo(bookUrl)`（同 `ui/book/cache/manage/BookCacheManageScreen.ets:180` 展开书目读章缓存） | `data/repository/BookCacheManageRepository.kt:41-44`（getChapterCacheInfo）+ `data/dao/BookChapterDao.kt:24-25`（getChapterCacheInfoList，四列投影 ORDER BY `index`）+ `data/model/BookChapterCacheInfo.kt:3-8` |
 * | `cache.overview` | `filter:object?{searchKey?,bookUrl?}, limit?,cursor?` | `{items:[{bookUrl,name,chapterCount,cacheBytes}],total,nextCursor}` | `AppModule.book.all()` 过滤本地/音频/视频 → `bookCacheMaintenanceRepository.getCachedFileNames(book)`（`.nb` 数 > 0 才出）→ `bookCacheManageRepository.getChapterCount(bookUrl)` + `bookCacheMaintenanceRepository.bookCacheBytes(book)`（同 `BookCacheManageScreen.ets:109-137` 的 reload 组合；排序同屏 cachedCount 降序、name 升序） | `ui/book/cache/manage/BookCacheManageViewModel.kt:244-249`（`filterNot { isLocal || isAudio || isVideo }` + `+ buildBookItem` + `shouldShowItem`）+ `:439-481`（buildBookItem：`:456` getChapterCount、`:457` `.nb` 文件计数、`:458` countCachedChapters、`:479-481` shouldShowItem `cachedFileCount > 0`）+ `data/repository/BookCacheManageRepository.kt:33`（getChapterCount）+ `data/dao/BookCacheManageRepository.kt`（bookCacheBytes 为本端平台补充统计，无上游同名方法） |
 *
 * 纯投影：只读章节目录/缓存盘面，不写任何数据。本端 DAO 对应方法改名 `getChapterCacheInfoListForBook`
 * （见 `data/repository/BookCacheManageRepositoryImpl.ets:57-64` 的 1:1 说明）。
 *
 * 口径：
 *   - `cache.overview` 的 `filter` 为可选对象：`searchKey` 对 name+author 忽略大小写包含匹配，`bookUrl` 精确匹配；
 *     未给或给空串视为不过滤。行按 `cachedCount` 降序、`name` 升序（同屏幕 `rows.sort`），但 `cachedCount` 不进出参字段
 *     （doc 只列 bookUrl/name/chapterCount/cacheBytes 四字段）。`chapterCount` = `getChapterCount`（全书总章数）。
 *
 * ===== 批 3c 写路径 3 点（issue #571 c 类；上游 pin `UPSTREAM.lock` = `2e2c63c`）=====
 * | 方法 | 入参 | 出参 | 上游依据（文件:行） | canonical |
 * |---|---|---|---|---|
 * | `cache.deleteChapters` | `bookUrl:string, indexes:number[]` | `{deleted}` | `ui/book/cache/manage/BookCacheManageViewModel.kt:836-860`（deleteChapterCache：getBook → 按行构造 BookChapter → `BookHelp.delContent`）+ `help/book/BookHelp.kt:978-985`（delContent：删新/旧正文文件 + 删空章节目录）+ `:789-797`；doc 依据 `BookCacheManageScreen.ets:228-252` | `AppModule.bookCacheManageRepository.getBook` / `getChapterCacheInfo`（`data/repository/BookCacheManageRepositoryImpl.ets:37-39` / `:57-64`）+ `AppModule.bookCacheMaintenanceRepository.deleteChapterContent`（`data/repository/BookCacheMaintenanceRepositoryImpl.ets:596-607`，正文面；图片/语义缓存未移植） |
 * | `cache.clearBook` | `bookUrl:string` | `{bytes}` | `ui/book/cache/manage/BookCacheManageViewModel.kt:798-809`（deleteBookCache：`CacheBook.removeAwait` → `clearBookCacheUseCase.execute`）+ `domain/usecase/ClearBookCacheUseCase.kt:13-15` + `data/repository/BookCacheCleanupRepository.kt:15-19`（getBook → `BookHelp.clearCache(book)`）+ `help/book/BookHelp.kt:123-126`；doc 依据 `BookCacheManageScreen.ets:87/:201-224` | `AppModule.bookCacheManageRepository.getBook` + `bookCacheMaintenanceRepository.bookCacheBytes`（`BookCacheMaintenanceRepositoryImpl.ets:577`）+ `CacheBook.remove`（`model/CacheBook.ets:197-206`，同步替身，见 PR 缺口）+ `new ClearBookCacheUseCase(AppModule.bookCacheCleanupRepository).execute`（`BookCacheCleanupRepositoryImpl.ets:37-45`）；`bytes` = 删除前该书缓存目录字节（失败/书不存在为 0） |
 * | `cache.maintenance.run` | `action:string, bookUrl:string?, entryNames:string[], bookUrls:string[], limit?,cursor?` | `{result}` | `data/repository/BookCacheMaintenanceRepository.kt:38-60`（scanOrphanedChapters）/`:62-91`（deleteOrphanedChapters）/`:93-113`（scanRecountTargets）/`:115-139`（recountWordCounts）+ `ui/book/cache/manage/CacheMaintenanceViewModel.kt:147-195`（scan）/`:197-237`（deleteSelected）/`:239-272`（recountSelected）+ `domain/model/CacheMaintenanceIssue.kt:14-58`；doc 依据 `CacheMaintenanceScreen.ets:33/:73` | `AppModule.bookCacheMaintenanceRepository`（`BookCacheMaintenanceRepositoryImpl.ets:126` scanOrphans / `:163` deleteOrphans / `:212` scanRecountTargets / `:239` recountWordCounts）；action 四值见下 |
 *
 * 批 3c 口径：
 *   - `cache.deleteChapters`：按 `getChapterCacheInfo(bookUrl)` 行构造 BookChapter（同屏幕 `:177-184`）再逐章 `deleteChapterContent`；
 *     `deleted` = 实际删到正文文件的章节数（`deleteChapterContent` 返回 true）；书不存在返回 0（同上游 getBook null 早退），indexes 缺/非 number[] 抛错。
 *   - `cache.clearBook`：先 `CacheBook.remove(bookUrl)`（上游 removeAwait 的同步替身，产品 CacheBook 无等待语义）+ `ClearBookCacheUseCase.execute(bookUrl)`；
 *     `bytes` 在删前按 `bookCacheBytes(book)` 统计（上游 CacheManage 的字节口径），书不存在返回 0（同 ClearBookCacheUseCase.execute 返回 null）。
 *   - `cache.maintenance.run` 的 action（维护动作面，四值，与仓库四方法同名）：
 *       scanOrphans → result = `{action, items:[{bookUrl,bookName,entryNames,bytes,containsImages}], total, nextCursor}`（走 BusPage 分页 `limit?/cursor?`）
 *       deleteOrphans（需 `bookUrl` + `entryNames`）→ result = `{action, deletedEntries, freedBytes, skippedBooks}`（DeletedChapterCache）
 *       scanRecountTargets → result = `{action, items:[{bookUrl,bookName,recountableChapters,unsolvedChapters}], total, nextCursor}`（走 BusPage 分页）
 *       recountWordCounts（需 `bookUrls`）→ result = `{action, updatedChapters, updatedBooks, skippedChapters}`（RecountOutcome；本端叶子 `countReadableTextLength`/`upChapterWordCount` 未转写，命中时按既有 Gap 抛错，见 PR 缺口）
 *     其它 action fail-closed 抛错。
 */

import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookChapter } from '../../data/entities/BookChapter';
import { BookChapterCacheInfo } from '../../data/model/BookChapterCacheInfo';
import { BookCacheMaintenanceRepository } from '../../data/repository/BookCacheMaintenanceRepository';
import { CacheBook } from '../../model/CacheBook';
import { DeletedChapterCache, OrphanedChapterGroup, RecountOutcome,
  WordCountRecountTarget } from '../../domain/model/CacheMaintenanceIssue';
import { ClearBookCacheUseCase } from '../../domain/usecase/ClearBookCacheUseCase';
import { isAudio, isLocal } from '../../help/book/BookExtensions';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramString } from '../BusSpec';
import { filterString, pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

function chapterCacheInfoRow(info: BookChapterCacheInfo): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('url', info.url);
  row.set('title', info.title);
  row.set('isVolume', info.isVolume);
  row.set('index', info.index);
  return row;
}

async function runCacheChapters(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('cache.chapters 需要 bookUrl');
  }
  const infos: BookChapterCacheInfo[] = await AppModule.bookCacheManageRepository.getChapterCacheInfo(bookUrl);
  const rows: Array<Object> = [];
  for (let i = 0; i < infos.length; i++) {
    rows.push(chapterCacheInfoRow(infos[i]));
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

class CacheChaptersHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCacheChapters(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CacheOverviewRow {
  bookUrl: string;
  name: string;
  chapterCount: number;
  cacheBytes: number;
  cachedCount: number;

  constructor(bookUrl: string, name: string, chapterCount: number, cacheBytes: number,
    cachedCount: number) {
    this.bookUrl = bookUrl;
    this.name = name;
    this.chapterCount = chapterCount;
    this.cacheBytes = cacheBytes;
    this.cachedCount = cachedCount;
  }
}

async function runCacheOverview(params: BusMap): Promise<BusMap> {
  const searchKey: string = (filterString(params, 'searchKey') ?? '').trim().toLowerCase();
  const wantBookUrl: string | null = filterString(params, 'bookUrl');
  const all: Book[] = await AppModule.book.all();
  const maintenance: BookCacheMaintenanceRepository = AppModule.bookCacheMaintenanceRepository;
  const items: CacheOverviewRow[] = [];
  for (let i = 0; i < all.length; i++) {
    const book: Book = all[i];
    if (isLocal(book) || isAudio(book) || Book.isVideo(book)) {
      continue;
    }
    if (wantBookUrl !== null && book.bookUrl !== wantBookUrl) {
      continue;
    }
    if (searchKey.length > 0
      && (book.name + ' ' + book.author).toLowerCase().indexOf(searchKey) < 0) {
      continue;
    }
    const fileNames: string[] = await maintenance.getCachedFileNames(book);
    let nbCount: number = 0;
    for (let j = 0; j < fileNames.length; j++) {
      if (fileNames[j].endsWith('.nb')) {
        nbCount++;
      }
    }
    if (nbCount === 0) {
      continue;
    }
    const chapterCount: number = await AppModule.bookCacheManageRepository.getChapterCount(book.bookUrl);
    const cachedCount: number = Math.min(await maintenance.countCachedChapters(book), chapterCount);
    items.push(new CacheOverviewRow(book.bookUrl, book.name, chapterCount,
      maintenance.bookCacheBytes(book), cachedCount));
  }
  items.sort((left: CacheOverviewRow, right: CacheOverviewRow): number => {
    if (left.cachedCount !== right.cachedCount) {
      return right.cachedCount - left.cachedCount;
    }
    return left.name < right.name ? -1 : (left.name > right.name ? 1 : 0);
  });
  const rows: Array<Object> = [];
  for (let i = 0; i < items.length; i++) {
    const item: CacheOverviewRow = items[i];
    const row: BusMap = new Map<string, Object | null>();
    row.set('bookUrl', item.bookUrl);
    row.set('name', item.name);
    row.set('chapterCount', item.chapterCount);
    row.set('cacheBytes', item.cacheBytes);
    rows.push(row);
  }
  const query: PageQuery = pageQueryOf(params);
  const total: number = rows.length;
  return pagePayload(pageSlice(rows, query), total, query);
}

class CacheOverviewHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCacheOverview(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

// ===== 批 3c：缓存写路径 3 点（见文件头契约表）=====

function intArrayOf(value: Object | null | undefined, label: string): number[] {
  if (!(value instanceof Array)) {
    throw new Error(label + ' 需要数字数组');
  }
  const arr: Object[] = value as Object[];
  const out: number[] = [];
  for (let i = 0; i < arr.length; i++) {
    if (typeof arr[i] !== 'number') {
      throw new Error(label + ' 需要数字数组');
    }
    const numberValue: number = arr[i] as number;
    if (!Number.isFinite(numberValue)) {
      throw new Error(label + ' 需要数字数组');
    }
    out.push(Math.trunc(numberValue));
  }
  return out;
}

function stringArrayOf(value: Object | null | undefined, label: string): string[] {
  if (!(value instanceof Array)) {
    throw new Error(label + ' 需要字符串数组');
  }
  const arr: Object[] = value as Object[];
  const out: string[] = [];
  for (let i = 0; i < arr.length; i++) {
    if (typeof arr[i] !== 'string') {
      throw new Error(label + ' 需要字符串数组');
    }
    out.push(arr[i] as string);
  }
  return out;
}

/** cache.deleteChapters（doc 依据 BookCacheManageScreen.ets:228-252；上游 BookCacheManageViewModel.kt:836-860 → BookHelp.delContent :978-985） */
async function runCacheDeleteChapters(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('cache.deleteChapters 需要 bookUrl');
  }
  const indexes: number[] = intArrayOf(params.get('indexes'), 'cache.deleteChapters 的 indexes');
  const payload: BusMap = new Map<string, Object | null>();
  const book: Book | null = await AppModule.bookCacheManageRepository.getBook(bookUrl);
  if (book === null) {
    payload.set('deleted', 0);
    return payload;
  }
  const infos: BookChapterCacheInfo[] =
    await AppModule.bookCacheManageRepository.getChapterCacheInfo(bookUrl);
  const maintenance: BookCacheMaintenanceRepository = AppModule.bookCacheMaintenanceRepository;
  let deleted: number = 0;
  for (let i = 0; i < indexes.length; i++) {
    const index: number = indexes[i];
    for (let j = 0; j < infos.length; j++) {
      if (infos[j].index !== index) {
        continue;
      }
      const info: BookChapterCacheInfo = infos[j];
      const chapter: BookChapter = new BookChapter();
      chapter.bookUrl = bookUrl;
      chapter.url = info.url;
      chapter.title = info.title;
      chapter.index = info.index;
      chapter.isVolume = info.isVolume;
      if (maintenance.deleteChapterContent(book, chapter)) {
        deleted++;
      }
      break;
    }
  }
  payload.set('deleted', deleted);
  return payload;
}

/** cache.clearBook（doc 依据 BookCacheManageScreen.ets:87/:201-224；上游 BookCacheManageViewModel.kt:798-809 + ClearBookCacheUseCase.kt:13-15） */
async function runCacheClearBook(params: BusMap): Promise<BusMap> {
  const bookUrl: string = paramString(params, 'bookUrl') ?? '';
  if (bookUrl === '') {
    throw new Error('cache.clearBook 需要 bookUrl');
  }
  const payload: BusMap = new Map<string, Object | null>();
  // 上游 deleteBookCache 先 CacheBook.removeAwait 再 clearBookCacheUseCase.execute；
  // 本端 CacheBook.remove 是同步替身（无等待运行中任务取消的语义，见 PR 缺口）。
  CacheBook.remove(bookUrl);
  const book: Book | null = await AppModule.bookCacheManageRepository.getBook(bookUrl);
  if (book === null) {
    payload.set('bytes', 0);
    return payload;
  }
  const bytes: number = AppModule.bookCacheMaintenanceRepository.bookCacheBytes(book);
  const useCase: ClearBookCacheUseCase = new ClearBookCacheUseCase(AppModule.bookCacheCleanupRepository);
  const cleared: string | null = await useCase.execute(bookUrl);
  payload.set('bytes', cleared === null ? 0 : bytes);
  return payload;
}

function orphanGroupRow(group: OrphanedChapterGroup): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('bookUrl', group.bookUrl);
  row.set('bookName', group.bookName);
  row.set('entryNames', group.entryNames);
  row.set('bytes', group.bytes);
  row.set('containsImages', group.containsImages);
  return row;
}

function recountTargetRow(target: WordCountRecountTarget): BusMap {
  const row: BusMap = new Map<string, Object | null>();
  row.set('bookUrl', target.bookUrl);
  row.set('bookName', target.bookName);
  row.set('recountableChapters', target.recountableChapters);
  row.set('unsolvedChapters', target.unsolvedChapters);
  return row;
}

/** cache.maintenance.run（doc 依据 CacheMaintenanceScreen.ets:33/:73；上游 CacheMaintenanceViewModel.kt 三动作 + BookCacheMaintenanceRepository.kt 四方法） */
async function runCacheMaintenanceRun(params: BusMap): Promise<BusMap> {
  const action: string = paramString(params, 'action') ?? '';
  if (action === '') {
    throw new Error('cache.maintenance.run 需要 action');
  }
  const repo: BookCacheMaintenanceRepository = AppModule.bookCacheMaintenanceRepository;
  const wrapper: BusMap = new Map<string, Object | null>();
  const result: BusMap = new Map<string, Object | null>();
  if (action === 'scanOrphans') {
    const groups: OrphanedChapterGroup[] = await repo.scanOrphanedChapters();
    const rows: Array<Object> = [];
    for (let i = 0; i < groups.length; i++) {
      rows.push(orphanGroupRow(groups[i]));
    }
    const query: PageQuery = pageQueryOf(params);
    const total: number = rows.length;
    const page: BusMap = pagePayload(pageSlice(rows, query), total, query);
    page.set('action', action);
    wrapper.set('result', page);
    return wrapper;
  }
  if (action === 'deleteOrphans') {
    const bookUrl: string = paramString(params, 'bookUrl') ?? '';
    if (bookUrl === '') {
      throw new Error('cache.maintenance.run(deleteOrphans) 需要 bookUrl');
    }
    const entryNames: string[] =
      stringArrayOf(params.get('entryNames'), 'cache.maintenance.run(deleteOrphans) 的 entryNames');
    const names: Set<string> = new Set<string>();
    for (let i = 0; i < entryNames.length; i++) {
      names.add(entryNames[i]);
    }
    const deleted: DeletedChapterCache = await repo.deleteOrphanedChapters(bookUrl, names);
    result.set('action', action);
    result.set('deletedEntries', deleted.deletedEntries);
    result.set('freedBytes', deleted.freedBytes);
    result.set('skippedBooks', deleted.skippedBooks);
    wrapper.set('result', result);
    return wrapper;
  }
  if (action === 'scanRecountTargets') {
    const targets: WordCountRecountTarget[] = await repo.scanRecountTargets();
    const rows: Array<Object> = [];
    for (let i = 0; i < targets.length; i++) {
      rows.push(recountTargetRow(targets[i]));
    }
    const query: PageQuery = pageQueryOf(params);
    const total: number = rows.length;
    const page: BusMap = pagePayload(pageSlice(rows, query), total, query);
    page.set('action', action);
    wrapper.set('result', page);
    return wrapper;
  }
  if (action === 'recountWordCounts') {
    const bookUrls: string[] =
      stringArrayOf(params.get('bookUrls'), 'cache.maintenance.run(recountWordCounts) 的 bookUrls');
    const urls: Set<string> = new Set<string>();
    for (let i = 0; i < bookUrls.length; i++) {
      urls.add(bookUrls[i]);
    }
    const outcome: RecountOutcome = await repo.recountWordCounts(urls);
    result.set('action', action);
    result.set('updatedChapters', outcome.updatedChapters);
    result.set('updatedBooks', outcome.updatedBooks);
    result.set('skippedChapters', outcome.skippedChapters);
    wrapper.set('result', result);
    return wrapper;
  }
  throw new Error('cache.maintenance.run 不支持的 action：' + action
    + '（应为 scanOrphans/deleteOrphans/scanRecountTargets/recountWordCounts）');
}

class CacheDeleteChaptersHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCacheDeleteChapters(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CacheClearBookHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCacheClearBook(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class CacheMaintenanceRunHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runCacheMaintenanceRun(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function cacheMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'cache.chapters', params: 'bookUrl:string, limit:int?, cursor:string?', returns: 'object(items:BookChapterCacheInfo[],total,nextCursor)', handler: new CacheChaptersHandler() },
    { name: 'cache.overview', params: 'filter:object?, limit:int?, cursor:string?', returns: 'object(items:object(bookUrl,name,chapterCount,cacheBytes)[],total,nextCursor)', handler: new CacheOverviewHandler() },
    { name: 'cache.deleteChapters', params: 'bookUrl:string, indexes:number[]', returns: 'object(deleted)', handler: new CacheDeleteChaptersHandler() },
    { name: 'cache.clearBook', params: 'bookUrl:string', returns: 'object(bytes)', handler: new CacheClearBookHandler() },
    { name: 'cache.maintenance.run', params: 'action:string, bookUrl:string?, entryNames:string[], bookUrls:string[], limit:int?, cursor:string?', returns: 'object(result)', handler: new CacheMaintenanceRunHandler() }
  ];
}
