import { readFileSync, writeFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { Rec, records } from './ts/Cases.ts';

/**
 * 重放：用转写实现重跑 Cases.records，输出与 src/Main.kt 逐页对齐的 [{ scenario, pages: [{ text }] }]。
 *
 * 运行（在本目录）：node replay.ts [golden.json] [actual.json] [implModule.ts]
 *   implModule 默认 ts/ChapterLocator.ts；传 ets-parity/ChapterLocator.ts 即可对 ArkTS 文本做同一份重放。
 *   golden 里出现、actual 里缺失的场景由 verify-fidelity 判 MISSING（本脚本不掩盖）。
 *
 * 额外自检（不属于 golden）：上游只在 matched=false 时走 fallback 分支，
 * 即 !matched => index === min(max(0, size-1), oldIndex)。用来抓 matched 记账写错（golden 只比对 index）。
 */

interface Impl {
  fullToHalf(input: string): string;
  chineseNumToInt(text: string): number;
  stringToInt(text: string | null): number;
  formatBookName(name: string): string;
  formatBookAuthor(author: string): string;
  getChapterNum(name: string | null): number;
  getPureChapterName(name: string | null): string;
  getDurChapter(index: number, name: string | null, titles: string[], size?: number): number;
  getDurChapterForBook(index: number, title: string | null, total: number, titles: string[]): number;
  locateChapter(index: number, name: string | null, titles: string[], size?: number): { index: number; matched: boolean };
  relocateChapterIndex(index: number, name: string | null, titles: string[], size?: number): number;
  jaccardSimilarity: { apply(left: string, right: string): number };
}

const here = dirname(fileURLToPath(import.meta.url));
const cwd = process.cwd();
const goldenPath = resolve(cwd, process.argv[2] ?? 'golden.json');
const actualPath = resolve(cwd, process.argv[3] ?? 'actual.json');
const implPath = process.argv[4] === undefined
  ? resolve(here, './ts/ChapterLocator.ts')
  : resolve(cwd, process.argv[4]);

const impl = (await import(pathToFileURL(implPath).href)) as Impl;

/** golden 里的场景 id 必须全部覆盖（多出来的场景不算错，缺的由 verify-fidelity 判 MISSING）。 */
const golden = JSON.parse(readFileSync(goldenPath, 'utf8')) as { scenario: string }[];
const expected = new Set(golden.map((s) => s.scenario));
const seen = new Set<string>();

const hexBuffer = new ArrayBuffer(8);
const hexView = new DataView(hexBuffer);

function bitsHex(value: number): string {
  hexView.setFloat64(0, value, false);
  let hex = '';
  for (let i = 0; i < 8; i++) {
    hex += hexView.getUint8(i).toString(16).padStart(2, '0');
  }
  return hex;
}

function needsEscape(code: number): boolean {
  return code < 0x20 || code === 0x7f || code === 0xa0 || code === 0xad || code === 0x1680 ||
    (code >= 0x2000 && code <= 0x206f) || code === 0x3000 || code === 0xfeff ||
    (code >= 0xd800 && code <= 0xdfff);
}

function esc(text: string): string {
  let out = '';
  for (let i = 0; i < text.length; i++) {
    const code = text.charCodeAt(i);
    if (needsEscape(code)) {
      out += '\\u' + code.toString(16).toUpperCase().padStart(4, '0');
    } else {
      out += text.charAt(i);
    }
  }
  return out;
}

const LIST_PAGE_LIMIT = 64;
const violations: string[] = [];

function appendChapterPages(pages: string[], titles: string[]): void {
  let i = 0;
  while (i < titles.length && i < LIST_PAGE_LIMIT) {
    const title = titles[i];
    pages.push('ch|' + i + '|num=' + impl.getChapterNum(title) + '|pure=' + esc(impl.getPureChapterName(title)));
    i++;
  }
  if (titles.length > LIST_PAGE_LIMIT) {
    pages.push('ch|truncated|of=' + titles.length);
  }
}

function checkInvariant(id: string, oldIndex: number, titles: string[], matched: boolean, index: number): void {
  if (matched) {
    return;
  }
  const fallback = Math.min(Math.max(0, titles.length - 1), oldIndex);
  if (index !== fallback) {
    violations.push(id + ': matched=false but index=' + index + ' != fallback=' + fallback);
  }
}

function pagesOf(rec: Rec): string[] {
  seen.add(rec.id);
  if (!expected.has(rec.id)) {
    violations.push(rec.id + ': 场景不在 golden 里（golden 已过期？）');
  }
  const pages: string[] = [];
  if (rec.kind === 'locate' || rec.kind === 'locate_null') {
    const name = rec.kind === 'locate' ? rec.a : null;
    const outcome = impl.locateChapter(rec.n, name, rec.list, rec.m);
    const prefix = rec.kind === 'locate'
      ? 'loc|i=' + rec.n + '|sz=' + rec.m + '|t=' + rec.list.length + '|idx='
      : 'loc|null|i=' + rec.n + '|sz=' + rec.m + '|t=' + rec.list.length + '|idx=';
    pages.push(prefix + outcome.index);
    checkInvariant(rec.id, rec.n, rec.list, outcome.matched, outcome.index);
    if (rec.kind === 'locate') {
      pages.push('old|num=' + impl.getChapterNum(rec.a) + '|pure=' + esc(impl.getPureChapterName(rec.a)));
    } else {
      pages.push('old|null|num=' + impl.getChapterNum(null) + '|pure=' + esc(impl.getPureChapterName(null)));
    }
    appendChapterPages(pages, rec.list);
  } else if (rec.kind === 'book') {
    const result = impl.getDurChapterForBook(rec.n, rec.a, rec.m, rec.list);
    pages.push('book|i=' + rec.n + '|sz=' + rec.m + '|t=' + rec.list.length + '|idx=' + result);
  } else if (rec.kind === 'name') {
    pages.push('name|in=' + esc(rec.a) + '|out=' + esc(impl.formatBookName(rec.a)));
  } else if (rec.kind === 'author') {
    pages.push('author|in=' + esc(rec.a) + '|out=' + esc(impl.formatBookAuthor(rec.a)));
  } else if (rec.kind === 'chapnum') {
    pages.push('num|in=' + esc(rec.a) + '|out=' + impl.getChapterNum(rec.a));
  } else if (rec.kind === 'chapnum_null') {
    pages.push('num|null|out=' + impl.getChapterNum(null));
  } else if (rec.kind === 'pure') {
    pages.push('pure|in=' + esc(rec.a) + '|out=' + esc(impl.getPureChapterName(rec.a)));
  } else if (rec.kind === 'pure_null') {
    pages.push('pure|null|out=' + esc(impl.getPureChapterName(null)));
  } else if (rec.kind === 'f2h') {
    pages.push('f2h|in=' + esc(rec.a) + '|out=' + esc(impl.fullToHalf(rec.a)));
  } else if (rec.kind === 'chn') {
    pages.push('chn|in=' + esc(rec.a) + '|out=' + impl.chineseNumToInt(rec.a));
  } else if (rec.kind === 's2i') {
    pages.push('s2i|in=' + esc(rec.a) + '|out=' + impl.stringToInt(rec.a));
  } else if (rec.kind === 's2i_null') {
    pages.push('s2i|null|out=' + impl.stringToInt(null));
  } else if (rec.kind === 'jac') {
    pages.push('jac|a=' + esc(rec.a) + '|b=' + esc(rec.b) + '|bits=' + bitsHex(impl.jaccardSimilarity.apply(rec.a, rec.b)));
  } else {
    throw new Error('unknown kind: ' + rec.kind);
  }
  return pages;
}

const out = records.map((rec: Rec) => JSON.stringify({ scenario: rec.id, pages: pagesOf(rec).map((text: string) => ({ text })) }));

for (const id of expected) {
  if (!seen.has(id)) {
    violations.push(id + ': golden 场景没有对应的 Cases.records 输入');
  }
}

writeFileSync(actualPath, '[' + out.join(',') + ']\n', 'utf8');
process.stdout.write('replay ' + implPath.replace(here, '.') + ' -> ' + actualPath.replace(here, '.') +
  '  scenarios=' + records.length + ' pages=' + records.reduce((a: number, r: Rec) => a + pagesOf(r).length, 0) + '\n');
if (violations.length > 0) {
  process.stderr.write('FAILED:\n' + violations.join('\n') + '\n');
  process.exit(1);
}
