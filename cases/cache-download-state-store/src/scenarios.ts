// cases/cache-download-state-store/src/scenarios.ts —— stages[1]：24 场景重放（model 批 M-1 cache 纯模型 5 文件）。
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts
// （prepare.mjs 从 entry/src/main/ets/model/cache/** 原样复制，只改 import 后缀、接口类型导入与纯值 enum 展开）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const CACHE_DIR = join(TREE, 'entry/src/main/ets/model/cache');

async function load(abs: string) {
  return import(pathToFileURL(abs).href);
}

const MODELS = await load(join(CACHE_DIR, 'CacheDownloadModels.ts'));
const QUEUE = await load(join(CACHE_DIR, 'CacheDownloadQueue.ts'));
const ADMISSION = await load(join(CACHE_DIR, 'CacheDownloadAdmissionQueue.ts'));
const STORE = await load(join(CACHE_DIR, 'CacheDownloadStateStore.ts'));
const FIFO = await load(join(CACHE_DIR, 'ExplicitCacheBookFifo.ts'));

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];

function rec(scenario: string, row: string): void {
  let box = scenarios.find((s) => s.scenario === scenario);
  if (box === undefined) {
    box = { scenario, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: row });
}

function brief(state: any): string {
  return 'run=' + state.isRunning + '|w=' + state.totalWaiting + '|r=' + state.totalRunning + '|p=' + state.totalPaused +
    '|f=' + state.totalFailure + '|s=' + state.totalSuccess + '|books=' + state.books.size;
}

function bookBrief(b: any): string {
  return 'url=' + b.bookUrl + '|w=' + b.waitingCount + '|r=' + b.runningIndices.size + '|p=' + b.pausedIndices.size +
    '|f=' + b.failedIndices.size + '|ok=' + b.successCount + '|msg=' + (b.failureMessage ?? 'null') +
    '|prog=' + b.chapterProgress.size;
}

function fmtFraction(f: number): string {
  return f.toFixed(4);
}

function setStr(s: Set<number>): string {
  return '[' + Array.from(s).join(', ') + ']';
}

function intList(xs: number[]): string {
  return '[' + xs.join(',') + ']';
}

function keysStr(m: Map<string, unknown>): string {
  return '[' + Array.from(m.keys()).join(', ') + ']';
}

function candidateStr(c: any): string {
  return c === null ? 'null' : c.bookUrl + ':' + c.chapterIndex;
}

function reqBook(r: any): string {
  return r === null || r === undefined ? 'null' : r.bookUrl;
}

function strOrNull(s: any): string {
  return s === null || s === undefined ? 'null' : String(s);
}

function mustBook(b: any): any {
  if (b === null || b === undefined) throw new Error('missing CacheBookDownloadState');
  return b;
}

async function main(): Promise<void> {
  const store = new STORE.CacheDownloadStateStore();

  // s1 入队：waiting/running 汇总 + 清空 failureMessage
  store.updateBookQueue('b1', 2, new Set<number>([1]));
  rec('s1_enqueue', brief(store.state));
  rec('s1_enqueue', 'b1=' + mustBook(store.bookState('b1')).waitingCount + '/' + setStr(mustBook(store.bookState('b1')).runningIndices));

  // s2 成功：running 清零、success+1
  store.markSuccess('b1', 1);
  const b1AfterOk = mustBook(store.bookState('b1'));
  rec('s2_success', 'run=' + setStr(b1AfterOk.runningIndices) + '|ok=' + b1AfterOk.successCount + '|total=' + store.state.totalSuccess);

  // s3 失败：failedIndices 入集、总数 +1
  store.markFailed('b1', 2);
  rec('s3_failed', 'failed=' + setStr(mustBook(store.bookState('b1')).failedIndices) + '|totalFailure=' + store.state.totalFailure);

  // s4 markBookFailed 后，空队列更新不覆盖 failureMessage
  store.markBookFailed('b1', 'boom');
  store.updateBookQueue('b1', 0, new Set<number>(), new Set<number>());
  rec('s4_message_kept', 'msg=' + mustBook(store.bookState('b1')).failureMessage + '|totalFailure=' + store.state.totalFailure);

  // s5 clearFailure：failedIndices 移除
  store.clearFailure('b1', 2);
  rec('s5_clear_failure', 'failed=' + setStr(mustBook(store.bookState('b1')).failedIndices) + '|totalFailure=' + store.state.totalFailure);

  // s6 章节进度：fraction 与 progress 表
  store.updateChapterProgress('b1', 0, new MODELS.CacheChapterProgress(MODELS.CacheChapterProgressPhase.CONTENT, 1, 4));
  const prog = mustBook(store.bookState('b1')).chapterProgress.get(0);
  rec('s6_progress', 'phase=' + prog.phase + '|fraction=' + prog.fraction + '|size=' + mustBook(store.bookState('b1')).chapterProgress.size);

  // s7 第二本书：跨书汇总
  store.updateBookQueue('b2', 3, new Set<number>([5, 6]));
  rec('s7_two_books', brief(store.state));

  // s8 clearRuntimeState：只保留有 paused/failed/message 的书
  store.markBookFailed('b1', 'kept');
  store.clearRuntimeState();
  rec('s8_clear_runtime', 'books=' + keysStr(store.state.books) + '|' + brief(store.state));

  // s9 removeBook：移除后重算
  store.removeBook('b1');
  rec('s9_remove_book', 'books=' + keysStr(store.state.books) + '|' + brief(store.state));

  // s10 clear：空状态
  store.clear();
  rec('s10_clear', brief(store.state));

  // s11 CacheDownloadModels：常量 / 退避 / 默认值 / 枚举名 / fraction / 默认数据类
  rec('s11_models', 'retryLimit=' + MODELS.CACHE_DOWNLOAD_RETRY_LIMIT);
  rec('s11_models', 'backoff=' + [1, 2, 3, 0].map((it: number) => String(MODELS.cacheRetryBackoffMs(it))).join(','));
  const reqDefault = new MODELS.CacheDownloadRequest('b1', new MODELS.ChapterSelectionRange(2, 4));
  const defaultRange = reqDefault.selection;
  rec('s11_models', 'reqDefault=book:' + reqDefault.bookUrl + '|source:' + reqDefault.source + '|selection:' + defaultRange.start + ',' + defaultRange.end);
  const reqBatch = new MODELS.CacheDownloadRequest('b2', new MODELS.ChapterSelectionSingle(7), MODELS.CacheDownloadSource.Batch);
  rec('s11_models', 'reqBatch=book:' + reqBatch.bookUrl + '|source:' + reqBatch.source + '|single:' + reqBatch.selection.index);
  const reqIndices = new MODELS.CacheDownloadRequest('b3', new MODELS.ChapterSelectionIndices(new Set<number>([2, 9, 4])), MODELS.CacheDownloadSource.ReadPreload);
  rec('s11_models', 'reqIndices=source:' + reqIndices.source + '|values:' + Array.from(reqIndices.selection.values).join(','));
  rec('s11_models', 'candidate=' + candidateStr(new MODELS.CacheDownloadCandidate('b1', 5)));
  rec('s11_models', 'snapshot=' + new MODELS.CacheDownloadQueueSnapshot(4).waitingCount);
  rec('s11_models', 'phaseContent=' + MODELS.CacheChapterProgressPhase.CONTENT + '|phaseImages=' + MODELS.CacheChapterProgressPhase.IMAGES);
  rec('s11_models', 'fraction=' +
    fmtFraction(new MODELS.CacheChapterProgress(MODELS.CacheChapterProgressPhase.CONTENT, 1, 4).fraction) + ',' +
    fmtFraction(new MODELS.CacheChapterProgress(MODELS.CacheChapterProgressPhase.IMAGES, 3, 4).fraction) + ',' +
    fmtFraction(new MODELS.CacheChapterProgress(MODELS.CacheChapterProgressPhase.CONTENT, 2, 0).fraction) + ',' +
    fmtFraction(new MODELS.CacheChapterProgress(MODELS.CacheChapterProgressPhase.CONTENT, 2, -3).fraction));
  rec('s11_models', 'stateDefault=' + brief(new MODELS.CacheDownloadState()));
  rec('s11_models', 'bookDefault=' + bookBrief(new MODELS.CacheBookDownloadState('b9')));

  // s12 CacheDownloadQueue：Range 入队 / 取队 / 等待计数 / 耗尽
  {
    const q = new QUEUE.CacheDownloadQueue();
    q.enqueueSelection(new MODELS.ChapterSelectionRange(2, 5));
    rec('s12_queue_range', 'waiting=' + q.waitingCount());
    rec('s12_queue_range', 'indices=' + intList(q.waitingIndices()));
    rec('s12_queue_range', 'snapshot=' + q.snapshot().waitingCount);
    rec('s12_queue_range', 'next1=' + candidateStr(q.next('b', new Set<number>())));
    rec('s12_queue_range', 'waitingAfter=' + q.waitingCount());
    rec('s12_queue_range', 'indicesAfter=' + intList(q.waitingIndices()));
    rec('s12_queue_range', 'isWaiting=' + q.isWaiting(2) + ',' + q.isWaiting(3) + ',' + q.isWaiting(6));
    rec('s12_queue_range', 'hasLaunchable=' + q.hasLaunchableChapter(new Set<number>()));
    const rest: string[] = [];
    while (true) {
      const c = q.next('b', new Set<number>());
      if (c === null) break;
      rest.push(String(c.chapterIndex));
    }
    rec('s12_queue_range', 'drained=' + rest.join(','));
    rec('s12_queue_range', 'afterDrain=' + q.waitingCount() + '|' + q.waitingIndices().length + '|' + q.hasLaunchableChapter(new Set<number>()));
  }

  // s13 CacheDownloadQueue：显式 indices / Single / 请求来源对 explicitIndices 的影响
  {
    const q = new QUEUE.CacheDownloadQueue();
    q.enqueueSelection(new MODELS.ChapterSelectionIndices(new Set<number>([7, 3, 5])));
    rec('s13_queue_explicit', 'waiting=' + q.waitingCount());
    rec('s13_queue_explicit', 'indices=' + intList(q.waitingIndices()));
    rec('s13_queue_explicit', 'explicitIndices=' + [3, 5, 7, 9].map((it: number) => String(q.isExplicitDownload(it))).join(','));
    rec('s13_queue_explicit', 'next1=' + candidateStr(q.next('b', new Set<number>())));
    rec('s13_queue_explicit', 'next2=' + candidateStr(q.next('b', new Set<number>())));
    rec('s13_queue_explicit', 'next3=' + candidateStr(q.next('b', new Set<number>())));
    rec('s13_queue_explicit', 'next4=' + candidateStr(q.next('b', new Set<number>())));
    const q2 = new QUEUE.CacheDownloadQueue();
    q2.enqueue(new MODELS.CacheDownloadRequest('b', new MODELS.ChapterSelectionRange(1, 2), MODELS.CacheDownloadSource.Batch));
    q2.enqueue(new MODELS.CacheDownloadRequest('b', new MODELS.ChapterSelectionSingle(5), MODELS.CacheDownloadSource.ReadPreload));
    q2.enqueue(new MODELS.CacheDownloadRequest('b', new MODELS.ChapterSelectionRange(9, 10)));
    rec('s13_queue_explicit', 'q2explicit=' + [1, 2, 5, 9, 10].map((it: number) => String(q2.isExplicitDownload(it))).join(','));
    rec('s13_queue_explicit', 'q2waiting=' + q2.waitingCount() + '|' + intList(q2.waitingIndices()));
  }

  // s14 CacheDownloadQueue：removeChapter 打孔与计数
  {
    const q = new QUEUE.CacheDownloadQueue();
    q.enqueueSelection(new MODELS.ChapterSelectionRange(1, 6));
    rec('s14_queue_remove', 'next1=' + candidateStr(q.next('b', new Set<number>())));
    rec('s14_queue_remove', 'next2=' + candidateStr(q.next('b', new Set<number>())));
    rec('s14_queue_remove', 'remove4=' + q.removeChapter(4));
    rec('s14_queue_remove', 'remove1=' + q.removeChapter(1));
    rec('s14_queue_remove', 'remove9=' + q.removeChapter(9));
    rec('s14_queue_remove', 'waiting=' + q.waitingCount() + '|' + intList(q.waitingIndices()));
    rec('s14_queue_remove', 'isWaiting=' + q.isWaiting(1) + ',' + q.isWaiting(4) + ',' + q.isWaiting(5) + ',' + q.isWaiting(9));
    const rest: string[] = [];
    while (true) {
      const c = q.next('b', new Set<number>());
      if (c === null) break;
      rest.push(String(c.chapterIndex));
    }
    rec('s14_queue_remove', 'drained=' + rest.join(','));
  }

  // s15 CacheDownloadQueue：running 章节被挤到 indices 等待复核，再次请求已下发章节
  {
    const q = new QUEUE.CacheDownloadQueue();
    q.enqueueSelection(new MODELS.ChapterSelectionRange(1, 4));
    rec('s15_queue_running', 'next1=' + candidateStr(q.next('b', new Set<number>([1]))));
    rec('s15_queue_running', 'waitingAfter1=' + q.waitingCount() + '|' + intList(q.waitingIndices()));
    rec('s15_queue_running', 'next2=' + candidateStr(q.next('b', new Set<number>([1]))));
    rec('s15_queue_running', 'next3=' + candidateStr(q.next('b', new Set<number>([1]))));
    rec('s15_queue_running', 'next4=' + candidateStr(q.next('b', new Set<number>([1]))));
    rec('s15_queue_running', 'launch=' + q.hasLaunchableChapter(new Set<number>([1])) + ',' + q.hasLaunchableChapter(new Set<number>([1, 9])) + ',' + q.hasLaunchableChapter(new Set<number>()));
    rec('s15_queue_running', 'next5=' + candidateStr(q.next('b', new Set<number>())));
    rec('s15_queue_running', 'waitingEnd=' + q.waitingCount() + '|' + intList(q.waitingIndices()));
    q.enqueueSelection(new MODELS.ChapterSelectionSingle(2));
    rec('s15_queue_running', 'reenqueueEmitted=waiting:' + q.waitingCount() + '|' + intList(q.waitingIndices()) + '|next:' + candidateStr(q.next('b', new Set<number>())));
  }

  // s16 CacheDownloadQueue：prioritize 从 range 挖孔提到队首
  {
    const q = new QUEUE.CacheDownloadQueue();
    q.enqueueSelection(new MODELS.ChapterSelectionRange(1, 5));
    rec('s16_queue_prioritize', 'next1=' + candidateStr(q.next('b', new Set<number>())));
    q.prioritize(4);
    rec('s16_queue_prioritize', 'afterPrioritize=' + intList(q.waitingIndices()) + '|waiting:' + q.waitingCount());
    rec('s16_queue_prioritize', 'next2=' + candidateStr(q.next('b', new Set<number>())));
    rec('s16_queue_prioritize', 'next3=' + candidateStr(q.next('b', new Set<number>())));
    rec('s16_queue_prioritize', 'remaining=' + intList(q.waitingIndices()) + '|waiting:' + q.waitingCount());
    q.prioritize(1);
    rec('s16_queue_prioritize', 'rePrioritizeEmitted=waiting:' + q.waitingCount() + '|' + intList(q.waitingIndices()) + '|next:' + candidateStr(q.next('b', new Set<number>())));
  }

  // s17 CacheDownloadQueue：clear 清全部状态；非法区间（end < start）不入队
  {
    const q = new QUEUE.CacheDownloadQueue();
    q.enqueue(new MODELS.CacheDownloadRequest('b', new MODELS.ChapterSelectionRange(2, 4), MODELS.CacheDownloadSource.Manual));
    q.enqueueSelection(new MODELS.ChapterSelectionSingle(9));
    rec('s17_queue_clear', 'before=' + q.waitingCount() + '|' + intList(q.waitingIndices()));
    q.clear();
    rec('s17_queue_clear', 'afterClear=' + q.waitingCount() + '|' + intList(q.waitingIndices()) + '|next:' + candidateStr(q.next('b', new Set<number>())) + '|explicit:' + q.isExplicitDownload(2) + '|launch:' + q.hasLaunchableChapter(new Set<number>()));
    q.enqueueSelection(new MODELS.ChapterSelectionRange(5, 4));
    rec('s17_queue_clear', 'invalidRange=' + q.waitingCount() + '|' + q.snapshot().waitingCount + '|' + q.waitingIndices().length);
  }

  // s18 CacheDownloadQueue：多 Range 游标 FIFO 与 mergedPendingRanges 计数
  {
    const q = new QUEUE.CacheDownloadQueue();
    q.enqueueSelection(new MODELS.ChapterSelectionRange(10, 12));
    q.enqueueSelection(new MODELS.ChapterSelectionRange(1, 3));
    rec('s18_queue_multi_range', 'waiting=' + q.waitingCount() + '|' + intList(q.waitingIndices()));
    rec('s18_queue_multi_range', 'next1=' + candidateStr(q.next('b', new Set<number>())));
    rec('s18_queue_multi_range', 'after1=waiting:' + q.waitingCount() + '|' + intList(q.waitingIndices()));
    rec('s18_queue_multi_range', 'next2=' + candidateStr(q.next('b', new Set<number>())));
    rec('s18_queue_multi_range', 'next3=' + candidateStr(q.next('b', new Set<number>())));
    rec('s18_queue_multi_range', 'after3=waiting:' + q.waitingCount() + '|' + intList(q.waitingIndices()));
    rec('s18_queue_multi_range', 'next4=' + candidateStr(q.next('b', new Set<number>())));
  }

  // s19 CacheDownloadAdmissionQueue：shouldQueue 判据
  {
    const q = new ADMISSION.CacheDownloadAdmissionQueue(2);
    const rA = new MODELS.CacheDownloadRequest('a', new MODELS.ChapterSelectionSingle(1));
    const rX = new MODELS.CacheDownloadRequest('x', new MODELS.ChapterSelectionSingle(1));
    rec('s19_admission_should_queue', 'empty=' + q.shouldQueue(rA, new Set<string>()));
    rec('s19_admission_should_queue', 'below=' + q.shouldQueue(rA, new Set<string>(['x'])));
    rec('s19_admission_should_queue', 'fullOther=' + q.shouldQueue(rA, new Set<string>(['x', 'y'])));
    rec('s19_admission_should_queue', 'fullActive=' + q.shouldQueue(rX, new Set<string>(['x', 'y'])));
    const q0 = new ADMISSION.CacheDownloadAdmissionQueue(0);
    rec('s19_admission_should_queue', 'maxZero=' + q0.shouldQueue(rA, new Set<string>()));
    rec('s19_admission_should_queue', 'size=' + q.size + '|empty:' + q.isEmpty());
  }

  // s20 CacheDownloadAdmissionQueue：pollReady 优先取 active 书、容量满返回 null、否则 FIFO
  {
    const q = new ADMISSION.CacheDownloadAdmissionQueue(2);
    rec('s20_admission_poll_ready', 'empty=' + reqBook(q.pollReady(new Set<string>())));
    q.add(new MODELS.CacheDownloadRequest('a', new MODELS.ChapterSelectionSingle(1)));
    q.add(new MODELS.CacheDownloadRequest('b', new MODELS.ChapterSelectionSingle(2)));
    q.add(new MODELS.CacheDownloadRequest('c', new MODELS.ChapterSelectionSingle(3)));
    rec('s20_admission_poll_ready', 'priority=' + reqBook(q.pollReady(new Set<string>(['b']))) + '|size:' + q.size);
    rec('s20_admission_poll_ready', 'blockedByCapacity=' + reqBook(q.pollReady(new Set<string>(['x', 'y']))) + '|size:' + q.size);
    rec('s20_admission_poll_ready', 'fifo=' + reqBook(q.pollReady(new Set<string>(['x']))) + '|size:' + q.size);
    rec('s20_admission_poll_ready', 'last=' + reqBook(q.pollReady(new Set<string>())) + '|size:' + q.size + '|empty:' + q.isEmpty());
    rec('s20_admission_poll_ready', 'drained=' + reqBook(q.pollReady(new Set<string>())));
  }

  // s21 CacheDownloadAdmissionQueue：removeBook 全删、drainAll 取空、clear
  {
    const q = new ADMISSION.CacheDownloadAdmissionQueue(3);
    q.add(new MODELS.CacheDownloadRequest('a', new MODELS.ChapterSelectionSingle(1)));
    q.add(new MODELS.CacheDownloadRequest('b', new MODELS.ChapterSelectionSingle(2)));
    q.add(new MODELS.CacheDownloadRequest('a', new MODELS.ChapterSelectionSingle(3)));
    q.add(new MODELS.CacheDownloadRequest('c', new MODELS.ChapterSelectionSingle(4)));
    rec('s21_admission_remove_drain', 'removeA=' + q.removeBook('a') + '|size:' + q.size);
    rec('s21_admission_remove_drain', 'removeZ=' + q.removeBook('zz') + '|size:' + q.size);
    const drained = q.drainAll();
    rec('s21_admission_remove_drain', 'drained=' + drained.map((r: any) => r.bookUrl + ':' + r.selection.index).join(',') + '|size:' + q.size + '|empty:' + q.isEmpty());
    rec('s21_admission_remove_drain', 'drainAgain=' + q.drainAll().length);
    q.add(new MODELS.CacheDownloadRequest('d', new MODELS.ChapterSelectionSingle(5)));
    q.clear();
    rec('s21_admission_remove_drain', 'afterClear=size:' + q.size + '|empty:' + q.isEmpty());
  }

  // s22 ExplicitCacheBookFifo：ensure 去重 + moveToHead/moveToTail + 缺失书不改变顺序
  {
    const f = new FIFO.ExplicitCacheBookFifo();
    rec('s22_fifo_ensure_move', 'empty=size:' + f.size + '|empty:' + f.isEmpty() + '|head:' + strOrNull(f.headWhere(() => true)));
    f.ensure('a');
    f.ensure('b');
    f.ensure('a');
    rec('s22_fifo_ensure_move', 'ensure=' + f.snapshot().join(',') + '|size:' + f.size + '|contains:' + f.contains('a') + ',' + f.contains('z'));
    f.ensure('c');
    f.moveToHead('c');
    rec('s22_fifo_ensure_move', 'moveToHead=' + f.snapshot().join(','));
    f.moveToTail('c');
    rec('s22_fifo_ensure_move', 'moveToTail=' + f.snapshot().join(','));
    f.moveToHead('zz');
    f.moveToTail('zz');
    rec('s22_fifo_ensure_move', 'absent=' + f.snapshot().join(','));
  }

  // s23 ExplicitCacheBookFifo：headWhere 谓词 + remove 返回值
  {
    const f = new FIFO.ExplicitCacheBookFifo();
    f.ensure('a');
    f.ensure('b');
    f.ensure('c');
    rec('s23_fifo_head_where_remove', 'headB=' + strOrNull(f.headWhere((u: string) => u === 'b')));
    rec('s23_fifo_head_where_remove', 'headNone=' + strOrNull(f.headWhere((u: string) => u === 'z')));
    rec('s23_fifo_head_where_remove', 'headFirst=' + strOrNull(f.headWhere(() => true)));
    rec('s23_fifo_head_where_remove', 'removeB=' + f.remove('b') + '|removeBAgain=' + f.remove('b') + '|snapshot:' + f.snapshot().join(','));
    rec('s23_fifo_head_where_remove', 'removeAbsent=' + f.remove('zz') + '|size:' + f.size);
  }

  // s24 ExplicitCacheBookFifo：urlsBesides / snapshot 副本 / clear
  {
    const f = new FIFO.ExplicitCacheBookFifo();
    f.ensure('a');
    f.ensure('b');
    f.ensure('c');
    rec('s24_fifo_urls_besides_clear', 'besidesB=' + f.urlsBesides('b').join(','));
    rec('s24_fifo_urls_besides_clear', 'besidesZ=' + f.urlsBesides('zz').join(','));
    rec('s24_fifo_urls_besides_clear', 'snapshotCopy=' + f.snapshot().join(','));
    f.clear();
    rec('s24_fifo_urls_besides_clear', 'cleared=size:' + f.size + '|empty:' + f.isEmpty() + '|contains:' + f.contains('a') + '|snapshot:' + f.snapshot().length);
  }

  const target = join(REPO, 'out', 'case', 'cache-download-state-store', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({
    ok: true,
    scenarios: scenarios.length,
    pages: scenarios.reduce((n: number, s: { scenario: string; pages: { text: string }[] }): number => n + s.pages.length, 0),
    target,
  }) + '\n');
}

await main();
