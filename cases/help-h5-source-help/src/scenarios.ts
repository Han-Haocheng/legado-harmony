// cases/help-h5-source-help/src/scenarios.ts —— 重放（help 批 H5：SourceHelp + SourceVerificationHelp）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const SH = await import(join(ETS, 'help/source/SourceHelp.ts'));
const SVH = await import(join(ETS, 'help/source/SourceVerificationHelp.ts'));
const AM = await import(join(ETS, 'di/AppModule.ts'));
const DB = await import(join(ETS, 'data/AppDatabase.ts'));
const CM = await import(join(ETS, 'help/CacheManager.ts'));
const SC = await import(join(ETS, 'help/config/SourceConfig.ts'));
const APS = await import(join(ETS, 'help/config/AppConfigStore.ts'));
const SG = await import(join(ETS, 'help/config/settings/SettingsGateways.ts'));
const LOG = await import(join(ETS, 'utils/AppLog.ts'));
const HU = await import(join(ETS, 'utils/HandlerUtils.ts'));
const BS = await import(join(ETS, 'data/entities/BookSource.ts'));
const RS = await import(join(ETS, 'data/entities/RssSource.ts'));
const BSP = await import(join(ETS, 'data/entities/BookSourcePart.ts'));

const SourceHelp = SH.SourceHelp;
const SourceVerificationHelp = SVH.SourceVerificationHelp;
const SourceConfig = SC.SourceConfig;
const BookSource = BS.BookSource;
const RssSource = RS.RssSource;
const BookSourcePart = BSP.BookSourcePart;

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
let current: { scenario: string; pages: { text: string }[] } | null = null;
function rec(scenario: string, row: string): void {
  if (current === null || current.scenario !== scenario) {
    current = { scenario, pages: [] };
    scenarios.push(current);
  }
  current.pages.push({ text: row });
}

let readBookSource: any = null;
let audioPlaySource: any = null;
const toastLog: string[] = [];
let verifyExtras = '';
let browserExtras = '';
let routerHook: (() => void) | null = null;
let routerCallCount = 0;
SourceHelp.configureCurrentSources((): any => readBookSource, (): any => audioPlaySource);
SourceHelp.configureToast((m: string): void => { toastLog.push(m); });
SourceVerificationHelp.configureRouter({
  startVerification: (params: any): void => {
    routerCallCount++;
    verifyExtras = 'imageUrl=' + params.imageUrl + '|sourceOrigin=' + params.sourceOrigin
      + '|sourceName=' + params.sourceName + '|sourceType=' + params.sourceType;
    if (routerHook !== null) routerHook();
  },
  startBrowser: (params: any): void => {
    routerCallCount++;
    browserExtras = 'title=' + params.title + '|url=' + params.url + '|sourceOrigin=' + params.sourceOrigin
      + '|sourceName=' + params.sourceName + '|sourceType=' + params.sourceType
      + '|saveResult=' + params.saveResult + '|refetch=' + params.refetchAfterSuccess
      + '|html=' + (params.html === null ? 'null' : params.html);
    if (routerHook !== null) routerHook();
  },
});
SourceVerificationHelp.configureToast((m: string): void => { toastLog.push(m); });

function mkBook(url: string, name: string): any {
  const b = new BookSource();
  b.bookSourceUrl = url;
  b.bookSourceName = name;
  return b;
}
function mkRss(url: string, name: string): any {
  const r = new RssSource();
  r.sourceUrl = url;
  r.sourceName = name;
  return r;
}
function b64(s: string): string { return Buffer.from(s, 'utf8').toString('base64'); }

function reset(): void {
  const st = AM.__state;
  st.books.clear();
  st.rss.clear();
  st.deletedBookKeys.length = 0;
  st.deletedRssKeys.length = 0;
  st.deletedArticles.length = 0;
  st.deletedCacheVars.length = 0;
  st.insertedBooks.length = 0;
  st.insertedRss.length = 0;
  st.enabledBook.length = 0;
  st.enabledRss.length = 0;
  st.upOrderLog.length = 0;
  st.getBookSourceCalls.length = 0;
  st.maxOrder = 0;
  st.minOrder = 0;
  st.hasDuplicateOrder = false;
  st.parts = [];
  CM.__cacheState.clearCount = 0;
  CM.__cacheState.memory.clear();
  CM.__cacheState.file.clear();
  APS.__prefsState.clear();
  DB.__txState.count = 0;
  readBookSource = null;
  audioPlaySource = null;
  toastLog.length = 0;
  LOG.__logState.length = 0;
  verifyExtras = '';
  browserExtras = '';
  routerHook = null;
  routerCallCount = 0;
  SG.__settingsState.other.blockSourceBrowser = false;
  HU.registerMainThreadProvider((): boolean => false);
}
function extrasSummary(extras: string): string {
  return extras === '' ? 'null' : extras;
}
function sleep(ms: number): Promise<void> {
  return new Promise<void>((ok: () => void): void => { setTimeout(ok, ms); });
}

async function main(): Promise<void> {
  // s1 getSource：ReadBook / AudioPlay 快路径 → 书源 DAO → RSS DAO；带 type 重载
  {
    reset();
    const rb = mkBook('a', 'A');
    const ap = mkBook('b', 'B');
    readBookSource = rb;
    audioPlaySource = ap;
    AM.__state.books.set('a', mkBook('a', 'DBa'));
    AM.__state.books.set('c', mkBook('c', 'C'));
    AM.__state.rss.set('d', mkRss('d', 'D'));
    const ga = await SourceHelp.getSource('a');
    const gb = await SourceHelp.getSource('b');
    const gc = await SourceHelp.getSource('c');
    const gd = await SourceHelp.getSource('d');
    const gz = await SourceHelp.getSource('zz');
    const gn = await SourceHelp.getSource(null);
    rec('s1_get_source', 'aIsReadBook=' + (ga === rb));
    rec('s1_get_source', 'bIsAudio=' + (gb === ap));
    rec('s1_get_source', 'cIsBookDb=' + (gc instanceof BookSource && gc.bookSourceUrl === 'c'));
    rec('s1_get_source', 'dIsRssDb=' + (gd instanceof RssSource && gd.sourceUrl === 'd'));
    rec('s1_get_source', 'missingNull=' + (gz === null) + '|nullKeyNull=' + (gn === null));
    const tc = await SourceHelp.getSource('c', 0);
    const td = await SourceHelp.getSource('d', 1);
    const tOther = await SourceHelp.getSource('c', 99);
    const tNull = await SourceHelp.getSource(null, 0);
    rec('s1_get_source', 'typeBook=' + (tc instanceof BookSource) + '|typeRss=' + (td instanceof RssSource)
      + '|typeOtherNull=' + (tOther === null) + '|typeNullKeyNull=' + (tNull === null));
  }

  // s2 deleteSource：按类型分发（书源删书源 / RSS 删源+文章+变量）
  {
    reset();
    SourceConfig.setBookScore('bx', 'N', 'A', 5);
    await SourceHelp.deleteSource('bx', 0);
    const bookRemoved = SourceConfig.getSourceScore('bx') === 0;
    rec('s2_delete_source', 'book=' + AM.__state.deletedBookKeys.join(',') + '|cache='
      + AM.__state.deletedCacheVars.join(',') + '|configRemoved=' + bookRemoved + '|clear='
      + CM.__cacheState.clearCount + '|tx=' + DB.__txState.count);
    reset();
    await SourceHelp.deleteSource('rx', 1);
    rec('s2_delete_source', 'rss=' + AM.__state.deletedRssKeys.join(',') + '|article='
      + AM.__state.deletedArticles.join(',') + '|cache=' + AM.__state.deletedCacheVars.join(',')
      + '|clear=' + CM.__cacheState.clearCount + '|tx=' + DB.__txState.count);
    reset();
    await SourceHelp.deleteSource('zz', 99);
    rec('s2_delete_source', 'other=' + AM.__state.deletedBookKeys.length + ':' + AM.__state.deletedRssKeys.length
      + ':' + CM.__cacheState.clearCount);
  }

  // s3 deleteBookSourceParts：一个事务内逐条内部删除 + 清源变量缓存
  {
    reset();
    SourceConfig.setBookScore('p1', 'N', 'A', 5);
    SourceConfig.setBookScore('p2', 'N', 'A', 5);
    const had = SourceConfig.getSourceScore('p1') > 0 && SourceConfig.getSourceScore('p2') > 0;
    const p1 = new BookSourcePart(); p1.bookSourceUrl = 'p1';
    const p2 = new BookSourcePart(); p2.bookSourceUrl = 'p2';
    await SourceHelp.deleteBookSourceParts([p1, p2]);
    const removed = had && SourceConfig.getSourceScore('p1') === 0 && SourceConfig.getSourceScore('p2') === 0;
    rec('s3_delete_parts', 'book=' + AM.__state.deletedBookKeys.join(',') + '|cache='
      + AM.__state.deletedCacheVars.join(',') + '|configRemoved=' + removed + '|tx=' + DB.__txState.count
      + '|clear=' + CM.__cacheState.clearCount);
  }

  // s4 deleteBookSources：同上（BookSource 列表）
  {
    reset();
    SourceConfig.setBookScore('b1', 'N', 'A', 5);
    SourceConfig.setBookScore('b2', 'N', 'A', 5);
    const had = SourceConfig.getSourceScore('b1') > 0 && SourceConfig.getSourceScore('b2') > 0;
    await SourceHelp.deleteBookSources([mkBook('b1', 'B1'), mkBook('b2', 'B2')]);
    const removed = had && SourceConfig.getSourceScore('b1') === 0 && SourceConfig.getSourceScore('b2') === 0;
    rec('s4_delete_books', 'book=' + AM.__state.deletedBookKeys.join(',') + '|configRemoved=' + removed
      + '|tx=' + DB.__txState.count + '|clear=' + CM.__cacheState.clearCount);
  }

  // s5 deleteBookSource：单条不开事务，仍清缓存与评分
  {
    reset();
    SourceConfig.setBookScore('k1', 'N', 'A', 5);
    const had = SourceConfig.getSourceScore('k1') > 0;
    await SourceHelp.deleteBookSource('k1');
    const removed = had && SourceConfig.getSourceScore('k1') === 0;
    rec('s5_delete_book', 'book=' + AM.__state.deletedBookKeys.join(',') + '|cache='
      + AM.__state.deletedCacheVars.join(',') + '|configRemoved=' + removed + '|tx=' + DB.__txState.count
      + '|clear=' + CM.__cacheState.clearCount);
  }

  // s6 deleteRssSources：外层一个事务，逐条删源+文章+变量
  {
    reset();
    await SourceHelp.deleteRssSources([mkRss('r1', 'R1'), mkRss('r2', 'R2')]);
    rec('s6_delete_rss_sources', 'rss=' + AM.__state.deletedRssKeys.join(',') + '|article='
      + AM.__state.deletedArticles.join(',') + '|cache=' + AM.__state.deletedCacheVars.join(',')
      + '|tx=' + DB.__txState.count + '|clear=' + CM.__cacheState.clearCount);
  }

  // s7 deleteRssSource：单条
  {
    reset();
    await SourceHelp.deleteRssSource('r9');
    rec('s7_delete_rss_source', 'rss=' + AM.__state.deletedRssKeys.join(',') + '|article='
      + AM.__state.deletedArticles.join(',') + '|cache=' + AM.__state.deletedCacheVars.join(',')
      + '|tx=' + DB.__txState.count + '|clear=' + CM.__cacheState.clearCount);
  }

  // s8 enableSource：按类型分发
  {
    reset();
    await SourceHelp.enableSource('bx', 0, true);
    await SourceHelp.enableSource('rx', 1, false);
    await SourceHelp.enableSource('zz', 99, true);
    rec('s8_enable_source', 'book=' + AM.__state.enabledBook.join(',') + '|rss=' + AM.__state.enabledRss.join(','));
  }

  // s9 insertRssSource：18+ 读取资产 base64 列表 → 命中则 toast 并禁止导入
  {
    reset();
    SourceHelp.configure18PlusAsset(b64('18plus.com') + '\n' + b64('bad.org') + '\n');
    await SourceHelp.insertRssSource([mkRss('https://www.18plus.com/x', 'R1'), mkRss('https://ok.example.com/x', 'R2')]);
    SourceHelp.configure18PlusAsset(null);
    rec('s9_insert_rss', 'inserted=' + AM.__state.insertedRss.join(','));
    rec('s9_insert_rss', 'toast=' + toastLog.join(';'));
  }

  // s10 insertBookSource：18+ 拦截 + 插入 + 异步触发 adjustSortNumber（maxOrder>99999）
  {
    reset();
    SourceHelp.configure18PlusAsset(b64('bad.org') + '\n');
    AM.__state.maxOrder = 100000;
    const p1 = new BookSourcePart(); p1.bookSourceUrl = 'p1'; p1.customOrder = 5;
    const p2 = new BookSourcePart(); p2.bookSourceUrl = 'p2'; p2.customOrder = 9;
    AM.__state.parts = [p1, p2];
    await SourceHelp.insertBookSource([mkBook('https://bad.org/x', 'B1'), mkBook('https://good.net/x', 'B2')]);
    await sleep(0);
    SourceHelp.configure18PlusAsset(null);
    rec('s10_insert_book', 'inserted=' + AM.__state.insertedBooks.join(','));
    rec('s10_insert_book', 'toast=' + toastLog.join(';'));
    rec('s10_insert_book', 'upOrder=' + AM.__state.upOrderLog.join(','));
  }

  // s11 adjustSortNumber：三个触发条件（超上限 / 低于下限 / 重复排序）
  {
    reset();
    const a1 = new BookSourcePart(); a1.bookSourceUrl = 'a1'; a1.customOrder = 3;
    AM.__state.parts = [a1];
    AM.__state.maxOrder = 5;
    await SourceHelp.adjustSortNumber();
    rec('s11_adjust_sort', 'noTrigger=' + AM.__state.upOrderLog.length);
    AM.__state.hasDuplicateOrder = true;
    const d1 = new BookSourcePart(); d1.bookSourceUrl = 'd1'; d1.customOrder = 7;
    const d2 = new BookSourcePart(); d2.bookSourceUrl = 'd2'; d2.customOrder = 7;
    AM.__state.parts = [d1, d2];
    await SourceHelp.adjustSortNumber();
    rec('s11_adjust_sort', 'dup=' + AM.__state.upOrderLog.join(','));
    AM.__state.upOrderLog.length = 0;
    AM.__state.hasDuplicateOrder = false;
    AM.__state.minOrder = -100000;
    const m1 = new BookSourcePart(); m1.bookSourceUrl = 'm1'; m1.customOrder = -1;
    const m2 = new BookSourcePart(); m2.bookSourceUrl = 'm2'; m2.customOrder = 2;
    AM.__state.parts = [m1, m2];
    await SourceHelp.adjustSortNumber();
    rec('s11_adjust_sort', 'min=' + AM.__state.upOrderLog.join(','));
  }

  // s12 getVerificationResult（非浏览器）：启动验证码页 + 等待回填，回填由 router 替身触发
  {
    reset();
    routerHook = (): void => {
      SourceVerificationHelp.setResult('bookA', 'CODE1', 'http://img');
      SourceVerificationHelp.checkResult('bookA');
    };
    const src = mkBook('bookA', '源A');
    const ret = await SourceVerificationHelp.getVerificationResult(src, 'http://img', '标题', false);
    rec('s12_no_browser', 'ret=' + ret[0] + '|' + ret[1]);
    rec('s12_no_browser', 'extras=' + extrasSummary(verifyExtras));
    const after = SourceVerificationHelp.getResult('bookA');
    rec('s12_no_browser', 'resultAfter=' + (after === null ? 'null' : 'oops'));
  }

  // s13 内置浏览器：getVerificationResult(useBrowser=true) 透传 saveResult=true / refetchAfterSuccess / html；
  //     startBrowser 默认 saveResult=false / refetch=true / html=null
  {
    reset();
    routerHook = (): void => {
      SourceVerificationHelp.setResult('bookA', 'PAGE1', 'https://final');
      SourceVerificationHelp.checkResult('bookA');
    };
    const src = mkBook('bookA', '源A');
    const ret = await SourceVerificationHelp.getVerificationResult(src, 'https://login', '登录', true, false, '<html>');
    rec('s13_browser', 'ret=' + ret[0] + '|' + ret[1]);
    rec('s13_browser', 'getExtras=' + extrasSummary(browserExtras));
    reset();
    routerHook = (): void => {};
    SourceVerificationHelp.startBrowser(src, 'https://u2', 'T2');
    rec('s13_browser', 'startExtras=' + extrasSummary(browserExtras));
  }

  // s14 浏览器被禁：getVerificationResult 抛 NoStackTraceException + toast + debug 日志；
  //     startBrowser 仅 toast 不启动
  {
    reset();
    SG.__settingsState.other.blockSourceBrowser = true;
    const src = mkBook('bookA', '源A');
    let threw = false;
    let msg = '';
    try {
      await SourceVerificationHelp.getVerificationResult(src, 'https://u', 'T', true);
    } catch (e) {
      threw = true;
      msg = (e as Error).message;
    }
    rec('s14_blocked', 'blockedGet=' + threw + '|msg=' + msg);
    const lastLog = LOG.__logState.length > 0 ? LOG.__logState[LOG.__logState.length - 1] : 'null';
    rec('s14_blocked', 'extrasCount=' + routerCallCount + '|toast=' + toastLog.join(';') + '|debug=' + lastLog);
    reset();
    SG.__settingsState.other.blockSourceBrowser = true;
    const before = routerCallCount;
    SourceVerificationHelp.startBrowser(src, 'https://u', 'T');
    rec('s14_blocked', 'blockedStart=' + (routerCallCount === before) + '|toast=' + toastLog.join(';'));
    SG.__settingsState.other.blockSourceBrowser = false;
  }

  // s15 参数/线程校验：null source、url 过长、主线程调用
  {
    reset();
    const src = mkBook('bookA', '源A');
    const out: string[] = [];
    try {
      await SourceVerificationHelp.getVerificationResult(null, 'u', 't', false);
    } catch (e) {
      out.push('getNull=' + (e as Error).message);
    }
    try {
      SourceVerificationHelp.startBrowser(null, 'u', 't');
    } catch (e) {
      out.push('startNull=' + (e as Error).message);
    }
    const longUrl = 'x'.repeat(64 * 1024);
    try {
      await SourceVerificationHelp.getVerificationResult(src, longUrl, 't', false);
    } catch (e) {
      out.push('getLong=' + (e as Error).message);
    }
    try {
      SourceVerificationHelp.startBrowser(src, longUrl, 't');
    } catch (e) {
      out.push('startLong=' + (e as Error).message);
    }
    HU.registerMainThreadProvider((): boolean => true);
    try {
      await SourceVerificationHelp.getVerificationResult(src, 'u', 't', false);
    } catch (e) {
      out.push('mainThread=' + (e as Error).message);
    }
    HU.registerMainThreadProvider((): boolean => false);
    rec('s15_errors', out.join(';'));
  }

  // s16 结果暂存：setResult/getResult/clearResult/checkResult（无结果时写入空串）
  {
    reset();
    SourceVerificationHelp.setResult('k', 'v', 'http://u');
    const r = SourceVerificationHelp.getResult('k');
    rec('s16_result_helpers', 'get=' + (r === null ? 'null' : r[0] + '|' + r[1]));
    SourceVerificationHelp.clearResult('k');
    rec('s16_result_helpers', 'cleared=' + (SourceVerificationHelp.getResult('k') === null));
    SourceVerificationHelp.setResult('k2', 'v2');
    const r2 = SourceVerificationHelp.getResult('k2');
    rec('s16_result_helpers', "defaultUrl='" + (r2 === null ? 'null' : r2[0]) + "'|" + (r2 === null ? 'null' : r2[1]));
    SourceVerificationHelp.checkResult('k3');
    const r3 = SourceVerificationHelp.getResult('k3');
    rec('s16_result_helpers', "checkNoResult='" + (r3 === null ? 'null' : r3[0]) + "'|'"
      + (r3 === null ? 'null' : r3[1]) + "'");
  }

  // s17 验证结果为空串：checkResult 写入空串后 getVerificationResult 抛「验证结果为空」并清结果
  {
    reset();
    routerHook = (): void => { SourceVerificationHelp.checkResult('bookA'); };
    const src = mkBook('bookA', '源A');
    let threw = false;
    let msg = '';
    try {
      await SourceVerificationHelp.getVerificationResult(src, 'u', 't', false);
    } catch (e) {
      threw = true;
      msg = (e as Error).message;
    }
    rec('s17_empty_result', 'threw=' + threw + '|msg=' + msg
      + '|resultAfter=' + (SourceVerificationHelp.getResult('bookA') === null));
  }

  const target = join(REPO, 'out', 'case', 'help-h5-source-help', 'actual.json');
  const outfs = await import('node:fs');
  outfs.mkdirSync(dirname(target), { recursive: true });
  outfs.writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: unknown[] }): number => n + s.pages.length, 0), target }) + '\n');
}
main().catch((error) => { console.error(error); process.exit(1); });
