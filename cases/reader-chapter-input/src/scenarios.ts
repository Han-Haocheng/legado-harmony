// cases/reader-chapter-input/src/scenarios.ts —— 3 场景重放（model 批 M-4，#651：ReaderChapterInput）。
// 与 harness/Main.kt 逐场景同构；被测逻辑 = .tmp/tree 下的产品 ReaderChapterInput.ets 真身。
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const HERE = dirname(fileURLToPath(import.meta.url));
const CASE_DIR = resolve(HERE, '..');
const REPO = resolve(CASE_DIR, '../..');
const TREE = resolve(CASE_DIR, '.tmp/tree');

const PRODUCT = await import(pathToFileURL(join(TREE, 'entry/src/main/ets/model/reader/ReaderChapterInput.ts')).href);
const ReaderChapterInput = PRODUCT.ReaderChapterInput;
const ReaderChapterInputWindow = PRODUCT.ReaderChapterInputWindow;
const isPayable = PRODUCT.isPayable;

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

function makeBook(local: boolean = false): any {
  return { bookUrl: 'u1', name: '书一', local: local };
}
function makeBookSource(payAction: string | null): any {
  return { bookUrl: 's1', getContentRule(): any { return { payAction: payAction }; } };
}
function makeChapter(isVip: boolean = true, isPay: boolean = false): any {
  return { index: 1, title: '章一', isVip: isVip, isPay: isPay };
}

function input(book: any = makeBook(false), bookSource: any = makeBookSource('pay'), chapter: any = makeChapter(),
  displayTitle: string = '显示标题', content: any = { sameTitleRemoved: false, textList: ['段一', '段二'] },
  source: any = { chapterIndex: 1, title: '源标题' }, contentHash: number = 11, contentProcessesHash: number = 22,
  sourceHash: number = 33, bookSourceHash: number = 44, pageEstimateGeneration: number = 55,
  castRenderHash: number = 0): any {
  return new ReaderChapterInput(book, bookSource, chapter, displayTitle, content, source, contentHash,
    contentProcessesHash, sourceHash, bookSourceHash, pageEstimateGeneration, castRenderHash);
}

function brief(i: any): string {
  return 'book=' + i.book.bookUrl + '|bs=' + (i.bookSource === null ? 'null' : i.bookSource.bookUrl) +
    '|ch=' + i.chapter.index + '|title=' + i.displayTitle +
    '|content=' + i.content.textList.join(',') + '|sameTitle=' + i.content.sameTitleRemoved +
    '|src=' + i.source.chapterIndex + '|' + i.source.title +
    '|hashes=' + i.contentHash + '/' + i.contentProcessesHash + '/' + i.sourceHash + '/' + i.bookSourceHash +
    '|gen=' + i.pageEstimateGeneration + '|cast=' + i.castRenderHash;
}

// s1 字段与默认值
rec('s1_fields', brief(input()));
rec('s1_fields', brief(input(undefined, undefined, undefined, undefined, undefined, undefined, undefined, undefined,
  undefined, undefined, 900, 7)));

// s2 isPayable 判定矩阵
rec('s2_is_payable', 'allPayable=' + isPayable(input()));
rec('s2_is_payable', 'local=' + isPayable(input(makeBook(true))));
rec('s2_is_payable', 'noSource=' + isPayable(input(undefined, null)));
rec('s2_is_payable', 'payActionNull=' + isPayable(input(undefined, makeBookSource(null))));
rec('s2_is_payable', 'payActionBlank=' + isPayable(input(undefined, makeBookSource('   '))));
rec('s2_is_payable', 'notVip=' + isPayable(input(undefined, undefined, makeChapter(false, false))));
rec('s2_is_payable', 'paid=' + isPayable(input(undefined, undefined, makeChapter(true, true))));

// s3 ReaderChapterInputWindow 默认值与显式传参
const empty = new ReaderChapterInputWindow();
rec('s3_window', 'empty=' + (empty.previous === null) + '/' + (empty.current === null) + '/' +
  (empty.next === null) + '/' + (empty.nextPlus === null));
const cur = input(undefined, undefined, undefined, '当前');
const window = new ReaderChapterInputWindow(input(undefined, undefined, undefined, '上一章'), cur,
  input(undefined, undefined, undefined, '下一章'), input(undefined, undefined, undefined, '下下章'));
rec('s3_window', 'titles=' + window.previous.displayTitle + '/' + window.current.displayTitle + '/' +
  window.next.displayTitle + '/' + window.nextPlus.displayTitle);

const target = join(REPO, 'out', 'case', 'reader-chapter-input', 'actual.json');
mkdirSync(dirname(target), { recursive: true });
writeFileSync(target, JSON.stringify(scenarios, null, 2) + '\n');
process.stdout.write(JSON.stringify({
  ok: true,
  scenarios: scenarios.length,
  pages: scenarios.reduce((n: number, s: Scenario): number => n + s.pages.length, 0),
  target,
}) + '\n');
