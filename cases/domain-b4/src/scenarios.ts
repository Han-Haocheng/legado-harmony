// cases/domain-b4/src/scenarios.ts —— stages[1]：domain 批 4 的 6 场景重放。
// 驱动逻辑与 cases/domain-b4/harness/Main.kt 逐场景同构；被测面只 import .tmp/tree 下的产品真身 .ts
// （prepare.mjs 从 entry/src/main/ets/** 原样复制，只改 import 后缀 / @kit.ArkTS→stub / 接口 import→import type）。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');
const ETS = join(TREE, 'entry/src/main/ets');

const scenarios: { scenario: string; pages: { text: string }[] }[] = [];

function rec(scenario: string, row: string): void {
  let box = scenarios.find((s) => s.scenario === scenario);
  if (box === undefined) {
    box = { scenario, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: row });
}

function modUrl(rel: string): string {
  return pathToFileURL(join(ETS, rel)).href;
}

// ---------------- s01 GetReadRecordOverviewUseCase ----------------
type OverviewMod = {
  GetReadRecordOverviewUseCase: new () => {
    invoke(period: string, referenceDate: string, details: Detail[], latest: RecordRow[], books: ShelfBook[]): OverviewState;
  };
};
type Detail = { bookName: string; bookAuthor: string; date: string; readTime: number };
type RecordRow = { bookName: string; bookAuthor: string; readTime: number };
type ShelfBook = { name: string; author: string; totalChapterNum: number; durChapterIndex: number; durChapterPos: number };
type OverviewState = {
  period: string; referenceDate: string; totalTime: number; readingDays: number; totalBooks: number;
  finishedBooks: number; readingBooks: number;
  dailyTimeData: { date: string; value: number }[];
  topBooks: { bookName: string; bookAuthor: string; readTime: number }[];
  dailyTopBook: Map<string, string[]>;
  allReadTimes: Map<string, number>;
  allReadCounts: Map<string, number>;
};

function detail(bookName: string, author: string, date: string, readTime: number): Detail {
  return { bookName, bookAuthor: author, date, readTime };
}
function recordRow(bookName: string, author: string, readTime: number): RecordRow {
  return { bookName, bookAuthor: author, readTime };
}
function shelfBook(name: string, author: string, total: number, index: number, pos: number): ShelfBook {
  return { name, author, totalChapterNum: total, durChapterIndex: index, durChapterPos: pos };
}

function emitOverview(prefix: string, state: OverviewState): void {
  rec('s01_read_record_overview', prefix + 'head=period:' + state.period + '|referenceDate:' + state.referenceDate);
  rec('s01_read_record_overview', prefix + 'stats=totalTime:' + state.totalTime + ',readingDays:' + state.readingDays
    + ',totalBooks:' + state.totalBooks + ',finishedBooks:' + state.finishedBooks + ',readingBooks:' + state.readingBooks);
  rec('s01_read_record_overview', prefix + 'dailyTimeData='
    + state.dailyTimeData.map((d) => d.date + ':' + d.value).join(','));
  rec('s01_read_record_overview', prefix + 'topBooks='
    + state.topBooks.map((b) => b.bookName + '|' + b.bookAuthor + '|' + b.readTime).join(','));
  const dKeys = Array.from(state.dailyTopBook.keys()).sort();
  rec('s01_read_record_overview', prefix + 'dailyTopBook='
    + dKeys.map((k) => {
      const v = state.dailyTopBook.get(k) as string[];
      return k + ':' + v[0] + '|' + v[1];
    }).join(','));
  const tKeys = Array.from(state.allReadTimes.keys()).sort();
  rec('s01_read_record_overview', prefix + 'allReadTimes='
    + tKeys.map((k) => k + ':' + state.allReadTimes.get(k)).join(','));
  const cKeys = Array.from(state.allReadCounts.keys()).sort();
  rec('s01_read_record_overview', prefix + 'allReadCounts='
    + cKeys.map((k) => k + ':' + state.allReadCounts.get(k)).join(','));
}

async function runReadRecordOverview(): Promise<void> {
  const mod = await import(modUrl('domain/usecase/readRecord/GetReadRecordOverviewUseCase.ts')) as OverviewMod;
  const useCase = new mod.GetReadRecordOverviewUseCase();
  const refDate = '2024-03-15';
  const details: Detail[] = [
    detail('A', '甲', '2024-03-15', 100),
    detail('B', '乙', '2024-03-15', 50),
    detail('A', '甲', '2024-03-14', 30),
    detail('C', '丙', '2024-03-10', 70),
    detail('D', '丁', '2024-03-31', 20),
    detail('E', '戊', '2024-02-29', 40),
    detail('F', '己', '2024-01-05', 60),
    detail('G', '庚', 'not-a-date', 99),
    detail('H', '辛', '2023-12-31', 25),
  ];
  const latest: RecordRow[] = [recordRow('A', '甲', 500), recordRow('B', '乙', 200), recordRow('Z', '子', 999)];
  const books: ShelfBook[] = [
    shelfBook('A', '甲', 10, 9, 5),
    shelfBook('B', '乙', 5, 4, 0),
    shelfBook('C', '丙', 0, 0, 1),
    shelfBook('D', '丁', 3, 2, 1),
    shelfBook('E', '戊', 1, 0, 10),
  ];
  for (const period of ['DAY', 'WEEK', 'MONTH', 'YEAR', 'ALL']) {
    emitOverview(period + '|', useCase.invoke(period, refDate, details, latest, books));
  }
}

// ---------------- s02 RelocateMarkingTargetUseCase ----------------
type Anchor = {
  chapterIndex: number; chapterPosition: number | null; selectedText: string;
  contextBefore: string; contextAfter: string; normalizedTextHash: string;
};
function anchor(chapterIndex: number, selected: string, before: string, after: string): Anchor {
  return {
    chapterIndex, chapterPosition: null, selectedText: selected,
    contextBefore: before, contextAfter: after, normalizedTextHash: 'hash',
  };
}

async function runRelocate(): Promise<void> {
  const mod = await import(modUrl('domain/usecase/RelocateMarkingTargetUseCase.ts'));
  const useCase = new mod.RelocateMarkingTargetUseCase();
  const emitLocate = (name: string, a: Anchor, candidates: { chapterIndex: number; content: string }[]): void => {
    const target = useCase.locate(a, candidates);
    rec('s02_relocate_marking_target', name + '='
      + (target === null ? 'null' : target.chapterIndex + ':' + target.chapterPosition));
  };
  emitLocate('c01_unique_context', anchor(0, 'world', 'hello ', ', '), [
    { chapterIndex: 1, content: 'hello world, world!' },
    { chapterIndex: 2, content: 'xx world yy' },
  ]);
  emitLocate('c02_tie_ambiguous', anchor(0, 'X', 'zz', 'yy'), [{ chapterIndex: 0, content: 'aa X bb X cc' }]);
  emitLocate('c03_duplicate_candidates_tie', anchor(0, 'X', '', ' cd'), [
    { chapterIndex: 0, content: 'X cd' },
    { chapterIndex: 1, content: 'X cd' },
  ]);
  emitLocate('c04_context_after_only', anchor(0, 'one', '', ' three'), [{ chapterIndex: 3, content: 'one two one three' }]);
  emitLocate('c05_context_before_only', anchor(0, 'abc', 'abc ', ''), [{ chapterIndex: 4, content: 'abc abc def' }]);
  emitLocate('c06_blank_selected', anchor(0, '   ', '', ''), [{ chapterIndex: 0, content: 'abc' }]);
  emitLocate('c07_no_match', anchor(0, 'zzz', '', ''), [{ chapterIndex: 0, content: 'abc' }]);
  emitLocate('c08_whitespace_context_blank', anchor(0, 'abc', '   ', '   '), [{ chapterIndex: 0, content: 'abc' }]);
  emitLocate('c09_overlap_non_overlapping', anchor(0, 'aa', '', ''), [{ chapterIndex: 0, content: 'aaaa' }]);
  emitLocate('c10_emoji_context', anchor(0, 'X', '😀', '😀'), [{ chapterIndex: 0, content: '😀X😀' }]);
  emitLocate('c11_empty_candidates', anchor(0, 'abc', '', ''), []);
}

// ---------------- s03 VerifyBookmarkTargetUseCase ----------------
async function runVerify(): Promise<void> {
  const mod = await import(modUrl('domain/usecase/VerifyBookmarkTargetUseCase.ts'));
  const useCase = new mod.VerifyBookmarkTargetUseCase();
  const emitVerify = (name: string, current: string, target: string | null, storedUrl: string, storedName: string): void => {
    const verdict = useCase.verify(current, target, storedUrl, storedName);
    let text = verdict.kind;
    if (verdict.kind === 'SourceChanged') {
      text = 'SourceChanged|stored=' + verdict.storedBookUrl;
    }
    rec('s03_verify_bookmark_target', name + '=' + text);
  };
  emitVerify('v01_same_match', 'u1', '第2章', 'u1', '第2章');
  emitVerify('v02_empty_stored_url', 'u1', '第2章', '', '第2章');
  emitVerify('v03_blank_stored_url', 'u1', '第2章', '   ', '第2章');
  emitVerify('v04_source_changed', 'u2', '第2章', 'u1', '第2章');
  emitVerify('v05_source_precedence', 'u2', '第3章', 'u1', '第2章');
  emitVerify('v06_null_target_title', 'u1', null, 'u1', '第2章');
  emitVerify('v07_title_mismatch', 'u1', '第3章', 'u1', '第2章');
  emitVerify('v08_stored_name_blank', 'u1', '第3章', 'u1', '  ');
  emitVerify('v09_null_target_match', 'u1', null, '', '第2章');
  emitVerify('v10_stored_url_diff_blank_name', 'u1', null, 'u2', '');
}

// ---------------- s04 ApplyBookshelfAutoGroupPlanUseCase ----------------
type PlanBook = { bookUrl: string; name: string; author: string; currentGroupNames: string[]; reason: string };
type PlanGroup = { key: string; name: string; description: string; reuseExisting: boolean; books: PlanBook[] };
type IgnoredBook = { bookUrl: string; name: string; author: string; reason: string };
function planBook(url: string): PlanBook {
  return { bookUrl: url, name: 'n-' + url, author: 'a', currentGroupNames: [], reason: '' };
}
function planGroup(key: string, name: string, desc: string, books: PlanBook[]): PlanGroup {
  return { key, name, description: desc, reuseExisting: false, books };
}
function ignoredBook(url: string): IgnoredBook {
  return { bookUrl: url, name: 'i-' + url, author: 'a', reason: '' };
}

class FakeGroupGateway {
  calls: string[] = [];
  async loadSource(): Promise<{ books: never[]; existingGroupNames: never[] }> {
    return { books: [], existingGroupNames: [] };
  }
  async applyPlan(plan: {
    groups: { key: string; name: string; description: string; reuseExisting: boolean; books: { bookUrl: string }[] }[];
    ignoredBooks: { bookUrl: string }[];
    assignedBookCount: number;
  }, options: { incrementalOnly: boolean; includeBookIntro: boolean; enableDeepThinking: boolean }): Promise<{
    createdGroupCount: number; reusedGroupCount: number; updatedBookCount: number; ignoredBookCount: number;
  }> {
    this.calls.push('applyPlan(groups=' + plan.groups.map((g) => g.name + '|' + g.reuseExisting + '|'
      + g.books.map((b) => b.bookUrl).join(',')).join(';')
      + ',ignored=' + plan.ignoredBooks.map((b) => b.bookUrl).join(',')
      + ',options=' + options.incrementalOnly + '/' + options.includeBookIntro + '/' + options.enableDeepThinking + ')');
    return {
      createdGroupCount: 1,
      reusedGroupCount: 2,
      updatedBookCount: plan.assignedBookCount,
      ignoredBookCount: plan.ignoredBooks.length,
    };
  }
}

function groupsText(groups: { key: string; name: string; description: string; reuseExisting: boolean; books: { bookUrl: string }[] }[]): string {
  return groups.map((g) => g.key + '|' + g.name + '|' + g.description + '|' + g.reuseExisting + '|'
    + g.books.map((b) => b.bookUrl).join(',')).join(';');
}

async function runApplyGroup(): Promise<void> {
  const mod = await import(modUrl('domain/usecase/ApplyBookshelfAutoGroupPlanUseCase.ts'));
  const fake = new FakeGroupGateway();
  const useCase = new mod.ApplyBookshelfAutoGroupPlanUseCase(fake);
  const plan = {
    groups: [
      planGroup('k1', ' 组A ', 'd1', [planBook('u1'), planBook('u2')]),
      planGroup('k2', '组A', 'd2', [planBook('u2'), planBook('u3')]),
      planGroup('k3', '   ', 'd3', [planBook('u9')]),
      planGroup('k4', '123456789012345678901234567890', 'd4', [planBook('u4')]),
      planGroup('k5', '组B', 'd5', [planBook('u1')]),
      planGroup('k6', ' 组A', 'd6', [planBook('u5')]),
      planGroup('k7', ' 组A ', 'd7', [planBook('u6')]),
    ],
    ignoredBooks: [ignoredBook('u1'), ignoredBook('u7'), ignoredBook('u7'), ignoredBook('u8')],
  };
  const normalized = useCase.normalize(plan, new Set(['组A']));
  rec('s04_apply_bookshelf_auto_group_plan', 'p01.normalized=' + groupsText(normalized.groups));
  rec('s04_apply_bookshelf_auto_group_plan', 'p01.ignored='
    + normalized.ignoredBooks.map((b: { bookUrl: string }) => b.bookUrl).join(','));
  const options = { incrementalOnly: false, includeBookIntro: true, enableDeepThinking: true };
  const result = await useCase.execute(plan, options);
  rec('s04_apply_bookshelf_auto_group_plan', 'p01.calls=' + fake.calls.join(' ; '));
  rec('s04_apply_bookshelf_auto_group_plan', 'p01.result=' + result.createdGroupCount + ','
    + result.reusedGroupCount + ',' + result.updatedBookCount + ',' + result.ignoredBookCount);

  fake.calls = [];
  const emptyPlan = {
    groups: [
      planGroup('e1', '  ', 'd', [planBook('a')]),
      planGroup('e2', 'X', 'd', []),
      planGroup('e3', 'Y', 'd', []),
    ],
    ignoredBooks: [ignoredBook('i1')],
  };
  try {
    await useCase.execute(emptyPlan, options);
    rec('s04_apply_bookshelf_auto_group_plan', 'p02.error=none');
  } catch (err) {
    rec('s04_apply_bookshelf_auto_group_plan', 'p02.error=' + (err as Error).message);
  }
  rec('s04_apply_bookshelf_auto_group_plan', 'p02.calls=' + fake.calls.length);

  const emptyPlan2 = {
    groups: [],
    ignoredBooks: [ignoredBook('i1'), ignoredBook('i1'), ignoredBook('i2')],
  };
  const normalized2 = useCase.normalize(emptyPlan2);
  rec('s04_apply_bookshelf_auto_group_plan', 'p03.groups=' + normalized2.groups.length);
  rec('s04_apply_bookshelf_auto_group_plan', 'p03.ignored='
    + normalized2.ignoredBooks.map((b: { bookUrl: string }) => b.bookUrl).join(','));
}

// ---------------- s05 SaveBookContentProcessUseCase ----------------
class FakeProcessGateway {
  log: string[] = [];
  async nextOrder(bookUrl: string): Promise<number> {
    this.log.push('nextOrder(bookUrl=' + bookUrl + ')');
    return 7;
  }
  async upsert(process: {
    bookUrl: string; chapterIndex: number; kind: string; stage: string; target: string; source: string;
    aiArtifactId: string | null; sourceContentHash: string | null; sortOrder: number;
  }): Promise<void> {
    this.log.push('upsert(bookUrl=' + process.bookUrl + ',chapterIndex=' + process.chapterIndex
      + ',kind=' + process.kind + ',stage=' + process.stage + ',target=' + process.target
      + ',source=' + process.source + ',aiArtifactId=' + process.aiArtifactId
      + ',sourceContentHash=' + process.sourceContentHash + ',sortOrder=' + process.sortOrder + ')');
  }
}

function uuidFormat(id: string): string {
  if (id.length !== 36) return 'false';
  const dashes = [8, 13, 18, 23];
  for (let i = 0; i < id.length; i++) {
    const c = id.charAt(i);
    if (dashes.indexOf(i) >= 0) {
      if (c !== '-') return 'false';
    } else if (!((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F'))) {
      return 'false';
    }
  }
  return 'true';
}

function fieldText(map: Record<string, unknown>, keys: string[]): string {
  return keys.map((k) => {
    const v = map[k];
    return k + '=' + (v === undefined || v === null ? 'null' : String(v));
  }).join('|');
}

function emitSaved(name: string, gateway: FakeProcessGateway, process: {
  bookUrl: string; chapterIndex: number | null; kind: string; stage: string; target: string; source: string;
  aiArtifactId: string | null; sourceContentHash: string | null; sortOrder: number; enabled: boolean;
  status: number; schemaVersion: number; createdAt: number; updatedAt: number; id: string;
  anchorJson: string; actionJson: string;
}): void {
  rec('s05_save_book_content_process', name + '.process=bookUrl:' + process.bookUrl + ',chapterIndex:' + process.chapterIndex
    + ',kind:' + process.kind + ',stage:' + process.stage + ',target:' + process.target + ',source:' + process.source
    + ',aiArtifactId:' + process.aiArtifactId + ',sourceContentHash:' + process.sourceContentHash
    + ',sortOrder:' + process.sortOrder + ',enabled:' + process.enabled + ',status:' + process.status
    + ',schemaVersion:' + process.schemaVersion + ',createdEqUpdated:' + (process.createdAt === process.updatedAt)
    + ',createdPositive:' + (process.createdAt > 0) + ',idLen:' + process.id.length + ',idFormat:' + uuidFormat(process.id));
  const anchorMap = JSON.parse(process.anchorJson) as Record<string, unknown>;
  const actionMap = JSON.parse(process.actionJson) as Record<string, unknown>;
  rec('s05_save_book_content_process', name + '.anchor='
    + fieldText(anchorMap, ['chapterIndex', 'chapterPosition', 'selectedText', 'contextBefore', 'contextAfter', 'normalizedTextHash']));
  rec('s05_save_book_content_process', name + '.action=' + fieldText(actionMap, ['type', 'replacement', 'text']));
  rec('s05_save_book_content_process', name + '.gateway=' + gateway.log.join(' ; '));
}

async function runSaveProcess(): Promise<void> {
  const mod = await import(modUrl('domain/usecase/SaveBookContentProcessUseCase.ts'));
  const SaveUseCase = mod.SaveBookContentProcessUseCase;

  const g1 = new FakeProcessGateway();
  const p1 = await new SaveUseCase(g1).saveReplacement('b1', 2, 10, ' hello world ', 'pre', 'post', ' new text ');
  emitSaved('r01_replace_defaults', g1, p1);

  const g2 = new FakeProcessGateway();
  const p2 = await new SaveUseCase(g2).saveReplacement('b2', 3, 4, ' remove me ', '  before ', ' after  ', '   ');
  emitSaved('r02_delete', g2, p2);

  const g3 = new FakeProcessGateway();
  const p3 = await new SaveUseCase(g3).saveReplacement('b3', 5, 0, 'a\n  b  ', '', 'tail', ' x\n y ',
    'ai_rewrite', 'user', 'art-1', 'hash-1');
  emitSaved('r03_custom_meta_newlines', g3, p3);

  const g4 = new FakeProcessGateway();
  try {
    await new SaveUseCase(g4).saveReplacement('b4', 0, 0, '  \n\t ', '', '', 'z');
    rec('s05_save_book_content_process', 'r04_empty_selected.error=none');
  } catch (err) {
    rec('s05_save_book_content_process', 'r04_empty_selected.error=' + (err as Error).message);
  }
  rec('s05_save_book_content_process', 'r04_empty_selected.gateway=' + g4.log.join(' ; '));

  const g5 = new FakeProcessGateway();
  try {
    await new SaveUseCase(g5).saveReplacement('b5', 0, 0, ' same ', '', '', 'same');
    rec('s05_save_book_content_process', 'r05_unchanged.error=none');
  } catch (err) {
    rec('s05_save_book_content_process', 'r05_unchanged.error=' + (err as Error).message);
  }
  rec('s05_save_book_content_process', 'r05_unchanged.gateway=' + g5.log.join(' ; '));
}

// ---------------- s06 AddBookUseCase ----------------
type BookLike = {
  bookUrl: string; origin: string; originName: string; name: string; author: string; order: number;
};
class FakeBookRepository {
  log: string[] = [];
  byUrl: Map<string, BookLike> = new Map();
  byName: Map<string, BookLike> = new Map();
  minOrderValue = 10;
  async getBookByUrl(bookUrl: string): Promise<BookLike | null> {
    this.log.push('getBook(url=' + bookUrl + ')');
    const b = this.byUrl.get(bookUrl);
    return b === undefined ? null : b;
  }
  async getBookByNameAuthor(name: string, author: string): Promise<BookLike | null> {
    this.log.push('getBook(name=' + name + ',author=' + author + ')');
    const b = this.byName.get(name + '|' + author);
    return b === undefined ? null : b;
  }
  async insert(book: BookLike): Promise<number> {
    this.log.push('insert(bookUrl=' + book.bookUrl + ',name=' + book.name + ',author=' + book.author + ',order=' + book.order + ')');
    return 1;
  }
  async insertChapters(_bookUrl: string, chapters: { title: string }[]): Promise<void> {
    this.log.push('insertChapters(urls=' + chapters.map((c) => c.title).join(',') + ')');
  }
  async getMinOrder(): Promise<number> {
    this.log.push('getMinOrder()');
    return this.minOrderValue;
  }
}
class FakeBookSourceRepository {
  log: string[] = [];
  addBookSource: unknown = null;
  parts: { getBookSource(): Promise<unknown> }[] = [];
  async getBookSourceAddBook(baseUrl: string): Promise<unknown> {
    this.log.push('getBookSourceAddBook(baseUrl=' + baseUrl + ')');
    return this.addBookSource;
  }
  async getHasBookUrlPattern(): Promise<{ getBookSource(): Promise<unknown> }[]> {
    this.log.push('getHasBookUrlPattern()');
    return this.parts;
  }
}
class FakeSettings {
  value: unknown;
  constructor(value: unknown) { this.value = value; }
  async currentSettings(): Promise<unknown> { return this.value; }
}
class FakeWebBook {
  log: string[] = [];
  infoHandler: ((src: { bookSourceUrl: string }, book: BookLike) => BookLike) | null = null;
  chapterHandler: ((src: { bookSourceUrl: string }, book: BookLike) => { title: string }[]) | null = null;
  async getBookInfoAwait(bookSource: { bookSourceUrl: string }, book: BookLike): Promise<BookLike> {
    this.log.push('WebBook.getBookInfoAwait(source=' + bookSource.bookSourceUrl + ',bookUrl=' + book.bookUrl + ')');
    return (this.infoHandler as (s: { bookSourceUrl: string }, b: BookLike) => BookLike)(bookSource, book);
  }
  async getChapterListAwait(bookSource: { bookSourceUrl: string }, book: BookLike): Promise<{ title: string }[]> {
    this.log.push('WebBook.getChapterListAwait(source=' + bookSource.bookSourceUrl + ',bookUrl=' + book.bookUrl + ')');
    return (this.chapterHandler as (s: { bookSourceUrl: string }, b: BookLike) => { title: string }[])(bookSource, book);
  }
}
class FakeMigration {
  migrateLog: string[] = [];
  async migrateTo(oldBook: BookLike, newBook: BookLike, toc: { title: string }[],
    replace: boolean, convert: number): Promise<BookLike> {
    this.migrateLog.push('Book.migrateTo(old=' + oldBook.name + ',new=' + newBook.name + ',toc=' + toc.length
      + ',replace=' + replace + ',convert=' + convert + ')');
    return newBook;
  }
}

type AddEnv = {
  repo: FakeBookRepository;
  sourceRepo: FakeBookSourceRepository;
  web: FakeWebBook;
  migration: FakeMigration;
  progress: number[];
};

function newAddEnv(): AddEnv {
  return {
    repo: new FakeBookRepository(),
    sourceRepo: new FakeBookSourceRepository(),
    web: new FakeWebBook(),
    migration: new FakeMigration(),
    progress: [],
  };
}

function emitAdd(name: string, env: AddEnv, result: number): void {
  rec('s06_add_book', name + '.result=' + result);
  rec('s06_add_book', name + '.progress=' + env.progress.join(','));
  rec('s06_add_book', name + '.repo=' + env.repo.log.join(' ; '));
  rec('s06_add_book', name + '.source=' + env.sourceRepo.log.join(' ; '));
  rec('s06_add_book', name + '.web=' + env.web.log.join(' ; '));
  rec('s06_add_book', name + '.migrate=' + env.migration.migrateLog.join(' ; '));
}

async function runAddBook(): Promise<void> {
  const mod = await import(modUrl('domain/usecase/AddBookUseCase.ts'));
  const Book = (await import(modUrl('data/entities/Book.ts'))).Book as new () => BookLike & Record<string, unknown>;
  const BookChapter = (await import(modUrl('data/entities/BookChapter.ts'))).BookChapter as new () => { title: string };
  const BookSource = (await import(modUrl('data/entities/BookSource.ts'))).BookSource as new () =>
    { bookSourceUrl: string; bookSourceName: string; bookUrlPattern: string | null };
  const mkSource = (url: string, name: string, pattern: string | null): { bookSourceUrl: string; bookSourceName: string; bookUrlPattern: string | null } => {
    const s = new BookSource();
    s.bookSourceUrl = url; s.bookSourceName = name; s.bookUrlPattern = pattern;
    return s;
  };
  const mkChapter = (title: string): { title: string } => {
    const c = new BookChapter();
    c.title = title;
    return c;
  };
  const executeAdd = async (env: AddEnv, bookUrls: string, replace = true, convert = 0): Promise<number> => {
    const useCase = new mod.AddBookUseCase(
      env.repo,
      env.sourceRepo,
      new FakeSettings({ replaceEnableDefault: replace }),
      new FakeSettings({ chineseConverterType: convert }),
      env.web,
      env.migration,
    );
    return await useCase.execute(bookUrls, async (count: number) => { env.progress.push(count); });
  };

  // a01
  {
    const env = newAddEnv();
    env.sourceRepo.addBookSource = mkSource('srcA', '源A', null);
    env.web.infoHandler = (_src, book) => { book.name = 'BookOne'; book.author = 'AuthOne'; return book; };
    const result = await executeAdd(env, 'https://example.com/book/1\n');
    emitAdd('a01_add_new_by_source', env, result);
  }
  // a02
  {
    const env = newAddEnv();
    const old = new Book();
    old.bookUrl = 'https://existing.com/b1'; old.name = 'Existing'; old.author = 'EA';
    env.repo.byUrl.set('https://existing.com/b1', old);
    const result = await executeAdd(env, '  https://existing.com/b1  \n\n   \n');
    emitAdd('a02_existing_url_and_blank_lines', env, result);
  }
  // a03
  {
    const env = newAddEnv();
    const result = await executeAdd(env, 'ftp://x/a\nnot a url\nhttps://noslash.example.com\n');
    emitAdd('a03_baseurl_invalid_skipped', env, result);
  }
  // a04
  {
    const env = newAddEnv();
    const failures: Record<string, () => Promise<unknown>> = {
      p1: async () => null,
      p2: async () => mkSource('srcP2', '源P2', null),
      p3: async () => { throw new Error('part-boom:p3'); },
      p4: async () => mkSource('srcP4', '源P4', '['),
      p6: async () => mkSource('srcP6', '源P6', 'match'),
      p5: async () => mkSource('srcP5', '源P5', 'https://match\\.example\\.com/\\d{1,3}'),
    };
    env.sourceRepo.parts = ['p1', 'p2', 'p3', 'p4', 'p6', 'p5'].map((key) => ({
      getBookSource: failures[key],
    }));
    env.web.infoHandler = (_src, book) => { book.name = 'BookR'; book.author = 'AuthR'; return book; };
    const result = await executeAdd(env, 'https://match.example.com/42');
    emitAdd('a04_regex_fallback_match', env, result);
  }
  // a05
  {
    const env = newAddEnv();
    env.sourceRepo.addBookSource = mkSource('srcM', '源M', null);
    const old = new Book();
    old.bookUrl = 'old-url'; old.name = 'BookM'; old.author = 'AuthM';
    env.repo.byName.set('BookM|AuthM', old);
    env.web.infoHandler = (_src, book) => { book.name = 'BookM'; book.author = 'AuthM'; return book; };
    env.web.chapterHandler = () => [mkChapter('Ch1'), mkChapter('Ch2'), mkChapter('Ch3')];
    const result = await executeAdd(env, 'https://m.example.com/b', false, 1);
    emitAdd('a05_existing_book_migrate', env, result);
  }
  // a06
  {
    const env = newAddEnv();
    env.sourceRepo.addBookSource = mkSource('srcF', '源F', null);
    const old = new Book();
    old.bookUrl = 'old-f'; old.name = 'FailBook'; old.author = 'AuthF';
    env.repo.byName.set('FailBook|AuthF', old);
    env.web.infoHandler = (_src, book) => {
      if (book.bookUrl.startsWith('https://f.')) {
        book.name = 'FailBook'; book.author = 'AuthF';
      } else {
        book.name = 'OkBook'; book.author = 'AuthOk';
      }
      return book;
    };
    env.web.chapterHandler = () => { throw new Error('toc-boom'); };
    const result = await executeAdd(env, 'https://f.example.com/b\nhttps://ok.example.com/b');
    emitAdd('a06_chapter_failure_run_catching', env, result);
  }
  // a07
  {
    const env = newAddEnv();
    env.sourceRepo.addBookSource = mkSource('srcE', '源E', null);
    env.web.infoHandler = () => { throw new Error('info-boom'); };
    const result = await executeAdd(env, 'https://e.example.com/b');
    emitAdd('a07_info_failure_caught', env, result);
  }
  // a08
  {
    const env = newAddEnv();
    const result = await executeAdd(env, 'https://n.example.com/book');
    emitAdd('a08_no_source_found', env, result);
  }
}

async function main(): Promise<void> {
  await runReadRecordOverview();
  await runRelocate();
  await runVerify();
  await runApplyGroup();
  await runSaveProcess();
  await runAddBook();
  const target = join(REPO, 'out', 'case', 'domain-b4', 'actual.json');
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
