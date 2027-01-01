/*
 * methods/CacheMethods.ets —— 缓存管理 1 点（issue #571 批 1c，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §缓存管理）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `cache.chapters` | `bookUrl:string, limit?,cursor?` | `{items:[{url,title,isVolume,index}],total,nextCursor}` | `AppModule.bookCacheManageRepository.getChapterCacheInfo(bookUrl)`（同 `ui/book/cache/manage/BookCacheManageScreen.ets:180` 展开书目读章缓存） | `data/repository/BookCacheManageRepository.kt:41-44`（getChapterCacheInfo）+ `data/dao/BookChapterDao.kt:24-25`（getChapterCacheInfoList，四列投影 ORDER BY `index`）+ `data/model/BookChapterCacheInfo.kt:3-8` |
 *
 * 纯投影：只读章节目录四列投影，不写任何数据。本端 DAO 对应方法改名 `getChapterCacheInfoListForBook`
 * （见 `data/repository/BookCacheManageRepositoryImpl.ets:57-64` 的 1:1 说明）。
 */

import { AppModule } from '../../di/AppModule';
import { BookChapterCacheInfo } from '../../data/model/BookChapterCacheInfo';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramString } from '../BusSpec';
import { pagePayload, pageQueryOf, pageSlice, PageQuery } from '../BusPage';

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

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function cacheMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'cache.chapters', params: 'bookUrl:string, limit:int?, cursor:string?', returns: 'object(items:BookChapterCacheInfo[],total,nextCursor)', handler: new CacheChaptersHandler() }
  ];
}
