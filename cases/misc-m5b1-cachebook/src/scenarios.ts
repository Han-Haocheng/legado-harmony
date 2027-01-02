// cases/misc-m5b1-cachebook/src/scenarios.ts —— 其余逻辑根批 M-5b-1（#757）重放：
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品真身 .ets 转 .ts
// （model/CacheBook + service/CacheBookService + model/cache 4 件 + constant 3 件；
//  边界 import 由 prepare 映射到 __stubs/*）。
// 虚拟时钟/定时器约定与 Kotlin TestScheduler 一致：BASE_TIME=1767225600000；每场景 reset 时
// now=max(now,BASE)+1000；advance(ms) 逐任务推进；连续 64 次 Date.now 读且无定时器推进 → now+=100。
process.env.TZ = 'UTC';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const ETS = resolve(CASE_DIR, '.tmp/tree/entry/src/main/ets');

// ---------------- 虚拟时钟 + 定时器 ----------------
const BASE_TIME = 1767225600000;
let vnow = BASE_TIME;
let spinReads = 0;
let timerSeq = 0;
let nextTimerId = 1;
const timers: Array<any> = [];
const realSetImmediate: any = (globalThis as any).setImmediate;

Date.now = (): number => {
  spinReads++;
  if (spinReads >= 64) {
    spinReads = 0;
    vnow += 100;
  }
  return vnow;
};

(globalThis as any).setTimeout = (fn: (...args: any[]) => void, ms?: number, ...args: any[]): number => {
  const id: number = nextTimerId++;
  timers.push({ id, due: vnow + Math.max(0, ms ?? 0), seq: timerSeq++, fn: (): void => { fn(...args); } });
  return id;
};
(globalThis as any).clearTimeout = (id: number): void => {
  const index: number = timers.findIndex((t: any): boolean => t.id === id);
  if (index >= 0) {
    timers.splice(index, 1);
  }
};

function drainMicrotasks(): Promise<void> {
  return new Promise<void>((resolveFn: () => void): void => {
    realSetImmediate(resolveFn);
  });
}

function clearTimers(): void {
  timers.length = 0;
}

function advanceClockOnly(delta: number): void {
  spinReads = 0;
  timerSeq = 0;
  vnow = Math.max(vnow, BASE_TIME) + delta;
}

async function advanceVirtual(ms: number): Promise<void> {
  spinReads = 0;
  const target: number = vnow + ms;
  while (true) {
    await drainMicrotasks();
    if (timers.length === 0) {
      break;
    }
    timers.sort((a: any, b: any): number => (a.due - b.due) || (a.seq - b.seq));
    const next: any = timers[0];
    if (next.due > target) {
      break;
    }
    timers.shift();
    spinReads = 0;
    if (next.due > vnow) {
      vnow = next.due;
    }
    next.fn();
  }
  await drainMicrotasks();
  vnow = target;
}

async function load(rel: string): Promise<any> {
  return await import(pathToFileURL(join(ETS, rel + '.ts')).href);
}

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) {
    if (item.scenario === name) {
      box = item;
    }
  }
  if (box === undefined) {
    box = { scenario: name, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: text });
}

async function main(): Promise<void> {
  const probeMod = await load('__stubs/probe');
  const hostMod = await load('__stubs/host');
  const entities = await load('__stubs/entities');
  const appLog = await load('__stubs/app_log');
  await load('__stubs/book_extensions');
  const webBookMod = await load('__stubs/web_book');
  const modelStub = await load('__stubs/cache_book_model');
  const modelsMod = await load('model/cache/CacheDownloadModels');
  const cacheBookMod = await load('model/CacheBook');
  const serviceMod = await load('service/CacheBookService');
  const intentActionMod = await load('constant/IntentAction');

  const record = probeMod.record;
  const resetProbe = probeMod.resetProbe;
  const flushEvents = probeMod.flushEvents;
  const CacheBook = cacheBookMod.CacheBook;
  const CacheBookService = serviceMod.CacheBookService;
  const CacheBookServiceIntent = serviceMod.CacheBookServiceIntent;
  const IntentAction = intentActionMod.IntentAction;
  const CacheDownloadRequest = modelsMod.CacheDownloadRequest;
  const ChapterSelectionRange = modelsMod.ChapterSelectionRange;
  const ChapterSelectionIndices = modelsMod.ChapterSelectionIndices;
  const ChapterSelectionSingle = modelsMod.ChapterSelectionSingle;
  modelStub.setSelectionCtors(ChapterSelectionRange, ChapterSelectionIndices, ChapterSelectionSingle);
  const Book = entities.Book;
  const BookChapter = entities.BookChapter;
  const BookSource = entities.BookSource;
  const WebBook = webBookMod.WebBook;
  const TestHost = hostMod.TestHost;
  const TestContext = hostMod.TestContext;
  const createTestDataPort = hostMod.createTestDataPort;
  void appLog;

  const db = {
    books: new Map<string, any>(),
    sources: new Map<string, any>(),
    chapterCounts: new Map<string, number>(),
    cacheable: [] as any[],
  };
  const gateway = { currentSettings: { cacheBookThreadCount: 8 } };
  const bookDao = {
    getBook: async (bookUrl: string): Promise<any> => db.books.get(bookUrl) ?? null,
    getCacheableBooks: async (urls: string[]): Promise<any[]> =>
      db.cacheable.filter((item: any): boolean => urls.indexOf(item.bookUrl) >= 0),
  };
  const sourceDao = {
    getBookSource: async (key: string): Promise<any> => db.sources.get(key) ?? null,
  };
  const chapterDao = {
    getChapterCount: async (bookUrl: string): Promise<number> => db.chapterCounts.get(bookUrl) ?? 0,
    insert: async (): Promise<void> => {},
  };
  const host = new TestHost();
  const dataPort = createTestDataPort(db);
  let installedContext: any = null;
  CacheBook.install((): any => bookDao, (): any => sourceDao, (): any => chapterDao,
    (): any => gateway, (): any => installedContext);
  let currentService: any = null;

  const ioContext = { name: 'Dispatchers.IO' };
  const scopeLike = { name: 'CacheBookScope' };

  function flush(s: string): void {
    for (const e of flushEvents()) {
      rec(s, e);
    }
  }

  function mapKeys(): string {
    return Array.from(CacheBook.cacheBookMap.keys()).join(',');
  }

  function explicitOrder(): string {
    return CacheBook.explicitDownloadOrder().join(',');
  }

  function pendingText(): string {
    return Array.from(CacheBook.getPendingAdmission().entries())
      .map((entry: any[]): string => entry[0] + '=' + entry[1]).join(',');
  }

  function sortedNum(setValue: Set<number>): string {
    return Array.from(setValue).sort((a: number, b: number): number => a - b).join(',');
  }

  function stateLine(bookUrl: string): string {
    const st: any = CacheBook.getDownloadState().books.get(bookUrl);
    if (st === undefined || st === null) {
      return bookUrl + ':<none>';
    }
    return bookUrl + ':waiting=' + st.waitingCount +
      ',running=[' + sortedNum(st.runningIndices) + ']' +
      ',paused=[' + sortedNum(st.pausedIndices) + ']' +
      ',failed=[' + sortedNum(st.failedIndices) + ']' +
      ',success=' + st.successCount + ',message=' +
      (st.failureMessage === null || st.failureMessage === undefined ? 'null' : st.failureMessage);
  }

  function addBook(url: string, opts: any = {}): any {
    const origin: string = opts.origin ?? 'srcA';
    const name: string = opts.name ?? ('Book-' + url);
    const tocUrl: string = opts.tocUrl ?? ('toc-' + url);
    const total: number = opts.total ?? 3;
    const chapterCount: number = opts.chapterCount ?? 3;
    const book = new Book(url, name, origin, tocUrl, total, 0, 0, '');
    db.books.set(url, book);
    db.sources.set(origin, new BookSource(origin, 'Source-' + origin));
    db.chapterCounts.set(url, chapterCount);
    return book;
  }

  function resetDb(): void {
    db.books.clear();
    db.sources.clear();
    db.chapterCounts.clear();
    db.cacheable.length = 0;
  }

  async function resetAll(): Promise<void> {
    clearTimers();
    if (currentService !== null) {
      currentService.onDestroy();
      currentService = null;
    }
    CacheBook.close(true);
    await drainMicrotasks();
    clearTimers();
    resetProbe();
    resetDb();
    WebBook.reset();
    installedContext = null;
    advanceClockOnly(1000);
  }

  async function newService(gw: any, threadCount: number = 8): Promise<any> {
    gw.currentSettings.cacheBookThreadCount = threadCount;
    const service = new CacheBookService(gw, host, dataPort);
    currentService = service;
    service.onCreate();
    await advanceVirtual(0);
    return service;
  }

  function startIntent(opts: any): any {
    const intent = new CacheBookServiceIntent(IntentAction.start);
    if (opts.bookUrl !== undefined && opts.bookUrl !== null) {
      intent.putExtra('bookUrl', opts.bookUrl);
    }
    if (opts.source !== undefined && opts.source !== null) {
      intent.putExtra('source', opts.source);
    }
    if (opts.start !== undefined && opts.start !== null) {
      intent.putExtra('start', opts.start);
    }
    if (opts.end !== undefined && opts.end !== null) {
      intent.putExtra('end', opts.end);
    }
    if (opts.indices !== undefined && opts.indices !== null) {
      intent.putExtra('indices', opts.indices);
    }
    return intent;
  }

  async function addBookAndGet(url: string): Promise<any> {
    addBook(url, { chapterCount: 1 });
    return await CacheBook.getOrCreateByUrl(url);
  }

  function flagsText(): string {
    return CacheBook.isGloballyPaused + ',' + CacheBook.hasPausedDownloads + ',' +
      CacheBook.hasQueuedDownloads + ',' + CacheBook.isRun;
  }

  // ---------------- s01 ----------------
  {
    const s = 's01_service_intent_rebuild';
    await resetAll();
    addBook('bookA', { chapterCount: 2 });
    addBook('bookB', { chapterCount: 1 });
    addBook('bookC', { chapterCount: 0 });
    addBook('bookD', { chapterCount: 0 });
    const svc = await newService(gateway);
    flush(s);
    record('r1=' + svc.onStartCommand(new CacheBookServiceIntent(IntentAction.start), 0, 1));
    await advanceVirtual(0);
    flush(s);
    record('r2=' + svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Batch', indices: [3, 1] }), 0, 2));
    await advanceVirtual(0);
    flush(s);
    record('r3=' + svc.onStartCommand(startIntent({ bookUrl: 'bookB', source: 'ReadPreload', start: 2, end: 4 }), 0, 3));
    await advanceVirtual(0);
    flush(s);
    record('r4=' + svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Unknown' }), 0, 4));
    await advanceVirtual(0);
    flush(s);
    record('r5=' + svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Manual', start: 5, end: 2 }), 0, 5));
    await advanceVirtual(0);
    flush(s);
    record('r6=' + svc.onStartCommand(startIntent({ bookUrl: 'bookB', source: 'Manual', indices: [], start: 0, end: 1 }), 0, 6));
    await advanceVirtual(0);
    flush(s);
    rec(s, 'explicitOrder=' + explicitOrder());
    rec(s, 'cacheBookMap=' + mapKeys());
    rec(s, 'summary=' + CacheBook.downloadSummary);
    rec(s, 'state.isRunning=' + CacheBook.getDownloadState().isRunning);
    rec(s, 'state.totalWaiting=' + CacheBook.getDownloadState().totalWaiting);
    rec(s, 'pending=' + pendingText());
    rec(s, 'stateA=' + stateLine('bookA'));
    flush(s);
    await advanceVirtual(1000);
    flush(s);
    rec(s, 'summaryAfter=' + CacheBook.downloadSummary);
    rec(s, 'state.totalSuccess=' + CacheBook.getDownloadState().totalSuccess);
    rec(s, 'cacheBookMapAfter=' + mapKeys());
    rec(s, 'stateA2=' + stateLine('bookA'));
    rec(s, 'stateB2=' + stateLine('bookB'));
    flush(s);
  }

  // ---------------- s02 ----------------
  {
    const s = 's02_service_stop_remove_actions';
    await resetAll();
    addBook('bookA', { chapterCount: 3 });
    addBook('bookB', { chapterCount: 2 });
    const svc = await newService(gateway);
    flush(s);
    record('startA=' + svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Manual', start: 0, end: 2 }), 0, 1));
    await advanceVirtual(0);
    flush(s);
    record('stop=' + svc.onStartCommand(new CacheBookServiceIntent(IntentAction.stop), 0, 2));
    await advanceVirtual(0);
    flush(s);
    record('startA2=' + svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Manual', start: 0, end: 2 }), 0, 3));
    await advanceVirtual(0);
    flush(s);
    const ri = new CacheBookServiceIntent(IntentAction.remove);
    ri.putExtra('bookUrl', 'bookA');
    ri.putExtra('removeRequestId', 7);
    record('removeA=' + svc.onStartCommand(ri, 0, 4));
    await advanceVirtual(0);
    rec(s, 'afterRemoveA.map=' + mapKeys());
    flush(s);
    const ri2 = new CacheBookServiceIntent(IntentAction.remove);
    ri2.putExtra('bookUrl', 'bookZ');
    record('removeZ=' + svc.onStartCommand(ri2, 0, 5));
    await advanceVirtual(0);
    flush(s);
    const ctx = new TestContext();
    ctx.deliver = (it: any): void => {
      svc.onStartCommand(it, 0, 9);
    };
    record('startA3=' + svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Manual', start: 0, end: 2 }), 0, 7));
    await advanceVirtual(0);
    installedContext = ctx;
    const rvA = await CacheBook.removeAwait('bookA');
    record('removeAwaitA=' + rvA);
    await advanceVirtual(0);
    flush(s);
    const rvZ = await CacheBook.removeAwait('bookZ');
    record('removeAwaitZ=' + rvZ);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'map=' + mapKeys());
    rec(s, 'summary=' + CacheBook.downloadSummary);
    flush(s);
  }

  // ---------------- s03 ----------------
  {
    const s = 's03_service_pause_resume_continue';
    await resetAll();
    addBook('bookA', { chapterCount: 4 });
    addBook('bookB', { chapterCount: 2 });
    const svc = await newService(gateway);
    flush(s);
    svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Manual', start: 0, end: 3 }), 0, 1);
    svc.onStartCommand(startIntent({ bookUrl: 'bookB', source: 'Manual', start: 0, end: 1 }), 0, 2);
    await advanceVirtual(0);
    flush(s);
    const pauseRv = svc.onStartCommand(new CacheBookServiceIntent(IntentAction.pause), 0, 3);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'pause=' + pauseRv);
    rec(s, 'paused.summary=' + CacheBook.downloadSummary);
    rec(s, 'paused.flags=' + flagsText());
    const resumeRv = svc.onStartCommand(new CacheBookServiceIntent(IntentAction.resume), 0, 4);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'resume=' + resumeRv);
    rec(s, 'resumed.flags=' + flagsText());
    const pause2Rv = svc.onStartCommand(new CacheBookServiceIntent(IntentAction.pause), 0, 5);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'pause2=' + pause2Rv);
    const continueRv = svc.onStartCommand(new CacheBookServiceIntent(IntentAction.continueDownload), 0, 6);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'continue=' + continueRv);
    await advanceVirtual(1000);
    flush(s);
    rec(s, 'summary2=' + CacheBook.downloadSummary);
    rec(s, 'stateA=' + stateLine('bookA'));
    rec(s, 'stateB=' + stateLine('bookB'));
    flush(s);
  }

  // ---------------- s04 ----------------
  {
    const s = 's04_cachebook_start_requests';
    await resetAll();
    addBook('bookA', { chapterCount: 3 });
    addBook('localBook', { origin: 'loc_book', chapterCount: 2 });
    addBook('bookB', { chapterCount: 2 });
    const ctx = new TestContext();
    installedContext = ctx;
    CacheBook.startRequest(new CacheDownloadRequest('bookA', new ChapterSelectionRange(0, 2)), false);
    flush(s);
    CacheBook.startRequest(new CacheDownloadRequest('bookA', new ChapterSelectionRange(0, 2)), true);
    flush(s);
    CacheBook.startRequest(new CacheDownloadRequest('bookA', new ChapterSelectionRange(5, 2)), false);
    CacheBook.startRequest(new CacheDownloadRequest('bookA', new ChapterSelectionIndices(new Set<number>())), false);
    CacheBook.startRequest(new CacheDownloadRequest('bookA', new ChapterSelectionSingle(1)), false);
    flush(s);
    CacheBook.start(db.books.get('bookA'), 0, 1);
    flush(s);
    CacheBook.startIndices(db.books.get('bookB'), [2, 1]);
    flush(s);
    CacheBook.start(db.books.get('localBook'), 0, 1);
    flush(s);
    db.cacheable.push({ bookUrl: 'localBook', isLocal: true });
    await CacheBook.startRequests([
      new CacheDownloadRequest('bookA', new ChapterSelectionRange(0, 1)),
      new CacheDownloadRequest('localBook', new ChapterSelectionRange(0, 1)),
      new CacheDownloadRequest('bookB', new ChapterSelectionIndices(new Set<number>([0]))),
    ]);
    flush(s);
    await CacheBook.startRequests([new CacheDownloadRequest('bookA', new ChapterSelectionRange(9, 1))]);
    flush(s);
  }

  // ---------------- s05 ----------------
  {
    const s = 's05_flows_pending_summary';
    await resetAll();
    addBook('bookA', { chapterCount: 3 });
    addBook('bookB', { chapterCount: 2 });
    installedContext = new TestContext();
    CacheBook.addPendingAdmissions([
      new CacheDownloadRequest('bookA', new ChapterSelectionRange(0, 2)),
      new CacheDownloadRequest('bookA', new ChapterSelectionSingle(1)),
      new CacheDownloadRequest('bookB', new ChapterSelectionIndices(new Set<number>([0, 1]))),
    ]);
    rec(s, 'pending1=' + pendingText());
    CacheBook.removePendingAdmissionRequest(new CacheDownloadRequest('bookA', new ChapterSelectionSingle(1)));
    rec(s, 'pending2=' + pendingText());
    CacheBook.removePendingAdmission('bookA');
    rec(s, 'pending3=' + pendingText());
    CacheBook.removePendingAdmission('bookX');
    CacheBook.addPendingAdmissions([new CacheDownloadRequest('bookX', new ChapterSelectionRange(5, 2))]);
    rec(s, 'pending4=' + pendingText());
    const mA = await CacheBook.getOrCreateByUrl('bookA');
    const mA2 = CacheBook.getOrCreate(db.sources.get('srcA'), db.books.get('bookA'));
    rec(s, 'sameModel=' + (mA === mA2));
    rec(s, 'map=' + mapKeys());
    CacheBook.markBookFailed('bookB', 'boom');
    rec(s, 'failedB=' + stateLine('bookB'));
    rec(s, 'errorIndicesB=' + sortedNum(CacheBook.errorIndices('bookB')));
    const d1 = CacheBook.diagnostics();
    rec(s, 'diag1=' + d1.activeBookCount + ',' + d1.waitingChapterCount + ',' + d1.runningChapterCount +
      ',' + d1.trackedChapterTaskCount + ',' + d1.loadingBookCount + ',' + d1.retryingBookCount);
    mA.addRequest(new CacheDownloadRequest('bookA', new ChapterSelectionRange(0, 2)));
    rec(s, 'summary1=' + CacheBook.downloadSummary);
    rec(s, 'counts1=' + CacheBook.totalCount + ',' + CacheBook.completedCount + ',' + CacheBook.isRun + ',' +
      CacheBook.hasQueuedDownloads + ',' + CacheBook.hasPausedDownloads + ',' + CacheBook.isGloballyPaused);
    rec(s, 'pauseA=' + CacheBook.pauseBook('bookA'));
    rec(s, 'summary2=' + CacheBook.downloadSummary);
    rec(s, 'flags2=' + CacheBook.isRun + ',' + CacheBook.hasQueuedDownloads + ',' +
      CacheBook.hasPausedDownloads + ',' + CacheBook.isGloballyPaused);
    rec(s, 'resumeA=' + CacheBook.resumeBook('bookA'));
    rec(s, 'resumeA2=' + CacheBook.resumeBook('bookA'));
    rec(s, 'summary3=' + CacheBook.downloadSummary);
    rec(s, 'removeChapter1=' + CacheBook.removeChapter('bookA', 1));
    rec(s, 'removeChapter9=' + CacheBook.removeChapter('bookA', 9));
    rec(s, 'pauseChapter3=' + CacheBook.pauseChapter('bookA', 3));
    rec(s, 'resumeChapter3=' + CacheBook.resumeChapter('bookA', 3));
    rec(s, 'resumeChapter3b=' + CacheBook.resumeChapter('bookA', 3));
    flush(s);
  }

  // ---------------- s06 ----------------
  {
    const s = 's06_coordinator_fifo_parallel';
    await resetAll();
    addBook('bookA', { chapterCount: 20 });
    addBook('bookB', { chapterCount: 4 });
    addBook('bookC', { chapterCount: 2 });
    const mA = await CacheBook.getOrCreateByUrl('bookA');
    const mB = await CacheBook.getOrCreateByUrl('bookB');
    const mC = await CacheBook.getOrCreateByUrl('bookC');
    CacheBook.ensureExplicitFifo('bookA');
    CacheBook.ensureExplicitFifo('bookB');
    mA.addRequest(new CacheDownloadRequest('bookA', new ChapterSelectionRange(0, 19)));
    mB.addRequest(new CacheDownloadRequest('bookB', new ChapterSelectionRange(0, 3)));
    mC.addRequest(new CacheDownloadRequest('bookC', new ChapterSelectionRange(0, 1)));
    rec(s, 'order=' + explicitOrder());
    rec(s, 'before=' + CacheBook.totalCount + ',' + CacheBook.isRun + ',' + CacheBook.downloadSummary);
    flush(s);
    let jobActive = true;
    const jobPromise = CacheBook.startProcessJob(ioContext);
    void jobPromise.then((): void => { jobActive = false; }, (): void => { jobActive = false; });
    await advanceVirtual(0);
    rec(s, 'jobActive=' + jobActive);
    rec(s, 'after=' + CacheBook.totalCount + ',' + CacheBook.completedCount + ',' + CacheBook.downloadSummary);
    rec(s, 'stateA=' + stateLine('bookA'));
    rec(s, 'stateB=' + stateLine('bookB'));
    rec(s, 'stateC=' + stateLine('bookC'));
    rec(s, 'map=' + mapKeys());
    flush(s);
  }

  // ---------------- s07 ----------------
  {
    const s = 's07_coordinator_wait_and_working_state';
    await resetAll();
    addBook('bookA', { chapterCount: 1 });
    const mA = await CacheBook.getOrCreateByUrl('bookA');
    mA.waitingRetry = true;
    CacheBook.ensureExplicitFifo('bookA');
    CacheBook.setWorkingState(false);
    let jobActive = true;
    const jobPromise = CacheBook.startProcessJob(ioContext);
    void jobPromise.then((): void => { jobActive = false; }, (): void => { jobActive = false; });
    await advanceVirtual(100);
    rec(s, 'atWait.active=' + jobActive);
    rec(s, 'atWait.flags=' + CacheBook.isRun + ',' + CacheBook.hasQueuedDownloads + ',' + CacheBook.downloadSummary);
    CacheBook.setWorkingState(true);
    await advanceVirtual(0);
    rec(s, 'afterResume.active=' + jobActive);
    mA.waitingRetry = false;
    await advanceVirtual(800);
    rec(s, 'after800.active=' + jobActive);
    let mB: any = await CacheBook.getOrCreateByUrl('bookB');
    if (mB === null) {
      mB = await addBookAndGet('bookB');
    }
    mB.setLoading();
    CacheBook.ensureExplicitFifo('bookB');
    let job2Active = true;
    const job2 = CacheBook.startProcessJob(ioContext);
    void job2.then((): void => { job2Active = false; }, (): void => { job2Active = false; });
    await advanceVirtual(0);
    rec(s, 'loadingJob.active=' + job2Active);
    rec(s, 'loadingDiag=' + CacheBook.diagnostics().loadingBookCount + ',' +
      CacheBook.diagnostics().waitingChapterCount);
    rec(s, 'summary=' + CacheBook.downloadSummary);
    flush(s);
  }

  // ---------------- s08 ----------------
  {
    const s = 's08_pause_resume_fifo_reposition';
    await resetAll();
    addBook('bookA', { chapterCount: 4 });
    addBook('bookB', { chapterCount: 4 });
    addBook('bookC', { chapterCount: 2 });
    const ctx = new TestContext();
    installedContext = ctx;
    const mA = await CacheBook.getOrCreateByUrl('bookA');
    const mB = await CacheBook.getOrCreateByUrl('bookB');
    const mC = await CacheBook.getOrCreateByUrl('bookC');
    CacheBook.ensureExplicitFifo('bookA');
    CacheBook.ensureExplicitFifo('bookB');
    mA.addRequest(new CacheDownloadRequest('bookA', new ChapterSelectionRange(0, 3)));
    mB.addRequest(new CacheDownloadRequest('bookB', new ChapterSelectionRange(0, 3)));
    mC.addRequest(new CacheDownloadRequest('bookC', new ChapterSelectionRange(0, 1)));
    rec(s, 'order0=' + explicitOrder());
    record('pauseBookA=' + CacheBook.pauseBook('bookA'));
    rec(s, 'order1=' + explicitOrder());
    rec(s, 'pausedA=' + mA.isPaused());
    mB.inFlight.add(0);
    record('resumeBookA=' + CacheBook.resumeBook('bookA'));
    rec(s, 'order2=' + explicitOrder());
    rec(s, 'pausedA2=' + mA.isPaused());
    mB.inFlight.clear();
    record('pauseBookA2=' + CacheBook.pauseBook('bookA'));
    record('resumeBookA2=' + CacheBook.resumeBook('bookA'));
    rec(s, 'order3=' + explicitOrder());
    record('pauseChapter=' + CacheBook.pauseChapter('bookA', 1));
    rec(s, 'pausedIndicesA=' + sortedNum(mA.pausedIndices()));
    record('resumeChapter=' + CacheBook.resumeChapter('bookA', 1));
    rec(s, 'pausedIndicesA2=' + sortedNum(mA.pausedIndices()));
    record('pauseAll=' + CacheBook.pauseAllFromService());
    rec(s, 'globalPaused=' + CacheBook.isGloballyPaused + ',' + CacheBook.hasPausedDownloads + ',' + CacheBook.isRun);
    record('pauseAll2=' + CacheBook.pauseAllFromService());
    CacheBook.resumeFromService();
    rec(s, 'afterResumeFromService=' + CacheBook.isGloballyPaused + ',' + mA.isPaused() + ',' + mB.isPaused());
    CacheBook.pauseAllFromService();
    CacheBook.clearGlobalPauseFromService();
    rec(s, 'afterClearGlobal=' + CacheBook.isGloballyPaused + ',' + mA.isPaused() + ',' + mB.isPaused());
    CacheBook.pause();
    rec(s, 'pauseCtx=void');
    rec(s, 'resumeCtx=' + CacheBook.resume());
    rec(s, 'summary=' + CacheBook.downloadSummary);
    flush(s);
  }

  // ---------------- s09 ----------------
  {
    const s = 's09_remove_and_shutdown';
    await resetAll();
    addBook('bookA', { chapterCount: 4 });
    addBook('bookB', { chapterCount: 2 });
    const ctx = new TestContext();
    installedContext = ctx;
    const mA = await CacheBook.getOrCreateByUrl('bookA');
    const mB = await CacheBook.getOrCreateByUrl('bookB');
    CacheBook.ensureExplicitFifo('bookA');
    CacheBook.ensureExplicitFifo('bookB');
    mA.addRequest(new CacheDownloadRequest('bookA', new ChapterSelectionRange(0, 3)));
    mB.addRequest(new CacheDownloadRequest('bookB', new ChapterSelectionRange(0, 1)));
    rec(s, 'removeChapter1=' + CacheBook.removeChapter('bookA', 1));
    rec(s, 'removeChapter9=' + CacheBook.removeChapter('bookA', 9));
    CacheBook.markBookFailed('bookB', 'failed-msg');
    rec(s, 'failedB=' + stateLine('bookB'));
    await mA.downloadNext(scopeLike, ioContext);
    rec(s, 'counts=' + CacheBook.totalCount + ',' + CacheBook.completedCount + ',' + CacheBook.downloadSummary);
    CacheBook.remove('bookA');
    rec(s, 'afterRemoveA=' + mapKeys() + '|' + explicitOrder() + '|' + CacheBook.downloadSummary);
    CacheBook.remove('bookZ');
    rec(s, 'removeModelTrue=' + CacheBook.removeModelFromService('bookB', mB));
    rec(s, 'removeModelAgain=' + CacheBook.removeModelFromService('bookB', mB));
    rec(s, 'afterRemoveB=' + mapKeys() + '|' + explicitOrder());
    const mC = await addBookAndGet('bookC');
    CacheBook.ensureExplicitFifo('bookC');
    const mD = await addBookAndGet('bookD');
    CacheBook.ensureExplicitFifo('bookD');
    mC.addRequest(new CacheDownloadRequest('bookC', new ChapterSelectionRange(0, 0)));
    CacheBook.pauseBook('bookD');
    rec(s, 'beforeShutdown=' + mapKeys() + '|' + explicitOrder());
    CacheBook.shutdownPreservingPaused();
    rec(s, 'afterShutdown=' + mapKeys() + '|' + explicitOrder() + '|' + CacheBook.downloadSummary);
    CacheBook.close(false);
    rec(s, 'afterClose=' + CacheBook.cacheBookMap.size + '|' + CacheBook.explicitDownloadOrder().length + '|' +
      CacheBook.downloadSummary + '|' + CacheBook.completedCount);
    const mE = await addBookAndGet('bookE');
    mE.addRequest(new CacheDownloadRequest('bookE', new ChapterSelectionRange(0, 1)));
    CacheBook.close(true);
    rec(s, 'afterCloseTrue=' + CacheBook.cacheBookMap.size + '|' + CacheBook.getDownloadState().books.size + '|' +
      CacheBook.downloadSummary);
    flush(s);
  }

  // ---------------- s10 ----------------
  {
    const s = 's10_notification_diagnostics';
    await resetAll();
    addBook('bookA', { chapterCount: 12 });
    addBook('bookB', { chapterCount: 2 });
    const svc = await newService(gateway, 8);
    flush(s);
    const mA = await CacheBook.getOrCreateByUrl('bookA');
    mA.addRequest(new CacheDownloadRequest('bookA', new ChapterSelectionRange(0, 11)));
    mA.setLoading();
    mA.loading = true;
    mA.waitingRetry = true;
    const mB = await CacheBook.getOrCreateByUrl('bookB');
    CacheBook.markBookFailed('bookB', 'fail-msg');
    const d = CacheBook.diagnostics();
    rec(s, 'diag=' + d.activeBookCount + ',' + d.waitingChapterCount + ',' + d.runningChapterCount + ',' +
      d.trackedChapterTaskCount + ',' + d.loadingBookCount + ',' + d.retryingBookCount);
    rec(s, 'summary=' + CacheBook.downloadSummary);
    rec(s, 'counts=' + CacheBook.totalCount + ',' + CacheBook.completedCount);
    await advanceVirtual(1000);
    flush(s);
    await advanceVirtual(1000);
    flush(s);
    await advanceVirtual(3000);
    flush(s);
    await advanceVirtual(1000);
    flush(s);
    rec(s, 'summary2=' + CacheBook.downloadSummary);
    rec(s, 'map=' + mapKeys());
  }

  // ---------------- s11 ----------------
  {
    const s = 's11_model_admission_loading_paths';
    await resetAll();
    addBook('bookA', { tocUrl: '', total: 2, chapterCount: 0 });
    const svc = await newService(gateway);
    flush(s);
    WebBook.infoBehavior = 'fail';
    svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Manual', start: 0, end: 1 }), 0, 1);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'failInfo.state=' + stateLine('bookA'));
    rec(s, 'failInfo.map=' + mapKeys());
    rec(s, 'failInfo.summary=' + CacheBook.downloadSummary);
    WebBook.infoBehavior = 'ok';
    WebBook.chapterBehavior = 'fail';
    svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Manual', start: 0, end: 1 }), 0, 2);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'failChapters.state=' + stateLine('bookA'));
    rec(s, 'failChapters.map=' + mapKeys());
    rec(s, 'failChapters.total=' + db.books.get('bookA').totalChapterNum);
    WebBook.chapterBehavior = 'ok';
    WebBook.chapters = [new BookChapter('bookA', 0, 'c0'), new BookChapter('bookA', 1, 'c1')];
    db.chapterCounts.set('bookA', 2);
    svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Manual', start: 0, end: 1 }), 0, 3);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'ok.map=' + mapKeys());
    rec(s, 'ok.explicit=' + explicitOrder());
    await advanceVirtual(1000);
    flush(s);
    rec(s, 'ok.state=' + stateLine('bookA'));
    rec(s, 'ok.summary=' + CacheBook.downloadSummary);
    addBook('bookB', { chapterCount: 1 });
    svc.onStartCommand(startIntent({ bookUrl: 'bookB', source: 'Batch', start: 0, end: 0 }), 0, 4);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'batch.explicit=' + explicitOrder());
    rec(s, 'batch.map=' + mapKeys());
    rec(s, 'batch.state=' + stateLine('bookB'));
  }

  // ---------------- s12 ----------------
  {
    const s = 's12_admission_generation_flush';
    await resetAll();
    addBook('bookA', { chapterCount: 3 });
    addBook('bookB', { chapterCount: 2 });
    const svc = await newService(gateway);
    flush(s);
    svc.onStartCommand(startIntent({ bookUrl: 'bookA', source: 'Manual', start: 0, end: 2 }), 0, 1);
    svc.onStartCommand(startIntent({ bookUrl: 'bookB', source: 'Manual', start: 0, end: 1 }), 0, 2);
    const pauseRv = svc.onStartCommand(new CacheBookServiceIntent(IntentAction.pause), 0, 3);
    await drainMicrotasks();
    flush(s);
    rec(s, 'pause=' + pauseRv);
    rec(s, 'afterPause.map=' + mapKeys());
    rec(s, 'afterPause.explicit=' + explicitOrder());
    rec(s, 'afterPause.stateA=' + stateLine('bookA'));
    rec(s, 'afterPause.stateB=' + stateLine('bookB'));
    await advanceVirtual(0);
    flush(s);
    rec(s, 'afterJobs.map=' + mapKeys());
    rec(s, 'afterJobs.summary=' + CacheBook.downloadSummary);
    const resumeRv = svc.onStartCommand(new CacheBookServiceIntent(IntentAction.resume), 0, 4);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'resume=' + resumeRv);
    await advanceVirtual(1000);
    flush(s);
    rec(s, 'resumed.stateA=' + stateLine('bookA'));
    rec(s, 'resumed.stateB=' + stateLine('bookB'));
    rec(s, 'resumed.summary=' + CacheBook.downloadSummary);
    addBook('bookC', { chapterCount: 2 });
    svc.onStartCommand(startIntent({ bookUrl: 'bookC', source: 'Manual', start: 0, end: 1 }), 0, 5);
    const ri = new CacheBookServiceIntent(IntentAction.remove);
    ri.putExtra('bookUrl', 'bookC');
    ri.putExtra('removeRequestId', 9);
    const removeRv = svc.onStartCommand(ri, 0, 6);
    await advanceVirtual(0);
    flush(s);
    rec(s, 'remove=' + removeRv);
    rec(s, 'removePart.map=' + mapKeys());
    rec(s, 'removePart.summary=' + CacheBook.downloadSummary);
    flush(s);
  }

  const target = join(REPO, 'out', 'case', 'misc-m5b1-cachebook', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({
    ok: true,
    scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, item: Scenario): number => n + item.pages.length, 0),
    target,
  }) + '\n');
}

main().catch((err: unknown): void => {
  process.stderr.write('scenarios(misc-m5b1-cachebook): ' + String(err) + '\n');
  process.exit(1);
});
