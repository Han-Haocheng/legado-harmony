#!/usr/bin/env node
/**
 * cases/refresh-toc-usecase/run.mjs —— 书架「检查更新」（RefreshToc）后端链路证据。
 *
 * 被测物（产品真身，非转写）：
 *   entry/src/main/ets/domain/usecase/RefreshTocUseCase.ets   （用例本体，1:1 端口化落地）
 *   entry/src/main/ets/ui/main/bookshelf/RefreshTocPorts.ets  （端口装配）
 *   entry/src/main/ets/ui/main/bookshelf/BookshelfViewModel.ets（并发/汇报调用点）
 * 上游对照：app/src/main/java/io/legado/app/domain/usecase/RefreshTocUseCase.kt
 *   （pin 2e2c63c3a7d2786719919fd0b11a197af9cf29bd；本机工作副本 LEGADO_UPSTREAM）
 *
 * 阶段：
 *   s1 upstream-diff   去注释后逐步骤序号对齐（上游 .kt 与本端 .ets 的调用序列必须相同）
 *   s2 source-checks   源级判据：调用点不再 toast 占位 / 接线到用例 / 并发常量与上游同值
 *   s3 behavior        行为重放：把产品 .ets 逐字复制成 .ts（只改写 import 指向替身），
 *                      用假端口驱动 6 个场景，断言「落库调用序 + 返回值读数 + 失败标 updateError」
 *
 * 证据边界（不许夸大）：
 *   - s1 只证明步骤序与上游一致，不证明 Kotlin 语义逐位等价（无 golden）。
 *   - s3 的替身面：Book / BookChapter / BookSource / BookType / addType / removeType 是替身；
 *     WebBook、BookHelp、ReadBook、applyTagGroupRulesForBook 全为假端口。
 *     因此 s3 只覆盖「用例编排 + 端口调用序 + 结果读数」，不覆盖目录抓取/规则解析/落库真身。
 *   - 该 case 是 mode=runner（gate-harmony-slice 按非切片排除，不计切片进度），
 *     与 resolve-bookshelf-conflict-usecase 的 golden 证据不同级。
 *
 * 用法（仓根）：
 *   node cases/refresh-toc-usecase/run.mjs [--stage all|s1|s2|s3] [--json]
 * 退出码：0 = 全 PASS（上游缺失时 s1 SKIP，exit 0）；1 = 有 FAIL；2 = 用法。
 */
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const REPO = fileURLToPath(new URL('../../', import.meta.url));
const CASE = join(REPO, 'cases', 'refresh-toc-usecase');
const OUT = join(REPO, 'out', 'refresh-toc-usecase');
const ETS_USE_CASE = join(REPO, 'entry/src/main/ets/domain/usecase/RefreshTocUseCase.ets');
const ETS_PORTS = join(REPO, 'entry/src/main/ets/ui/main/bookshelf/RefreshTocPorts.ets');
const ETS_VM = join(REPO, 'entry/src/main/ets/ui/main/bookshelf/BookshelfViewModel.ets');
const ETS_SCREEN = join(REPO, 'entry/src/main/ets/ui/main/bookshelf/BookshelfScreen.ets');
const UPSTREAM = process.env.LEGADO_UPSTREAM || '/mnt/d/Project/legado-with-MD3';
const UP_USE_CASE = join(UPSTREAM, 'app/src/main/java/io/legado/app/domain/usecase/RefreshTocUseCase.kt');
const UP_APP_CONST = join(UPSTREAM, 'app/src/main/java/io/legado/app/constant/AppConst.kt');

const STAGES = ['s1', 's2', 's3'];
const USAGE = 'usage: node cases/refresh-toc-usecase/run.mjs [--stage all|s1|s2|s3] [--json]';

function usageFail(msg) {
  process.stderr.write('run.mjs: ' + msg + '\n' + USAGE + '\n');
  process.exit(2);
}

const argv = process.argv.slice(2);
const args = { stage: 'all', json: false };
for (let i = 0; i < argv.length; i++) {
  const a = argv[i];
  if (a === '--stage') {
    const v = argv[++i];
    if (v !== 'all' && STAGES.indexOf(v) < 0) usageFail('unknown stage: ' + v);
    args.stage = v;
  } else if (a === '--json') {
    args.json = true;
  } else if (a === '--update') {
    // runner 契约的 --update：本 case 无 golden 文件，接受但无操作
  } else if (a === '-h' || a === '--help') {
    process.stdout.write(USAGE + '\n');
    process.exit(0);
  } else {
    usageFail('unknown arg: ' + a);
  }
}
const wanted = args.stage === 'all' ? STAGES : [args.stage];

/** 去注释：行注释 + 块注释（两侧源码都没有「字符串里出现注释符」的情形，已目视核对） */
function stripComments(text) {
  return text.replace(/\/\*[\s\S]*?\*\//g, ' ').replace(/\/\/[^\n]*/g, ' ');
}

/** 步骤锚点：两侧同名/同义的调用序列，顺序与出现次数都必须一致 */
function stepTokens(text) {
  const patterns = [
    ['getBook', /\bgetBook\b/g],
    ['getBookSource', /\bgetBookSource\b/g],
    ['isUpError', /\bisUpError\b/g],
    ['book.copy', /copyOf\(|\.copy\(\)/g],
    ['tocUrl-empty', /tocUrl\.isBlank\(\)|tocUrl\.length === 0/g],
    ['getBookInfoAwait', /\bgetBookInfoAwait\b/g],
    ['runPreUpdateJs', /\brunPreUpdateJs\b/g],
    ['getChapterListAwait', /\bgetChapterListAwait\b/g],
    ['book.sync', /\.sync\(/g],
    ['removeType', /\bremoveType\b/g],
    ['applyTagGroupRulesForBook', /\bapplyTagGroupRulesForBook\b/g],
    ['bookUrl-same', /bookUrl === bookUrl|bookUrl == bookUrl/g],
    ['replace', /\.replace\(/g],
    ['updateCacheFolder', /\bupdateCacheFolder\b/g],
    ['deleteChaptersByBook', /\bdeleteChaptersByBook\b/g],
    ['insertChapters', /\binsertChapters\b/g],
    ['update(Db)', /\bupdate\(/g],
    ['addType', /\baddType\b/g],
    ['onChapterListUpdated', /\bonChapterListUpdated\b/g],
    ['onSuccess', /\bonSuccess\b/g]
  ];
  const hits = [];
  for (const entry of patterns) {
    const name = entry[0];
    const re = entry[1];
    re.lastIndex = 0;
    let m = re.exec(text);
    while (m !== null) {
      hits.push({ at: m.index, name });
      m = re.exec(text);
    }
  }
  hits.sort((a, b) => a.at - b.at);
  return hits.map((h) => h.name);
}

function stageS1() {
  if (!existsSync(UP_USE_CASE)) {
    return { pass: true, skipped: true, items: 0, detail: 'SKIP upstream missing: ' + UP_USE_CASE };
  }
  // 只扫 execute 方法体（本端 markUpdateError 紧随其后 = 上游 onFailure）：
  // 文件头 import 与端口接口声明里的同名 token 会污染顺序，必须切片。
  const ets = readFileSync(ETS_USE_CASE, 'utf8');
  const kt = readFileSync(UP_USE_CASE, 'utf8');
  const etsBody = 'async execute(' + ets.split('async execute(')[1];
  const ktBody = 'suspend fun execute(' + kt.split('suspend fun execute(')[1];
  const a = stepTokens(stripComments(etsBody));
  const b = stepTokens(stripComments(ktBody));
  const same = a.join(',') === b.join(',');
  return {
    pass: same,
    items: a.length,
    skipped: false,
    detail: same
      ? 'step order matches upstream (' + a.length + ' anchors)'
      : 'FAIL order differs | ets=' + a.join(',') + ' | upstream=' + b.join(',')
  };
}

function stageS2() {
  const checks = [];
  const vm = readFileSync(ETS_VM, 'utf8');
  const screen = readFileSync(ETS_SCREEN, 'utf8');
  const usecase = readFileSync(ETS_USE_CASE, 'utf8');
  const ports = readFileSync(ETS_PORTS, 'utf8');
  const noToast = !vm.includes('检查更新尚未移植') && !screen.includes('检查更新尚未移植');
  checks.push({ name: 'no-placeholder-toast', pass: noToast, detail: noToast ? 'no match for 检查更新尚未移植' : 'FAIL placeholder toast still present' });
  const wired = screen.includes('checkUpdateAll') && vm.includes('refreshTocUseCase().execute');
  checks.push({ name: 'wired-to-usecase', pass: wired, detail: wired ? 'screen -> viewmodel -> RefreshTocUseCase' : 'FAIL call chain broken' });
  let maxThread = -1;
  if (existsSync(UP_APP_CONST)) {
    const m = /MAX_THREAD\s*=\s*(\d+)/.exec(readFileSync(UP_APP_CONST, 'utf8'));
    maxThread = m === null ? -1 : Number(m[1]);
  }
  const local = /REFRESH_TOC_MAX_THREAD: number = (\d+)/.exec(vm);
  const localValue = local === null ? -1 : Number(local[1]);
  const clampOk = maxThread > 0 && localValue === maxThread;
  checks.push({ name: 'concurrency-clamp', pass: clampOk, detail: 'upstream MAX_THREAD=' + maxThread + ' local=' + localValue });
  const reports = vm.includes('检查更新完成：') && vm.includes('本失败（');
  checks.push({ name: 'non-silent-result', pass: reports, detail: reports ? 'summary toast carries success/new/failure counts' : 'FAIL no assertable summary' });
  const portsOk = ['getBook(', 'update(', 'replace(', 'deleteChaptersByBook(', 'insertChapters(', 'getBookSource(', 'getBookInfoAwait(', 'runPreUpdateJs(', 'getChapterListAwait(', 'sync(', 'updateCacheFolder(', 'applyTagGroupRulesForBook(', 'onChapterListUpdated(']
    .every((sig) => ports.includes(sig));
  checks.push({ name: 'ports-complete', pass: portsOk, detail: portsOk ? 'all upstream calls have a port' : 'FAIL a port is missing' });
  const usecaseMark = usecase.includes('markUpdateError') && usecase.includes('BookType.updateError');
  checks.push({ name: 'failure-marks-updateError', pass: usecaseMark, detail: usecaseMark ? 'failure path marks BookType.updateError' : 'FAIL failure path silent' });
  const passed = checks.filter((c) => c.pass).length;
  return { pass: passed === checks.length, items: checks.length, assertions: checks, detail: passed + '/' + checks.length + ' checks passed' };
}

const STUBS = [
  "export class BookType {",
  "  static readonly updateError: number = 0b10000;",
  "  static readonly local: number = 0b10;",
  "}",
  "export class BookChapter {",
  "  title: string = '';",
  "  url: string = '';",
  "  index: number = 0;",
  "  constructor(title: string) { this.title = title; }",
  "}",
  "export class BookSource {",
  "  bookSourceUrl: string = '';",
  "  constructor(url: string) { this.bookSourceUrl = url; }",
  "}",
  "export class Book {",
  "  bookUrl: string = '';",
  "  tocUrl: string = '';",
  "  origin: string = '';",
  "  name: string = '';",
  "  author: string = '';",
  "  type: number = 0;",
  "  totalChapterNum: number = 0;",
  "  lastCheckCount: number = 0;",
  "  latestChapterTitle: string | null = null;",
  "  durChapterIndex: number = 0;",
  "  durChapterTitle: string | null = null;",
  "  durChapterPos: number = 0;",
  "  durChapterTime: number = 0;",
  "  canUpdate: boolean = true;",
  "  readConfig: object | null = null;",
  "  static isUpError(book: Book): boolean { return (book.type & BookType.updateError) !== 0; }",
  "  static isLocal(book: Book): boolean { return (book.type & BookType.local) !== 0; }",
  "  static copyOf(other: Book): Book { return Object.assign(new Book(), other); }",
  "}",
  "export function addType(book: Book, types: number): void { book.type = book.type | types; }",
  "export function removeType(book: Book, type: number): void { book.type = book.type & ~type; }",
  ""
].join('\n');

/** 把产品 .ets 逐字复制成 .ts：只改写 import 指向（实体/常量/扩展/跨用例函数 -> 替身模块） */
function materialize() {
  const srcDir = join(OUT, 'src');
  mkdirSync(srcDir, { recursive: true });
  const text = readFileSync(ETS_USE_CASE, 'utf8');
  const rewritten = text
    .replace("from '../../data/entities/Book';", "from './stubs.ts';")
    .replace("from '../../data/entities/BookChapter';", "from './stubs.ts';")
    .replace("from '../../data/entities/BookSource';", "from './stubs.ts';")
    .replace("from '../../constant/BookType';", "from './stubs.ts';")
    .replace("from '../../help/book/BookExtensions';", "from './stubs.ts';")
    .replace("from './ResolveBookshelfConflictUseCase';", "from './stubs.ts';");
  writeFileSync(join(srcDir, 'RefreshTocUseCase.ts'), rewritten);
  writeFileSync(join(srcDir, 'stubs.ts'), STUBS);
  return { srcDir };
}

async function stageS3() {
  const materialized = materialize();
  const stubMod = await import(pathToFileURL(join(materialized.srcDir, 'stubs.ts')).href);
  const mod = await import(pathToFileURL(join(materialized.srcDir, 'RefreshTocUseCase.ts')).href);
  const RefreshTocUseCase = mod.RefreshTocUseCase;
  const Book = stubMod.Book;

  const assertions = [];
  const addCheck = (name, pass, detail) => assertions.push({ name, pass, detail: detail === undefined ? '' : detail });
  const chaptersOf = (n) => { const out = []; for (let i = 0; i < n; i++) out.push(new stubMod.BookChapter('ch' + i)); return out; };

  function makeBook(url, total) {
    const b = new Book();
    b.bookUrl = url;
    b.origin = 'source-a';
    b.name = 'book-a';
    b.author = 'author-a';
    b.tocUrl = 'http://toc';
    b.totalChapterNum = total;
    b.lastCheckCount = 0;
    b.canUpdate = true;
    return b;
  }

  function harness(opts) {
    const log = [];
    const store = { book: opts.book };
    const toc = opts.chapters === undefined ? chaptersOf(3) : opts.chapters;
    const ports = {
      bookRepository: {
        async getBook(url) { log.push('getBook:' + url); return store.book; },
        async update(book) {
          log.push('update:' + book.bookUrl + ':toc=' + book.totalChapterNum + ':new=' + book.lastCheckCount + ':err=' + ((book.type & 0b10000) !== 0));
        },
        async replace(oldBook, newBook) { log.push('replace:' + oldBook.bookUrl + '->' + newBook.bookUrl); },
        async deleteChaptersByBook(url) { log.push('delete:' + url); },
        async insertChapters(url, chapters) { log.push('insert:' + url + ':' + chapters.length); }
      },
      bookSourceRepository: { async getBookSource(key) { log.push('getBookSource:' + key); return opts.source; } },
      webBook: {
        async getBookInfoAwait(source, book) { log.push('getBookInfoAwait'); book.bookUrl = 'book-new'; book.tocUrl = 'http://toc-new'; return book; },
        async runPreUpdateJs(source, book) { log.push('runPreUpdateJs'); },
        async getChapterListAwait(source, book) {
          log.push('getChapterListAwait');
          if (opts.tocFails === true) { throw new Error('toc fetch failed'); }
          if (toc.length > book.totalChapterNum) { book.lastCheckCount = toc.length - book.totalChapterNum; }
          book.totalChapterNum = toc.length;
          return toc;
        }
      },
      bookSync: { async sync(book, oldBook) { log.push('sync'); book.durChapterTime = 111; book.durChapterPos = 7; } },
      help: { async updateCacheFolder(oldBook, newBook) { log.push('updateCacheFolder'); } },
      tagGroupRules: { async applyTagGroupRulesForBook(book) { log.push('applyTagGroupRulesForBook'); } },
      readBook: { onChapterListUpdated(book) { log.push('onChapterListUpdated'); return opts.reader === true; } },
      log: { put(message) { log.push('log:' + message.split('\n')[0]); } }
    };
    const useCase = new RefreshTocUseCase(ports.bookRepository, ports.bookSourceRepository, ports.webBook,
      ports.bookSync, ports.help, ports.tagGroupRules, ports.readBook, ports.log);
    return { useCase, log, store };
  }

  // 场景 1：命中书源，目录 5 章（原 3 章）→ update 带新章数落库，再删旧目录、插新目录
  {
    const h = harness({ book: makeBook('book-a', 3), source: { bookSourceUrl: 'source-a' }, chapters: chaptersOf(5), reader: false });
    const result = await h.useCase.execute('book-a');
    addCheck('s3.1 success', result.success === true, result.errorMessage);
    addCheck('s3.1 persisted', h.log.some((l) => l === 'update:book-a:toc=5:new=2:err=false'), h.log.join(' | '));
    const deleteAt = h.log.indexOf('delete:book-a');
    const insertAt = h.log.findIndex((l) => l.indexOf('insert:book-a:5') === 0);
    addCheck('s3.1 delete-before-insert', deleteAt >= 0 && insertAt > deleteAt, 'delete@' + deleteAt + ' insert@' + insertAt);
    addCheck('s3.1 sync-before-update', h.log.indexOf('sync') >= 0 && h.log.indexOf('sync') < h.log.indexOf('update:book-a:toc=5:new=2:err=false'), h.log.join(' | '));
    addCheck('s3.1 result-readings', result.totalChapterNum === 5 && result.newChapterCount === 2, 'toc=' + result.totalChapterNum + ' new=' + result.newChapterCount);
    addCheck('s3.1 warning-not-silent', result.warnings.length === 1, JSON.stringify(result.warnings));
  }

  // 场景 2：书不在库 → 上游 Exception("Book not found")，不动库
  {
    const h = harness({ book: null, source: { bookSourceUrl: 'source-a' }, chapters: chaptersOf(3) });
    const result = await h.useCase.execute('book-missing');
    addCheck('s3.2 book-not-found', result.success === false && result.errorMessage === 'Book not found', result.errorMessage);
    addCheck('s3.2 no-db-write', !h.log.some((l) => l.indexOf('update:') === 0 || l.indexOf('insert:') === 0), h.log.join(' | '));
  }

  // 场景 3：书源缺失且未标过 updateError → 标 updateError 落库 + Exception("Source not found")
  {
    const h = harness({ book: makeBook('book-b', 3), source: null, chapters: chaptersOf(3) });
    const result = await h.useCase.execute('book-b');
    addCheck('s3.3 source-not-found', result.success === false && result.errorMessage === 'Source not found', result.errorMessage);
    const updates = h.log.filter((l) => l.indexOf('update:') === 0);
    addCheck('s3.3 marks-updateError', updates.length === 2 && updates.every((l) => l.indexOf('err=true') > 0), updates.join(' | '));
  }

  // 场景 4：书源缺失但已标 updateError → 不重复写库（上游 if (!book.isUpError) 守卫）
  {
    const b = makeBook('book-c', 3);
    b.type = 0b10000;
    const h = harness({ book: b, source: null, chapters: chaptersOf(3) });
    const result = await h.useCase.execute('book-c');
    addCheck('s3.4 already-upError', result.success === false && result.errorMessage === 'Source not found', result.errorMessage);
    const updates = h.log.filter((l) => l.indexOf('update:') === 0);
    addCheck('s3.4 guard-skips-pre-write', updates.length === 1 && updates[0].indexOf('err=true') > 0, updates.join(' | '));
  }

  // 场景 5：详情刷新改了 bookUrl → replace(old,new) + updateCacheFolder + 删旧 url、插新 url
  {
    const h = harness({ book: makeBook('book-old', 2), source: { bookSourceUrl: 'source-a' }, chapters: chaptersOf(6), reader: true });
    h.store.book.tocUrl = '';
    const result = await h.useCase.execute('book-old');
    addCheck('s3.5 url-change-success', result.success === true, result.errorMessage);
    addCheck('s3.5 replace-new-url', h.log.indexOf('replace:book-old->book-new') >= 0, h.log.join(' | '));
    addCheck('s3.5 cache-folder-after-replace', h.log.indexOf('updateCacheFolder') > h.log.indexOf('replace:book-old->book-new'), h.log.join(' | '));
    addCheck('s3.5 old-deleted-new-inserted', h.log.indexOf('delete:book-old') >= 0 && h.log.some((l) => l.indexOf('insert:book-new:6') === 0), h.log.join(' | '));
    addCheck('s3.5 no-update-on-new-url', !h.log.some((l) => l.indexOf('update:') === 0), h.log.join(' | '));
  }

  // 场景 6：目录抓取抛错 → 失败落 updateError（不静默）
  {
    const h = harness({ book: makeBook('book-d', 3), source: { bookSourceUrl: 'source-a' }, chapters: chaptersOf(3), tocFails: true });
    const result = await h.useCase.execute('book-d');
    addCheck('s3.6 toc-failure-result', result.success === false && result.errorMessage === 'toc fetch failed', result.errorMessage);
    addCheck('s3.6 marks-updateError', h.log.some((l) => l === 'update:book-d:toc=3:new=0:err=true'), h.log.join(' | '));
    addCheck('s3.6 no-insert', !h.log.some((l) => l.indexOf('insert:') === 0), h.log.join(' | '));
  }

  const passed = assertions.filter((a) => a.pass).length;
  return { pass: passed === assertions.length, items: assertions.length, scenarios: 6, assertions, detail: passed + '/' + assertions.length + ' assertions passed' };
}

const results = {};
if (wanted.indexOf('s1') >= 0) { results.s1 = stageS1(); }
if (wanted.indexOf('s2') >= 0) { results.s2 = stageS2(); }
if (wanted.indexOf('s3') >= 0) { results.s3 = await stageS3(); }

const keys = Object.keys(results);
const pass = keys.every((k) => results[k].pass === true);
const items = keys.reduce((n, k) => n + (results[k].items || 0), 0);
const evidence = { case: 'refresh-toc-usecase', pass, items, stages: results };
mkdirSync(OUT, { recursive: true });
writeFileSync(join(OUT, 'evidence.json'), JSON.stringify(evidence, null, 2) + '\n');
if (args.json) {
  process.stdout.write(JSON.stringify(evidence) + '\n');
} else {
  for (const k of keys) { process.stdout.write(k + ': ' + (results[k].pass ? 'PASS' : 'FAIL') + ' - ' + results[k].detail + '\n'); }
  process.stdout.write('result: ' + (pass ? 'PASS' : 'FAIL') + ' (items=' + items + ')\n');
}
process.exit(pass ? 0 : 1);
