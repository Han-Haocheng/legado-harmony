// cases/reader-session/src/scenarios.ts —— 11 场景重放（model 批 M-4，#651：ReaderSession）。
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品 ReaderSession.ets 真身。
// ReadBook（未移植，M-6）的替身语义与 cases/reader-session/stubs/io_legado_app_model_ReadBook.kt 一致。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');

const PRODUCT = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/ReaderSession.ts')).href);
const LegacyReaderSession = PRODUCT.LegacyReaderSession;
const LegacyReaderSnapshot = PRODUCT.LegacyReaderSnapshot;

type Scenario = { scenario: string; pages: { text: string }[] };
const scenarios: Scenario[] = [];

function rec(name: string, text: string): void {
  let box: Scenario | undefined = undefined;
  for (const item of scenarios) {
    if (item.scenario === name) box = item;
  }
  if (box === undefined) {
    box = { scenario: name, pages: [] };
    scenarios.push(box);
  }
  box.pages.push({ text: text });
}

function brief(s: any): string {
  return 'bookUrl=' + s.bookUrl + '|bookName=' + s.bookName +
    '|ch=' + s.chapterIndex + '|pos=' + s.chapterPos +
    '|count=' + s.chapterCount + '|sim=' + s.simulatedChapterCount +
    '|local=' + s.isLocalBook;
}

function tag(e: any): string {
  if (e.kind === 'StateInvalidated') return 'invalidated';
  if (e.kind === 'BookChanged') return 'bookChanged';
  if (e.kind === 'ChapterListRequested') return 'chapterList:' + e.book.name + '/' + e.book.bookUrl;
  return 'newProgress:' + e.progress.name + ':' + e.progress.durChapterIndex + ':' + e.progress.durChapterTitle;
}

function tags(queue: any[]): string {
  const parts: string[] = [];
  for (const e of queue) parts.push(tag(e));
  return '[' + parts.join(',') + ']';
}

class ReplayReadBook {
  book: any = null;
  callBack: any = null;
  chapterSize: number = 0;
  simulatedChapterSize: number = 0;
  isLocalBook: boolean = true;
  durChapterIndex: number = 0;
  durChapterPos: number = 0;
  private listeners: ((snapshot: any) => void)[] = [];

  snapshot(): any {
    const current = this.book;
    return new LegacyReaderSnapshot(
      current === null ? null : current.bookUrl,
      current === null ? null : current.name,
      this.durChapterIndex,
      this.durChapterPos,
      this.chapterSize,
      this.simulatedChapterSize,
      this.isLocalBook,
    );
  }

  subscribeSnapshot(listener: (snapshot: any) => void): () => void {
    this.listeners.push(listener);
    return (): void => {
      const index: number = this.listeners.indexOf(listener);
      if (index >= 0) this.listeners.splice(index, 1);
    };
  }

  private publishSnapshot(): void {
    const snap = this.snapshot();
    for (const listener of this.listeners.slice()) listener(snap);
  }

  resetForTest(book: any, chapterCount: number, index: number = 0, position: number = 0): void {
    this.book = book;
    this.chapterSize = chapterCount;
    this.simulatedChapterSize = chapterCount;
    this.durChapterIndex = index;
    this.durChapterPos = position;
    this.publishSnapshot();
  }

  register(cb: any): void {
    if (this.callBack !== null) this.callBack.notifyBookChanged();
    this.callBack = cb;
  }

  unregister(cb: any): void {
    if (this.callBack === cb) this.callBack = null;
  }

  isCurrentBook(bookUrl: string): boolean {
    return this.book !== null && this.book.bookUrl === bookUrl;
  }

  openChapter(index: number, position: number = 0): void {
    if (index < this.chapterSize) {
      this.durChapterIndex = index;
      this.durChapterPos = position;
      this.publishSnapshot();
    }
  }

  moveToNextChapter(_upContent: boolean): void {
    if (this.durChapterIndex < this.simulatedChapterSize - 1) {
      this.durChapterIndex += 1;
      this.durChapterPos = 0;
      if (this.callBack !== null) this.callBack.upMenuView();
      this.publishSnapshot();
    }
  }

  moveToPrevChapter(_upContent: boolean): void {
    if (this.durChapterIndex > 0) {
      this.durChapterIndex -= 1;
      this.durChapterPos = 0;
      if (this.callBack !== null) this.callBack.upMenuView();
      this.publishSnapshot();
    }
  }

  updateReadingPosition(position: number): void {
    this.durChapterPos = position;
    this.publishSnapshot();
  }
}

const readBook = new ReplayReadBook();

function callback(): any {
  if (readBook.callBack === null) throw new Error('ReadBook.callBack 为空');
  return readBook.callBack;
}

const book1 = { bookUrl: 'u1', name: '书名一', author: '作者甲', durChapterIndex: 0, durChapterPos: 0,
  durChapterTime: 1000, durChapterTitle: '第一章' };
readBook.resetForTest(book1, 5);

const session1 = new LegacyReaderSession(readBook);
rec('s1_initial_state', brief(session1.state));

session1.attach();
callback().upMenuView();
const queue1: any[] = [];
session1.events.subscribe((event: any) => queue1.push(event));
rec('s2_emit_before_subscribe', 'subs=' + queue1.length + '|dropped=' + session1.events.droppedCount());

callback().upMenuView();
callback().notifyBookChanged();
rec('s3_two_events', 'q=' + tags(queue1));

const book2 = { bookUrl: 'u2', name: '书名二', author: '作者乙' };
callback().loadChapterList(book2);
rec('s4_chapter_list', 'q=' + tags(queue1));

callback().sureNewProgress({ name: book1.name, author: book1.author, durChapterIndex: book1.durChapterIndex,
  durChapterPos: book1.durChapterPos, durChapterTime: book1.durChapterTime, durChapterTitle: book1.durChapterTitle });
rec('s5_new_progress', 'q=' + tags(queue1));

const session2 = new LegacyReaderSession(readBook);
const queue2: any[] = [];
session2.events.subscribe((event: any) => queue2.push(event));
session2.attach();
rec('s6_second_attach', 'q1=' + tags(queue1) + '|q2=' + tags(queue2));

session1.detach();
const detachedSize = queue1.length;
callback().upMenuView();
rec('s7_detached', 'frozen=' + detachedSize + '|q1=' + queue1.length + '|q2=' + tags(queue2));

session2.moveToChapter(3);
rec('s8_move_and_viewport', brief(session2.state));
session2.updateViewport(42);
rec('s8_move_and_viewport', brief(session2.state));

session2.nextChapter();
const atLast = brief(session2.state);
session2.nextChapter();
rec('s9_next_prev', atLast + '|afterFail=' + brief(session2.state));
session2.previousChapter();
rec('s9_next_prev', 'prev=' + brief(session2.state) + '|q2=' + tags(queue2));

rec('s10_is_current', 'u1=' + session2.isCurrentBook('u1') + '|u2=' + session2.isCurrentBook('u2'));

readBook.resetForTest(null, 0);
rec('s11_empty_state', brief(session2.state));

const target = join(REPO, 'out', 'case', 'reader-session', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({
  ok: true,
  scenarios: scenarios.length,
  pages: scenarios.reduce((n: number, s: Scenario): number => n + s.pages.length, 0),
  target,
}) + '\n');
