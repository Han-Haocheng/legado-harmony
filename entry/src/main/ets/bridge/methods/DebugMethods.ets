/*
 * methods/DebugMethods.ets —— 调试接口 / 书源调试 4 点（issue #571 批 2 b 类 3 点 + 批 4a 会话流 1 点）。
 *
 * 契约表（上游 pin `UPSTREAM.lock` = `2e2c63c`；形状取自 `docs/flutter-contract-requirements.md` §书源管理/编辑/调试 + §文件管理 / 调试接口 / 关于）：
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `debug.book.stop` | `sessionId:string` | `{stopped:boolean}` | `Debug.session()` + `Debug.cancelSession(session)`（同 `ui/book/source/debug/BookSourceDebugScreen.ets:162-176` 的 `session.cancel()`） | `ui/book/source/debug/BookSourceDebugViewModel.kt:101-103`（stop → `session?.cancel()`；start 旧会话取消见 `:89`）+ `model/Debug.kt:94-100`（cancel：非当前会话直接忽略）+ `model/Debug.kt:435`（`Session.cancel()`） |
 * | `debug.book.reset` | 无 | `{cleared:number}` | 取 `Debug.eventsSnapshot()` 条数后 `Debug.reset()`（同 `BookSourceDebugScreen.ets:178-182` 的「清条目 + Debug.reset」缓冲半边） | `ui/book/source/debug/BookSourceDebugViewModel.kt:45`（Clear → entries 置空）+ `model/Debug.kt:85-91`（replaceSession 重置 startTime）；`Debug.reset()` 为平台补充（`model/Debug.ets:288-292`，上游无同名方法） |
 * | `debug.stats` | 无 | `{books,bookSources,rssSources,bookmarks,markings,durChapterCount}` | 六处计数组合（同 `ui/debug/DebugInterfaceScreen.ets:230-274`）：`AppModule.book.flowAllBookShelfCount()` / `AppModule.bookSourceDao.allCount()` / `AppModule.rssSources.flowAll()` / `AppModule.bookmarks.flowAll()` / `AppModule.markings.getAll()` / `AppModule.book.flowAll()` 首本的 `AppModule.chapters.getChapterCount()` | 各计数上游声明：`data/dao/BookDao.kt:929`（flowAllBookShelfCount）、`data/dao/BookSourceDao.kt:284`（allCount）、`data/dao/RssSourceDao.kt:34`（flowAll）、`data/dao/BookmarkDao.kt:19`（flowAll）、`data/dao/BookMarkingDao.kt:15-18`（all）、`data/dao/BookChapterDao.kt:40`（getChapterCount）；`ui/debug/DebugInterfaceScreen.ets` 为鸿蒙独有调试页（上游无对应 Screen） |
 *
 * ===== 批 4a 会话流 1 点（issue #571；事件 topic `debug.event`）=====
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `debug.book.start` | `sourceUrl:string, key:string, type?:string(absUrl/::/++/--)` | `{sessionId}`（RPC 快返；事件走 `debug.event`） | `Debug.startDebugBook(new CoroutineScope('busDebugBook'), bookSource, key)`（同 `ui/book/source/debug/BookSourceDebugScreen.ets:105-123` 的 start 面）+ `DebugSession.subscribe` 事件流（`:124-126`） | `ui/book/source/debug/BookSourceDebugViewModel.kt:91-99`（target → key 前缀：搜索=query / 探索=`发现::query` / 详情=query / 目录=`++query` / 正文=`--query`）+ `model/Debug.kt:129`（startDebug 按 absUrl/::/++/-- 分派） |
 *
 * 批 4a 口径：
 *   - `type` 映射（对齐 BookSourceDebugScreen.keyOf 的既有 key 前缀约定）：缺省 / `search` → key 原样（Debug 内部按内容分派，纯关键字即搜索）；
 *     `absUrl` → key 原样（详情页绝对地址，Debug 按 `startsWith('http')` 分派）；`::` → `explore::` + key（发现）；
 *     `++` → `++` + key（目录，已带前缀不重复）；`--` → `--` + key（正文，已带前缀不重复）；其它值 fail-closed 抛错。
 *   - `sourceUrl` 取 `AppModule.bookSourceDao.getBookSource(sourceUrl)`（同屏幕 `:104`），不存在抛错；`key` 去空白后非空。
 *   - 事件帧 `debug.event`：payload `{sessionId, kind, payload:{message,timestamp,elapsedMillis}}`（kind = DebugEventKind，键与 `model/Debug.ets:56-68` 一致）；
 *     `sessionId` 字符串与 RPC 返回值同形。start 期间（订阅前）已入缓冲的事件在 RPC 回包后按原顺序补发（快照 = 调用前后
 *     `Debug.eventsSnapshot()` 的增量，同屏幕 `:117-125`）；订阅后、补发前到达的事件先入 backlog，补发完再排空，不丢不重。
 *   - 终帧：`DebugEventKind.Error` / `Completed` 对应的帧 frame.done=true（Error 时 frame.error=event.message，Completed 为 null）；
 *     其余帧 frame.done=false、frame.error=null。`debug.book.stop` 命中并取消当前会话时补发一帧终帧
 *     （payload.kind='Completed'、payload.payload.message='已停止'，frame.done=true、frame.error=null；这是桥补充的终帧，不是 Debug.emit 事件）。
 *     新 `debug.book.start` 替换旧会话时，旧 run 也会补发终帧（message='会话被新的调试替换'，error=null）后再启动新会话。
 *     本批不新增 stop 辅助方法（停止仍走既有 `debug.book.stop`）。
 *
 * ===== #785-c（#599 剩余 B1；issue #790）：RSS 调试会话 3 点（复用 `debug.event`，不新增 topic）=====
 * | 方法 | 入参 | 出参 | canonical | 上游依据（文件:行） |
 * |---|---|---|---|---|
 * | `debug.rss.start` | `sourceUrl:string, key:string?` | `{sessionId}`（RPC 快返；事件走 `debug.event`） | `key` 缺省/去空白为空 → `Debug.startDebugRss(scope, rssSource)`（列表页整页解析，同 `RssSourceDebugScreen.ets:99-124`）；`key` 非空 → `Debug.startDebugRssWithKey(scope, rssSource, key)`（按 key 解析，同 `RssSourceDebugScreen.ets:126-155`） | `model/Debug.kt:105`（startDebug(scope, rssSource)）+ `model/Debug.kt:139`（startDebug(scope, rssSource, key)）+ `ui/rss/source/debug/RssSourceDebugViewModel.kt:60-70`（start；Sort→`分类::query` 前缀由调用方拼 key） |
 * | `debug.rss.stop` | `sessionId:string` | `{stopped:boolean}` | `Debug.cancelSession(session)`（同 `RssSourceDebugScreen.ets:177-191` 的 stop） | `ui/rss/source/debug/RssSourceDebugViewModel.kt:75-77`（stop → session?.cancel()）+ `model/Debug.kt:94-100`（cancel：非当前会话直接忽略）+ `model/Debug.kt:435`（`Session.cancel()`） |
 * | `debug.rss.reset` | 无 | `{cleared:number}` | 取 `Debug.eventsSnapshot()` 条数后 `Debug.reset()`（同 `RssSourceDebugScreen.ets:193-197` 的 clear 缓冲半边） | `ui/book/source/debug/BookSourceDebugViewModel.kt:45`（Clear → entries 置空）+ `model/Debug.kt:85-91`（replaceSession 重置 startTime）；`Debug.reset()` 为平台补充（`model/Debug.ets:288-292`，上游无同名方法） |
 *
 * #790 口径（事件复用 `debug.event`）：
 *   - 事件 topic 复用 `debug.event`，帧 payload 仍为 `{sessionId, kind, payload:{message,timestamp,elapsedMillis}}`。
 *     `Debug` 全局同一时刻只有一个活跃会话（`replaceSession` 关闭旧会话），`start` 回包已带 `sessionId`，
 *     Flutter 按 `sessionId` 过滤即可区分会话，不需要会话类型标签；book/rss 共用同一个下行桥
 *     （初始快照补发 / backlog / stop 终帧 / 被新 start 替换终帧语义完全相同）。
 *   - `debug.rss.start`：`sourceUrl` 走 `AppModule.rssSources.getByKey(sourceUrl)`（同屏幕 `:83`），不存在抛错；
 *     `key` 去空白后为空 = 列表页整页解析，非空 = 按 key 解析（`@js:` / `分类::url` / 绝对地址 / 关键字分派全交给 `Debug`，桥不重写）。
 *   - `debug.rss.stop` / `debug.rss.reset` 与 `debug.book.stop` / `debug.book.reset` 同语义（共享实现）：
 *     stop 仅当前活跃会话 id 匹配才取消并补 Completed 终帧；reset 只清 `Debug` 环形缓冲并重置计时起点，不取消活跃会话。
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
import { BookSource } from '../../data/entities/BookSource';
import { RssSource } from '../../data/entities/RssSource';
import { CoroutineScope } from '../../model/webBook/WebBook';
import { Debug, DebugEvent, DebugEventKind, DebugSession } from '../../model/Debug';
import { arktsCodeOf, BusErrorFn, BusHandler, BusMap, BusMethodSpec, BusOkFn,
  errorMessageOf, paramString } from '../BusSpec';
import { BusSubscriptions, DEBUG_EVENT_TOPIC } from '../BusSubscriptions';

async function runDebugSessionStop(method: string, params: BusMap): Promise<BusMap> {
  const raw: string = paramString(params, 'sessionId') ?? '';
  if (raw === '') {
    throw new Error(method + ' 需要 sessionId');
  }
  const id: number = Number(raw);
  if (Number.isNaN(id) || Math.floor(id) !== id) {
    throw new Error(method + ' sessionId 非法（需十进制整数串）：' + raw);
  }
  const active: DebugSession | null = Debug.session();
  const stopped: boolean = active !== null && active.id === id;
  if (stopped && active !== null) {
    Debug.cancelSession(active);
    DebugEventBridge.publishStopped(active.id);
  }
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('stopped', stopped);
  return payload;
}

async function runDebugBookStop(params: BusMap): Promise<BusMap> {
  return runDebugSessionStop('debug.book.stop', params);
}

async function runDebugRssStop(params: BusMap): Promise<BusMap> {
  return runDebugSessionStop('debug.rss.stop', params);
}

async function runDebugResetOutcome(): Promise<BusMap> {
  const cleared: number = Debug.eventsSnapshot().length;
  Debug.reset();
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('cleared', cleared);
  return payload;
}

async function runDebugBookReset(): Promise<BusMap> {
  return runDebugResetOutcome();
}

async function runDebugRssReset(): Promise<BusMap> {
  return runDebugResetOutcome();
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

// ===== 批 4a：debug.book.start 会话流（debug.event）=====

/** start 的结果：RPC 回包 payload + 订阅前已产生的事件快照（等 RPC 回包后再补发） */
class DebugStartOutcome {
  readonly payload: BusMap;
  readonly sessionId: number;
  readonly snapshot: DebugEvent[];

  constructor(payload: BusMap, sessionId: number, snapshot: DebugEvent[]) {
    this.payload = payload;
    this.sessionId = sessionId;
    this.snapshot = snapshot;
  }
}

class DebugRunState {
  readonly startedAt: number;
  /** 初始快照补发前：订阅期间到达的事件先入 backlog，避免乱序 */
  ready: boolean = false;
  terminal: boolean = false;
  backlog: DebugEvent[] = [];

  constructor(startedAt: number) {
    this.startedAt = startedAt;
  }
}

/** debug.event payload：{sessionId, kind, payload:{message,timestamp,elapsedMillis}} */
function debugEventPayload(sessionId: number, kind: string, message: string, timestamp: number,
  elapsedMillis: number): BusMap {
  const body: BusMap = new Map<string, Object | null>();
  body.set('message', message);
  body.set('timestamp', timestamp);
  body.set('elapsedMillis', elapsedMillis);
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('sessionId', sessionId.toString());
  payload.set('kind', kind);
  payload.set('payload', body);
  return payload;
}

/** debug.event 下行桥：跟踪被桥观察的调试会话，负责终帧 / 停止终帧 / 被替换终帧 */
class DebugEventBridge {
  private static runs: Map<number, DebugRunState> = new Map<number, DebugRunState>();

  static track(sessionId: number, state: DebugRunState): void {
    DebugEventBridge.runs.set(sessionId, state);
  }

  /** 新 start 之前：旧会话即将被 Debug.replaceSession 关闭，先给仍在观察的旧 run 补终帧（不误报失败） */
  static terminatePrevious(): void {
    const ids: number[] = [];
    DebugEventBridge.runs.forEach((_state: DebugRunState, id: number): void => {
      ids.push(id);
    });
    for (let i = 0; i < ids.length; i++) {
      const id: number = ids[i];
      const state: DebugRunState | undefined = DebugEventBridge.runs.get(id);
      if (state === undefined) {
        continue;
      }
      DebugEventBridge.runs.delete(id);
      if (state.terminal) {
        continue;
      }
      state.terminal = true;
      const now: number = Date.now();
      const payload: BusMap = debugEventPayload(id, 'Completed', '会话被新的调试替换', now,
        now - state.startedAt);
      BusSubscriptions.publishTopic(DEBUG_EVENT_TOPIC, payload, true, null);
    }
  }

  /** 会话 listener：ready 前入 backlog，ready 后立即下行 */
  static handle(sessionId: number, event: DebugEvent): void {
    const state: DebugRunState | undefined = DebugEventBridge.runs.get(sessionId);
    if (state === undefined || state.terminal) {
      return;
    }
    if (!state.ready) {
      state.backlog.push(event);
      return;
    }
    DebugEventBridge.publish(sessionId, state, event);
  }

  /** RPC 回包之后调用：先补发初始快照，再排空 backlog（同一会话、原顺序、不丢不重） */
  static flushInitial(sessionId: number, snapshot: DebugEvent[]): void {
    const state: DebugRunState | undefined = DebugEventBridge.runs.get(sessionId);
    if (state === undefined || state.terminal) {
      return;
    }
    for (let i = 0; i < snapshot.length; i++) {
      if (state.terminal) {
        break;
      }
      DebugEventBridge.publish(sessionId, state, snapshot[i]);
    }
    state.ready = true;
    const backlog: DebugEvent[] = state.backlog;
    state.backlog = [];
    for (let i = 0; i < backlog.length; i++) {
      if (state.terminal) {
        break;
      }
      DebugEventBridge.publish(sessionId, state, backlog[i]);
    }
  }

  /** debug.book.stop 命中后补终帧：payload 仍按 {sessionId, kind, payload} 形状，kind='Completed'、message='已停止' */
  static publishStopped(sessionId: number): void {
    const state: DebugRunState | undefined = DebugEventBridge.runs.get(sessionId);
    if (state === undefined) {
      return;
    }
    DebugEventBridge.runs.delete(sessionId);
    if (state.terminal) {
      return;
    }
    state.terminal = true;
    const now: number = Date.now();
    const payload: BusMap = debugEventPayload(sessionId, 'Completed', '已停止', now, now - state.startedAt);
    BusSubscriptions.publishTopic(DEBUG_EVENT_TOPIC, payload, true, null);
  }

  private static publish(sessionId: number, state: DebugRunState, event: DebugEvent): void {
    if (state.terminal) {
      return;
    }
    const payload: BusMap = debugEventPayload(sessionId, event.kind, event.message, event.timestamp,
      event.elapsedMillis);
    if (DebugEventKind.isTerminal(event.kind)) {
      state.terminal = true;
      DebugEventBridge.runs.delete(sessionId);
      const error: string | null = event.kind === DebugEventKind.Error ? event.message : null;
      BusSubscriptions.publishTopic(DEBUG_EVENT_TOPIC, payload, true, error);
      return;
    }
    BusSubscriptions.publishTopic(DEBUG_EVENT_TOPIC, payload, false, null);
  }
}

/** type → key 前缀（对齐 BookSourceDebugScreen.keyOf / Debug.startDebugBook 的既有分派约定） */
function mapDebugKey(type: string, key: string): string {
  if (type === '' || type === 'search') {
    return key;
  }
  if (type === 'absUrl') {
    return key;
  }
  if (type === '::') {
    return 'explore::' + key;
  }
  if (type === '++') {
    return key.startsWith('++') ? key : '++' + key;
  }
  if (type === '--') {
    return key.startsWith('--') ? key : '--' + key;
  }
  throw new Error('debug.book.start type 非法：' + type + '（允许 absUrl / :: / ++ / --，缺省为搜索）');
}

/** 会话流通用启动：旧会话补终帧 → 起新会话 → 订阅 → 取初始事件快照（book / rss 共用） */
function startDebugSessionRun(startSession: () => DebugSession): DebugStartOutcome {
  DebugEventBridge.terminatePrevious();
  const beforeCount: number = Debug.eventsSnapshot().length;
  const session: DebugSession = startSession();
  const startedAt: number = Date.now();
  DebugEventBridge.track(session.id, new DebugRunState(startedAt));
  session.subscribe((event: DebugEvent): void => {
    DebugEventBridge.handle(session.id, event);
  });
  const all: DebugEvent[] = Debug.eventsSnapshot();
  const snapshot: DebugEvent[] = all.length > beforeCount ? all.slice(beforeCount) : [];
  const payload: BusMap = new Map<string, Object | null>();
  payload.set('sessionId', session.id.toString());
  return new DebugStartOutcome(payload, session.id, snapshot);
}

function startDebugRun(source: BookSource, key: string, type: string): DebugStartOutcome {
  const mappedKey: string = mapDebugKey(type, key);
  return startDebugSessionRun((): DebugSession => {
    const scope: CoroutineScope = new CoroutineScope('busDebugBook');
    return Debug.startDebugBook(scope, source, mappedKey);
  });
}

/** RSS 调试会话启动：key 为空走列表页整页解析，非空走按 key 解析（分派交给 Debug） */
function startDebugRssRun(source: RssSource, key: string): DebugStartOutcome {
  return startDebugSessionRun((): DebugSession => {
    const scope: CoroutineScope = new CoroutineScope('busDebugRss');
    if (key === '') {
      return Debug.startDebugRss(scope, source);
    }
    return Debug.startDebugRssWithKey(scope, source, key);
  });
}

async function runDebugBookStart(params: BusMap): Promise<DebugStartOutcome> {
  const sourceUrl: string = (paramString(params, 'sourceUrl') ?? '').trim();
  if (sourceUrl === '') {
    throw new Error('debug.book.start 需要 sourceUrl');
  }
  const key: string = (paramString(params, 'key') ?? '').trim();
  if (key === '') {
    throw new Error('debug.book.start 需要 key');
  }
  const type: string = paramString(params, 'type') ?? '';
  if (type !== '' && type !== 'search' && type !== 'absUrl' && type !== '::' && type !== '++' && type !== '--') {
    throw new Error('debug.book.start type 非法：' + type + '（允许 absUrl / :: / ++ / --，缺省为搜索）');
  }
  const source: BookSource | null = await AppModule.bookSourceDao.getBookSource(sourceUrl);
  if (source === null) {
    throw new Error('找不到书源：' + sourceUrl);
  }
  return startDebugRun(source, key, type);
}

async function runDebugRssStart(params: BusMap): Promise<DebugStartOutcome> {
  const sourceUrl: string = (paramString(params, 'sourceUrl') ?? '').trim();
  if (sourceUrl === '') {
    throw new Error('debug.rss.start 需要 sourceUrl');
  }
  const key: string = (paramString(params, 'key') ?? '').trim();
  const source: RssSource | null = await AppModule.rssSources.getByKey(sourceUrl);
  if (source === null) {
    throw new Error('找不到 RSS 源：' + sourceUrl);
  }
  return startDebugRssRun(source, key);
}

class DebugBookStartHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runDebugBookStart(params).then((outcome: DebugStartOutcome): void => {
      ok(outcome.payload);
      // RPC 回包先发，初始事件快照后补：保证 Dart 拿到 sessionId 再收该会话的事件
      DebugEventBridge.flushInitial(outcome.sessionId, outcome.snapshot);
    }).catch((error: Object): void => {
      err(arktsCodeOf(error), errorMessageOf(error), null);
    });
  }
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

class DebugRssStartHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runDebugRssStart(params).then((outcome: DebugStartOutcome): void => {
      ok(outcome.payload);
      // RPC 回包先发，初始事件快照后补：保证 Dart 拿到 sessionId 再收该会话的事件
      DebugEventBridge.flushInitial(outcome.sessionId, outcome.snapshot);
    }).catch((error: Object): void => {
      err(arktsCodeOf(error), errorMessageOf(error), null);
    });
  }
}

class DebugRssStopHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runDebugRssStop(params).then((payload: BusMap): void => { ok(payload); })
      .catch((error: Object): void => { err(arktsCodeOf(error), errorMessageOf(error), null); });
  }
}

class DebugRssResetHandler implements BusHandler {
  invoke(params: BusMap, ok: BusOkFn, err: BusErrorFn): void {
    runDebugRssReset().then((payload: BusMap): void => { ok(payload); })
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
    { name: 'debug.book.start', params: 'sourceUrl:string, key:string, type:string?', returns: 'object(sessionId)', handler: new DebugBookStartHandler() },
    { name: 'debug.book.stop', params: 'sessionId:string', returns: 'object(stopped)', handler: new DebugBookStopHandler() },
    { name: 'debug.book.reset', params: '', returns: 'object(cleared)', handler: new DebugBookResetHandler() },
    { name: 'debug.rss.start', params: 'sourceUrl:string, key:string?', returns: 'object(sessionId)', handler: new DebugRssStartHandler() },
    { name: 'debug.rss.stop', params: 'sessionId:string', returns: 'object(stopped)', handler: new DebugRssStopHandler() },
    { name: 'debug.rss.reset', params: '', returns: 'object(cleared)', handler: new DebugRssResetHandler() },
    { name: 'debug.stats', params: '', returns: 'object(books,bookSources,rssSources,bookmarks,markings,durChapterCount)', handler: new DebugStatsHandler() }
  ];
}
