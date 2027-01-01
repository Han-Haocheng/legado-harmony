/*
 * methods/DebugMethods.ets —— 调试接口 / 书源调试 3 点（issue #571 批 2，b 类组合/计算）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §书源管理/编辑/调试 + §文件管理 / 调试接口 / 关于）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `debug.book.stop` | `sessionId:string` | `{stopped:boolean}` | `Debug.session()` + `Debug.cancelSession(session)`（同 `ui/book/source/debug/BookSourceDebugScreen.ets:162-176` 的 `session.cancel()`） | `ui/book/source/debug/BookSourceDebugViewModel.kt:101-103`（stop → `session?.cancel()`；start 旧会话取消见 `:89`）+ `model/Debug.kt:94-100`（cancel：非当前会话直接忽略）+ `model/Debug.kt:435`（`Session.cancel()`） |
 * | `debug.book.reset` | 无 | `{cleared:number}` | 取 `Debug.eventsSnapshot()` 条数后 `Debug.reset()`（同 `BookSourceDebugScreen.ets:178-182` 的「清条目 + Debug.reset」缓冲半边） | `ui/book/source/debug/BookSourceDebugViewModel.kt:45`（Clear → entries 置空）+ `model/Debug.kt:85-91`（replaceSession 重置 startTime）；`Debug.reset()` 为平台补充（`model/Debug.ets:288-292`，上游无同名方法） |
 * | `debug.stats` | 无 | `{books,bookSources,rssSources,bookmarks,markings,durChapterCount}` | 六处计数组合（同 `ui/debug/DebugInterfaceScreen.ets:230-274`）：`AppModule.book.flowAllBookShelfCount()` / `AppModule.bookSourceDao.allCount()` / `AppModule.rssSources.flowAll()` / `AppModule.bookmarks.flowAll()` / `AppModule.markings.getAll()` / `AppModule.book.flowAll()` 首本的 `AppModule.chapters.getChapterCount()` | 各计数上游声明：`data/dao/BookDao.kt:929`（flowAllBookShelfCount）、`data/dao/BookSourceDao.kt:284`（allCount）、`data/dao/RssSourceDao.kt:34`（flowAll）、`data/dao/BookmarkDao.kt:19`（flowAll）、`data/dao/BookMarkingDao.kt:15-18`（all）、`data/dao/BookChapterDao.kt:40`（getChapterCount）；`ui/debug/DebugInterfaceScreen.ets` 为鸿蒙独有调试页（上游无对应 Screen） |
 *
 * 口径：
 *   - `debug.book.stop`：`sessionId` 是 `DebugSession.id` 的十进制整数串；仅当当前活跃会话 id 匹配才
 *     `Debug.cancelSession` 并返回 `stopped=true`；无活跃会话或 id 不匹配（含已终止）返回 `stopped=false`
 *     （同上游「非当前会话直接忽略」，不报错）。空串/非整数 sessionId fail-closed 抛错。
 *   - `debug.book.reset`：只清 `Debug` 环形事件缓冲并重置计时起点，不取消正在跑的会话（同屏幕 Clear 注释
 *     「不影响正在跑的任务」）；`cleared` = 清掉前的缓冲条数（整数）。
 *   - `debug.stats`：六项计数各走既有唯一 DAO/仓储方法；任一查询抛错整体走 err 信封（不静默填 0）。
 *     `durChapterCount` 取 `AppModule.book.flowAll()` 首本（同屏幕 `all[0]` 的「当前书」）；
 *     书架为空时 `durChapterCount=0`。
 */

import { AppModule } from '../../di/AppModule';
import { Book } from '../../data/entities/Book';
import { Debug, DebugSession } from '../../model/Debug';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramString } from '../BusSpec';

async function runDebugBookStop(params: BusMap): Promise<BusMap> {
  const raw: string = paramString(params, 'sessionId') ?? '';
  if (raw === '') {
    throw new Error('debug.book.stop 需要 sessionId');
  }
  const id: number = Number(raw);
  if (Number.isNaN(id) || Math.floor(id) !== id) {
    throw new Error('debug.book.stop sessionId 非法（需十进制整数串）：' + raw);
  }
  const active: DebugSession | null = Debug.session();
  const stopped: boolean = active !== null && active.id === id;
  if (stopped && active !== null) {
    Debug.cancelSession(active);
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('stopped', stopped);
  return payload;
}

async function runDebugBookReset(): Promise<BusMap> {
  const cleared: number = Debug.eventsSnapshot().length;
  Debug.reset();
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('cleared', cleared);
  return payload;
}

async function runDebugStats(): Promise<BusMap> {
  const books: number = await AppModule.book.flowAllBookShelfCount();
  const bookSources: number = await AppModule.bookSourceDao.allCount();
  const rssSources: number = (await AppModule.rssSources.flowAll()).length;
  const bookmarks: number = (await AppModule.bookmarks.flowAll()).length;
  const markings: number = (await AppModule.markings.getAll()).length;
  let durChapterCount: number = 0;
  const all: Book[] = await AppModule.book.flowAll();
  if (all.length > 0) {
    durChapterCount = await AppModule.chapters.getChapterCount(all[0].bookUrl);
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('books', books);
  payload.set('bookSources', bookSources);
  payload.set('rssSources', rssSources);
  payload.set('bookmarks', bookmarks);
  payload.set('markings', markings);
  payload.set('durChapterCount', durChapterCount);
  return payload;
}

class DebugBookStopHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runDebugBookStop(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class DebugBookResetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runDebugBookReset().then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class DebugStatsHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runDebugStats().then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

/** 注册表字面量（唯一真源；生成器解析本数组） */
export function debugMethodSpecs(): BusMethodSpec[] {
  return [
    { name: 'debug.book.stop', params: 'sessionId:string', returns: 'object(stopped)', handler: new DebugBookStopHandler() },
    { name: 'debug.book.reset', params: '', returns: 'object(cleared)', handler: new DebugBookResetHandler() },
    { name: 'debug.stats', params: '', returns: 'object(books,bookSources,rssSources,bookmarks,markings,durChapterCount)', handler: new DebugStatsHandler() }
  ];
}
