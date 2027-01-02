// cases/help-h2-coroutine/src/scenarios.ts —— 重放（help 批 H2：Coroutine / CompositeCoroutine / CoroutineContainer）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const CR = await import(join(ETS, 'help/coroutine/Coroutine.ts'));
const AC = await import(join(ETS, 'help/coroutine/ActivelyCancelException.ts'));
const CC = await import(join(ETS, 'help/coroutine/CompositeCoroutine.ts'));

CR.setCoroutineManualMode(true);

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
let current: { scenario: string; pages: { text: string }[] } | null = null;
function rec(scenario: string, row: string): void {
  if (current === null || current.scenario !== scenario) {
    current = { scenario, pages: [] };
    scenarios.push(current);
  }
  current.pages.push({ text: row });
}
let trace: string[] = [];
function mark(text: string): void { trace.push(text); }
function traceText(): string { return trace.join(','); }
function queued(): number { return CR.pendingCoroutineTasks(); }
function kindOf(error: any): string {
  if (error === null || error === undefined) return 'none';
  if (error instanceof AC.ActivelyCancelException) return 'actively';
  if (error instanceof CR.CancellationException) return 'cancelled';
  return 'error:' + String(error.message);
}
function makeScope(job: any = null): any {
  return new CR.CoroutineScope('test', job);
}
function coro(block: (scope: any) => Promise<any>, start: string = CR.CoroutineStart.DEFAULT,
  semaphore: any = null, scope: any = null): any {
  return CR.Coroutine.create(scope ?? makeScope(), CR.DISPATCHER_IO, start, CR.DISPATCHER_MAIN, semaphore, block);
}
async function drain(limit: number = -1): Promise<void> {
  await CR.drainCoroutineTasks(limit);
}

async function main(): Promise<void> {
  // s1 正常链
  const c1 = coro(async (_scope: any): Promise<number> => { mark('body'); return 21 * 2; })
    .onStart((_s: any) => { mark('start'); })
    .onSuccess((_s: any, value: number) => { mark('success:' + String(value)); })
    .onError((_s: any, error: any) => { mark('error:' + String(error.message)); })
    .onFinally((_s: any) => { mark('finally'); });
  await drain();
  rec('s1_success_chain', 'trace=' + traceText());
  rec('s1_success_chain', 'active=' + c1.isActive + '|completed=' + c1.isCompleted + '|cancelled=' + c1.isCancelled);
  trace = [];

  // s2 异常链
  const c2 = coro(async (_scope: any): Promise<number> => { mark('body'); throw new Error('boom'); })
    .onSuccess((_s: any, _v: number) => { mark('success'); })
    .onError((_s: any, error: any) => { mark('error:' + String(error.message)); })
    .onFinally((_s: any) => { mark('finally'); });
  await drain();
  rec('s2_error_chain', 'trace=' + traceText());
  rec('s2_error_chain', 'completed=' + c2.isCompleted + '|cancelled=' + c2.isCancelled + '|active=' + c2.isActive);
  trace = [];

  // s3 onErrorReturn(值)
  coro(async (_scope: any): Promise<number> => { mark('body'); throw new Error('boom'); })
    .onErrorReturn(7)
    .onSuccess((_s: any, value: number) => { mark('success:' + String(value)); })
    .onError((_s: any, error: any) => { mark('error:' + String(error.message)); })
    .onFinally((_s: any) => { mark('finally'); });
  await drain();
  rec('s3_error_return_value', 'trace=' + traceText());
  trace = [];

  // s4 onErrorReturn(null)
  coro(async (_scope: any): Promise<number> => { mark('body'); throw new Error('boom'); })
    .onErrorReturn(null)
    .onSuccess((_s: any, value: number) => { mark('success:' + String(value)); })
    .onError((_s: any, error: any) => { mark('error:' + String(error.message)); })
    .onFinally((_s: any) => { mark('finally'); });
  await drain();
  rec('s4_error_return_null', 'trace=' + traceText());
  trace = [];

  // s5 timeout 命中
  let error5: any = null;
  coro(async (scope: any): Promise<number> => {
    mark('body');
    await CR.advanceTimeBy(scope, 500);
    return 1;
  }).timeout(300)
    .onSuccess((_s: any, value: number) => { mark('success:' + String(value)); })
    .onError((_s: any, error: any) => { error5 = error; mark('error:' + String(error.message)); })
    .onFinally((_s: any) => { mark('finally'); });
  await drain();
  rec('s5_timeout_hit', 'trace=' + traceText());
  rec('s5_timeout_hit', 'kind=' + kindOf(error5));
  trace = [];

  // s6 timeout 未命中
  coro(async (scope: any): Promise<number> => {
    mark('body');
    await CR.advanceTimeBy(scope, 200);
    return 5;
  }).timeout(1000)
    .onSuccess((_s: any, value: number) => { mark('success:' + String(value)); })
    .onFinally((_s: any) => { mark('finally'); });
  await drain();
  rec('s6_timeout_ok', 'trace=' + traceText());
  trace = [];

  // s7 信号量串行
  const semaphore = new CR.Semaphore(1);
  coro(async (scope: any): Promise<number> => {
    mark('a.in');
    await CR.advanceTimeBy(scope, 5);
    mark('a.out');
    return 1;
  }, CR.CoroutineStart.DEFAULT, semaphore)
    .onSuccess((_s: any, _v: number) => { mark('a.done'); });
  coro(async (_scope: any): Promise<number> => { mark('b.in'); return 2; },
    CR.CoroutineStart.DEFAULT, semaphore)
    .onSuccess((_s: any, _v: number) => { mark('b.done'); });
  await drain();
  rec('s7_semaphore_serial', 'trace=' + traceText());
  trace = [];

  // s8 父作用域取消
  const parentJob = new CR.Job(null);
  const parentScope = new CR.CoroutineScope('parent', parentJob);
  const c8 = coro(async (scope: any): Promise<number> => {
    mark('body');
    await CR.advanceTimeBy(scope, 10);
    return 1;
  }, CR.CoroutineStart.DEFAULT, null, parentScope)
    .onCancel((_s: any) => { mark('cancel'); })
    .onFinally((_s: any) => { mark('finally'); })
    .onError((_s: any, error: any) => { mark('error:' + String(error.message)); });
  let cause8 = 'none';
  c8.invokeOnCompletion((cause: any) => { cause8 = kindOf(cause); });
  await drain(1);
  rec('s8_parent_cancel', 'before=' + traceText() + '|queued=' + queued());
  parentJob.cancel();
  await drain();
  rec('s8_parent_cancel', 'trace=' + traceText() + '|cause=' + cause8 + '|cancelled=' + c8.isCancelled + '|completed=' + c8.isCompleted);
  trace = [];

  // s9 主动取消
  const c9 = coro(async (scope: any): Promise<number> => {
    mark('body');
    await CR.advanceTimeBy(scope, 10);
    return 1;
  })
    .onCancel((_s: any) => { mark('cancel'); })
    .onFinally((_s: any) => { mark('finally'); })
    .onError((_s: any, error: any) => { mark('error:' + String(error.message)); });
  let cause9 = 'none';
  c9.invokeOnCompletion((cause: any) => { cause9 = kindOf(cause); });
  await drain(1);
  c9.cancel();
  await drain();
  rec('s9_actively_cancel', 'trace=' + traceText() + '|cause=' + cause9 + '|cancelled=' + c9.isCancelled + '|completed=' + c9.isCompleted);
  trace = [];

  // s10 LAZY 启动状态
  const c10 = coro(async (_scope: any): Promise<number> => { mark('body'); return 9; },
    CR.CoroutineStart.LAZY)
    .onSuccess((_s: any, value: number) => { mark('success:' + String(value)); });
  rec('s10_lazy_start', 'before=active:' + c10.isActive + '|completed:' + c10.isCompleted +
    '|cancelled:' + c10.isCancelled + '|queued:' + queued());
  c10.start();
  rec('s10_lazy_start', 'afterStart=queued:' + queued());
  await drain();
  rec('s10_lazy_start', 'trace=' + traceText() + '|completed:' + c10.isCompleted + '|active:' + c10.isActive);
  trace = [];

  // s11 未启动即取消
  const c11 = coro(async (_scope: any): Promise<number> => { mark('body'); return 1; },
    CR.CoroutineStart.LAZY)
    .onCancel((_s: any) => { mark('cancel'); })
    .onFinally((_s: any) => { mark('finally'); });
  c11.cancel();
  await drain();
  rec('s11_cancel_before_start', 'trace=' + traceText() + '|cancelled=' + c11.isCancelled + '|completed=' + c11.isCompleted);
  trace = [];

  // s12 回调带上下文
  const c12 = coro(async (_scope: any): Promise<number> => 3);
  const chained = c12.timeout(50)
    .onSuccess((_s: any, value: number) => { mark('success:' + String(value)); }, CR.DISPATCHER_IO)
    .onError((_s: any, error: any) => { mark('error:' + String(error.message)); })
    .onFinally((_s: any) => { mark('finally'); }, CR.DISPATCHER_IO);
  await drain();
  rec('s12_callback_context', 'trace=' + traceText() + '|same=' + (chained === c12));
  trace = [];

  // s13 CompositeCoroutine add/remove
  const c13a = coro(async (_scope: any): Promise<number> => { mark('a.body'); return 1; },
    CR.CoroutineStart.LAZY);
  const comp13 = new CC.CompositeCoroutine();
  const add1 = comp13.add(c13a);
  const add2 = comp13.add(c13a);
  const size1 = comp13.size;
  const empty1 = comp13.isEmpty;
  const rem1 = comp13.remove(c13a);
  const rem2 = comp13.remove(c13a);
  rec('s13_composite_add_remove',
    'add1=' + add1 + '|add2=' + add2 + '|size1=' + size1 + '|empty1=' + empty1 +
    '|rem1=' + rem1 + '|rem2=' + rem2 + '|size2=' + comp13.size +
    '|aCancelled=' + c13a.isCancelled + '|aCompleted=' + c13a.isCompleted);
  trace = [];

  // s14 CompositeCoroutine addAll/clear
  let caCancelled = false;
  let cbCancelled = false;
  let ccCancelled = false;
  const c14a = coro(async (_scope: any): Promise<number> => 1, CR.CoroutineStart.LAZY)
    .onCancel((_s: any) => { caCancelled = true; });
  const c14b = coro(async (_scope: any): Promise<number> => 2, CR.CoroutineStart.LAZY)
    .onCancel((_s: any) => { cbCancelled = true; });
  const c14c = coro(async (_scope: any): Promise<number> => 3, CR.CoroutineStart.LAZY)
    .onCancel((_s: any) => { ccCancelled = true; });
  const comp14 = new CC.CompositeCoroutine([c14a]);
  const addAllFail = comp14.addAll([c14a, c14b]);
  const sizeAfterFail = comp14.size;
  const addAllOk = comp14.addAll([c14b, c14c]);
  const sizeAfterOk = comp14.size;
  comp14.clear();
  await drain();
  rec('s14_composite_addall_clear',
    'addAllFail=' + addAllFail + '|sizeAfterFail=' + sizeAfterFail +
    '|addAllOk=' + addAllOk + '|sizeAfterOk=' + sizeAfterOk +
    '|afterClearEmpty=' + comp14.isEmpty + '|afterClearSize=' + comp14.size +
    '|cancelled=' + caCancelled + ',' + cbCancelled + ',' + ccCancelled);

  const target = join(REPO, 'out', 'case', 'help-h2-coroutine', 'actual.json');
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n, s) => n + s.pages.length, 0), target }) + '\n');
}
main().catch((error) => { console.error(error); process.exit(1); });
