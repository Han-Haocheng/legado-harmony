/*
 * methods/BackupMethods.ets —— 设置子页 / 备份 1 点（issue #571 批 1c，a 类纯投影）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §设置子页 / 备份）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `bookmark.list` | `limit?,cursor?` | `{items:[Bookmark],total,nextCursor}` | `AppModule.bookmarks.flowAll()`（同 `ui/main/routes/BackupRouteScreen.ets:48` 导出备份读书签；DAO 面与上游 `BookmarkRepository.flowAll` 同源） | `data/repository/BookmarkRepository.kt:14`（flowAll）+ `data/dao/BookmarkDao.kt:18-19`（ORDER BY bookName, bookAuthor, chapterIndex, chapterPos）+ `data/entities/Bookmark.kt:15-29` |
 *
 * 纯投影：只读书签表，不写任何数据。行投影为 Bookmark 全字段（9 字段）。
 */

import { AppModule } from '../../di/AppModule';
import { Bookmark } from '../../data/entities/Bookmark';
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

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function backupMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'bookmark.list', params: 'limit:int?, cursor:string?', returns: 'object(items:Bookmark[],total,nextCursor)', handler: new BookmarkListHandler() }
  ];
}
