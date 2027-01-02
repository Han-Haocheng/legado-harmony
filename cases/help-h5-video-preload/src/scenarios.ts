// cases/help-h5-video-preload/src/scenarios.ts —— 重放（help 批 H5：VideoBookPreloader）
// 驱动逻辑与 harness/Main.kt 逐场景同构；被测逻辑只在 .tmp/tree 下的产品真身 .ts。
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');
const MOD = await import(join(ETS, 'help/book/VideoBookPreloader.ts'));
const VideoBookPreloader = MOD.VideoBookPreloader;

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];
let current: { scenario: string; pages: { text: string }[] } | null = null;
function rec(scenario: string, row: string): void {
  if (current === null || current.scenario !== scenario) {
    current = { scenario, pages: [] };
    scenarios.push(current);
  }
  current.pages.push({ text: row });
}

const log: string[] = [];
const calls = { getBook: 0, getChapterList: 0, getBookSource: 0, loadInfo: 0, loadChapters: 0, replace: 0 };
let bookDaoBooks = new Map<string, any>();
let bookDaoThrows = false;
let existingChapters = new Map<string, any[]>();
let sources = new Map<string, any>();
let infoHook: (source: any, book: any) => void = (): void => {};
let chapterResults: () => any[] = (): any[] => [];
let chaptersThrows = false;
let lastOld = '<none>';
let lastBook = '<none>';
let lastIndices: number[] = [];

const deps = {
  getBook: async (bookUrl: string): Promise<any> => {
    calls.getBook++;
    log.push('getBook');
    if (bookDaoThrows) throw new Error('getBook fail');
    const found = bookDaoBooks.get(bookUrl);
    return found === undefined ? null : found;
  },
  getChapterList: async (bookUrl: string): Promise<any[]> => {
    calls.getChapterList++;
    log.push('getChapterList');
    const found = existingChapters.get(bookUrl);
    return found === undefined ? [] : found;
  },
  getBookSource: async (origin: string): Promise<any> => {
    calls.getBookSource++;
    log.push('getBookSource');
    const found = sources.get(origin);
    return found === undefined ? null : found;
  },
  loadBookInfo: async (source: any, book: any): Promise<void> => {
    calls.loadInfo++;
    log.push('loadBookInfo');
    infoHook(source, book);
  },
  loadChapters: async (source: any, book: any): Promise<any[]> => {
    calls.loadChapters++;
    log.push('loadChapters');
    if (chaptersThrows) throw new Error('loadChapters fail');
    return chapterResults();
  },
  replaceChaptersAndUpdateBook: async (book: any, chapters: any[], oldBookUrl: string): Promise<void> => {
    calls.replace++;
    lastOld = oldBookUrl;
    lastBook = book.bookUrl;
    lastIndices = chapters.map((c: any): number => c.index);
    log.push('replaceChaptersAndUpdateBook');
  },
};
VideoBookPreloader.configure(deps);

function videoBook(bookUrl: string, tocUrl: string, origin: string): any {
  return { bookUrl, tocUrl, origin, type: 4 };
}
function chapter(title: string, index: number = 0): any {
  return { title, index, url: '', bookUrl: '' };
}
function reset(): void {
  log.length = 0;
  calls.getBook = 0;
  calls.getChapterList = 0;
  calls.getBookSource = 0;
  calls.loadInfo = 0;
  calls.loadChapters = 0;
  calls.replace = 0;
  bookDaoBooks = new Map<string, any>();
  bookDaoThrows = false;
  existingChapters = new Map<string, any[]>();
  sources = new Map<string, any>();
  infoHook = (): void => {};
  chapterResults = (): any[] => [];
  chaptersThrows = false;
  lastOld = '<none>';
  lastBook = '<none>';
  lastIndices = [];
}
async function runOne(url: string): Promise<void> {
  VideoBookPreloader.preload(url);
  await VideoBookPreloader.whenIdle();
}

async function main(): Promise<void> {
  const source = { bookSourceUrl: 's1', bookSourceName: '' };

  // s1 非视频书直接返回
  reset();
  bookDaoBooks.set('t1', { bookUrl: 't1', tocUrl: '', origin: 's1', type: 8 });
  existingChapters.set('t1', [chapter('existing')]);
  sources.set('s1', source);
  await runOne('t1');
  rec('s1_not_video', 'calls=' + log.join(','));
  rec('s1_not_video', 'replace=' + calls.replace);

  // s2 书不存在
  reset();
  await runOne('none');
  rec('s2_book_missing', 'calls=' + log.join(','));
  rec('s2_book_missing', 'replace=' + calls.replace);

  // s3 已有目录不重复拉取
  reset();
  bookDaoBooks.set('v3', videoBook('v3', '', 's1'));
  existingChapters.set('v3', [chapter('existing')]);
  sources.set('s1', source);
  await runOne('v3');
  rec('s3_existing_chapters', 'calls=' + log.join(','));
  rec('s3_existing_chapters', 'replace=' + calls.replace);

  // s4 书源不存在
  reset();
  bookDaoBooks.set('v4', videoBook('v4', '', 'missing-src'));
  await runOne('v4');
  rec('s4_source_missing', 'calls=' + log.join(','));
  rec('s4_source_missing', 'replace=' + calls.replace);

  // s5 tocUrl 为空：先 loadBookInfo 再 loadChapters；index 逐项改写；oldBookUrl 取 loadBookInfo 之前
  reset();
  bookDaoBooks.set('v5', videoBook('v5', '', 's1'));
  sources.set('s1', source);
  chapterResults = (): any[] => [chapter('c1', 9), chapter('c2', 9), chapter('c3', 9)];
  await runOne('v5');
  rec('s5_preload_flow', 'calls=' + log.join(','));
  rec('s5_preload_flow', 'info=' + calls.loadInfo + '|chapters=' + calls.loadChapters);
  rec('s5_preload_flow', 'replace=' + calls.replace + '|old=' + lastOld + '|book=' + lastBook);
  rec('s5_preload_flow', 'indices=' + lastIndices.join(','));

  // s6 tocUrl 已存在：跳过 loadBookInfo
  reset();
  bookDaoBooks.set('v6', videoBook('v6', 'https://toc', 's1'));
  sources.set('s1', source);
  chapterResults = (): any[] => [chapter('c1'), chapter('c2')];
  await runOne('v6');
  rec('s6_toc_present', 'calls=' + log.join(','));
  rec('s6_toc_present', 'info=' + calls.loadInfo + '|chapters=' + calls.loadChapters);
  rec('s6_toc_present', 'indices=' + lastIndices.join(','));

  // s7 loadChapters 返回空：不落库
  reset();
  bookDaoBooks.set('v7', videoBook('v7', 'https://toc', 's1'));
  sources.set('s1', source);
  chapterResults = (): any[] => [];
  await runOne('v7');
  rec('s7_empty_chapters', 'calls=' + log.join(','));
  rec('s7_empty_chapters', 'replace=' + calls.replace);

  // s8 幂等：同一本书预取完成前重复调用只跑一次；完成后可再次预取
  reset();
  bookDaoBooks.set('v8', videoBook('v8', 'https://toc', 's1'));
  sources.set('s1', source);
  chapterResults = (): any[] => [chapter('c1')];
  VideoBookPreloader.preload('v8');
  VideoBookPreloader.preload('v8');
  await VideoBookPreloader.whenIdle();
  rec('s8_dedup', 'getBookCalls=' + calls.getBook);
  rec('s8_dedup', 'replaceAfterDup=' + calls.replace);
  await runOne('v8');
  rec('s8_dedup', 'getBookAfterSecond=' + calls.getBook + '|replaceAfterSecond=' + calls.replace);

  // s9 getBook 抛错：吞掉、不落库、runningKeys 清掉后可重试
  reset();
  bookDaoBooks.set('v9', videoBook('v9', 'https://toc', 's1'));
  bookDaoThrows = true;
  let escaped = '';
  try {
    await runOne('v9');
  } catch (e) {
    escaped = (e as Error).message;
  }
  rec('s9_failure_swallowed', 'escaped=' + escaped);
  rec('s9_failure_swallowed', 'getBookCalls=' + calls.getBook + '|replace=' + calls.replace);
  bookDaoThrows = false;
  sources.set('s1', source);
  chapterResults = (): any[] => [chapter('c1')];
  await runOne('v9');
  rec('s9_failure_swallowed', 'retryGetBookCalls=' + calls.getBook + '|retryReplace=' + calls.replace);

  // s10 loadChapters 抛错：吞掉、不落库、可重试
  reset();
  bookDaoBooks.set('v10', videoBook('v10', 'https://toc', 's1'));
  sources.set('s1', source);
  chaptersThrows = true;
  escaped = '';
  try {
    await runOne('v10');
  } catch (e) {
    escaped = (e as Error).message;
  }
  rec('s10_load_failure', 'escaped=' + escaped);
  rec('s10_load_failure', 'calls=' + log.join(','));
  rec('s10_load_failure', 'replace=' + calls.replace);
  chaptersThrows = false;
  chapterResults = (): any[] => [chapter('c1')];
  await runOne('v10');
  rec('s10_load_failure', 'retryReplace=' + calls.replace);

  // s11 loadBookInfo 改写 bookUrl：oldBookUrl 仍是改写前值；replace 携带改写后 book.bookUrl
  reset();
  const v11 = videoBook('oldUrl', '', 's1');
  bookDaoBooks.set('oldUrl', v11);
  sources.set('s1', source);
  infoHook = (s: any, book: any): void => { book.bookUrl = 'newUrl'; book.tocUrl = 'https://newtoc'; };
  chapterResults = (): any[] => [chapter('c1')];
  await runOne('oldUrl');
  rec('s11_old_book_url', 'old=' + lastOld + '|book=' + lastBook);

  const target = join(REPO, 'out', 'case', 'help-h5-video-preload', 'actual.json');
  const outfs = await import('node:fs');
  outfs.mkdirSync(dirname(target), { recursive: true });
  outfs.writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
  process.stdout.write(JSON.stringify({ ok: true, scenarios: scenarios.length, pages: scenarios.reduce((n: number, s: { pages: unknown[] }): number => n + s.pages.length, 0), target }) + '\n');
}
main().catch((error) => { console.error(error); process.exit(1); });
