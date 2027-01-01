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
 */

import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { BookChapterCacheInfo } from '../../data/model/BookChapterCacheInfo';
import { BookCacheMaintenanceRepository } from '../../data/repository/BookCacheMaintenanceRepository';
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

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function cacheMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'cache.chapters', params: 'bookUrl:string, limit:int?, cursor:string?', returns: 'object(items:BookChapterCacheInfo[],total,nextCursor)', handler: new CacheChaptersHandler() },
    { name: 'cache.overview', params: 'filter:object?, limit:int?, cursor:string?', returns: 'object(items:object(bookUrl,name,chapterCount,cacheBytes)[],total,nextCursor)', handler: new CacheOverviewHandler() }
  ];
}
