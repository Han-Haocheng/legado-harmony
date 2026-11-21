/**
 * 分页门禁重放：用 ts/ 镜像（由生产 `feature/reader/core/**` 生成）跑 16 个场景。
 *
 * 上游：app/src/main/java/io/legado/app/feature/reader/core/layout/ReaderPaginator.kt（1,075 行）
 * 采用版：harmony/entry/src/main/ets/feature/reader/core/layout/ReaderPaginator.ets（1,639 行）
 *
 * 布局输入全部来自 layout.json（含 signature 校验）：任何影响分页的常量改动都必须同步改夹具，
 * 否则 signature 不匹配会直接失败——避免「分页变了还是输入变了」分不清。
 */
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import {
  ReaderPaginator,
  ReaderPaginationConfig,
  ReaderTextAlignment,
  ReaderMeasuredBlockInlineParagraph,
  ReaderMeasuredInlineItemText,
  ReaderMeasuredBlockBlankLine,
} from './ts/layout/ReaderPaginator.ts';
import { ReaderTextStyle } from './ts/model/ReaderPage.ts';

const dir = import.meta.dirname;
const layout = JSON.parse(readFileSync(dir + '/layout.json', 'utf8'));

function canonical(o: unknown): string {
  if (o === null || typeof o !== 'object') return JSON.stringify(o);
  if (Array.isArray(o)) return '[' + o.map(canonical).join(',') + ']';
  const obj = o as Record<string, unknown>;
  return '{' + Object.keys(obj).sort().map((k) => JSON.stringify(k) + ':' + canonical(obj[k])).join(',') + '}';
}

const { signature, ...body } = layout;
const actualSignature = 'sha256:' + createHash('sha256').update(canonical(body)).digest('hex');
if (actualSignature !== signature) {
  console.error('layout.json signature mismatch: ' + actualSignature + ' != ' + signature);
  console.error('夹具被改过：确认改动后跑 make-layout.mjs 重算 signature。');
  process.exit(2);
}

const D = layout.defaults;
const stress = layout.stress;
const style = new ReaderTextStyle({ colorArgb: 0xff111111 | 0, fontSizePx: D.fontSizePx });

function textBlock(
  text: string,
  widths: number[],
  position = 0,
  indent = 0,
  alignment = ReaderTextAlignment.START,
  lineHeightPx = D.lineHeightPx,
  letterSpacingPx: number | null = null,
): ReaderMeasuredBlockInlineParagraph {
  let offset = 0;
  const items: ReaderMeasuredInlineItemText[] = [];
  for (let i = 0; i < text.length; i++) {
    items.push(new ReaderMeasuredInlineItemText({
      value: text.charAt(i),
      widthPx: widths[i],
      style,
      chapterPosition: position + offset,
    }));
    offset += 1;
  }
  return new ReaderMeasuredBlockInlineParagraph({
    items,
    indentCharacters: indent,
    alignment,
    lineHeightPx,
    baselineOffsetPx: D.baselineOffsetPx,
    baseTextSizePx: D.fontSizePx,
    letterSpacingPx,
  });
}

function uniform(text: string, width = D.uniformTextWidthPx): number[] {
  return Array.from({ length: text.length }, () => width);
}

function config(overrides: Record<string, number> = {}): ReaderPaginationConfig {
  return new ReaderPaginationConfig({
    chapterIndex: 0,
    chapterTitle: D.chapterTitle,
    viewportWidthPx: overrides.viewportWidthPx ?? D.viewportWidthPx,
    viewportHeightPx: overrides.viewportHeightPx ?? D.viewportHeightPx,
    paddingLeftPx: D.paddingLeftPx,
    paddingTopPx: D.paddingTopPx,
    paddingRightPx: D.paddingRightPx,
    paddingBottomPx: overrides.paddingBottomPx ?? D.paddingBottomPx,
    lineHeightPx: D.lineHeightPx,
    baselineOffsetPx: D.baselineOffsetPx,
    paragraphSpacingPx: overrides.paragraphSpacingPx ?? D.paragraphSpacingPx,
    columnCount: overrides.columnCount ?? D.columnCount,
  });
}

function bigConfig(big: { widthPx: number; heightPx: number; lineHeightPx: number; columnCount: number; paddingPx: number }): ReaderPaginationConfig {
  return new ReaderPaginationConfig({
    chapterIndex: 1,
    chapterTitle: '压力测试章',
    viewportWidthPx: big.widthPx,
    viewportHeightPx: big.heightPx,
    paddingLeftPx: big.paddingPx,
    paddingTopPx: big.paddingPx,
    paddingRightPx: big.paddingPx,
    paddingBottomPx: big.paddingPx,
    lineHeightPx: big.lineHeightPx,
    baselineOffsetPx: big.lineHeightPx * 0.8,
    paragraphSpacingPx: 4,
    columnCount: big.columnCount,
  });
}

function run(name: string, blocks: unknown[], cfg: ReaderPaginationConfig): unknown {
  const pages = ReaderPaginator.paginateBlocks(blocks as never, cfg);
  return {
    scenario: name,
    pageCount: pages.length,
    pages: pages.map((p) => ({
      pageIndex: p.id.pageIndex,
      text: p.text,
      elements: p.elements.length,
      heightPx: p.heightPx,
      scrollExtentPx: p.scrollExtentPx,
    })),
  };
}

const S = layout.scenarios;
const out: unknown[] = [];

for (const name of Object.keys(S)) {
  const sc = S[name];
  if (sc.stress) {
    const big = stressText(stress.bigLength);
    out.push(run(name, [textBlock(big, stressWidths(big), 0, 0, ReaderTextAlignment.START, D.lineHeightPx)], bigConfig(sc.big)));
    continue;
  }
  if (sc.paras) {
    const paras: unknown[] = [];
    for (let idx = 0; idx < stress.paraCount; idx++) {
      const t = stressText(stress.paraLength);
      paras.push(textBlock(t, stressWidths(t), idx * (stress.paraLength + 1), 0, ReaderTextAlignment.START, D.lineHeightPx));
    }
    out.push(run(name, paras, bigConfig(sc.big)));
    continue;
  }
  if (sc.punct) {
    const baseText = stressText(stress.punctBaseLength);
    let punctText = '';
    for (let i = 0; i < baseText.length; i += stress.punctEvery) {
      punctText += baseText.slice(i, i + stress.punctEvery) + '，。';
    }
    out.push(run(name, [textBlock(punctText, stressWidths(punctText), 0, 0, ReaderTextAlignment.START, D.lineHeightPx)], bigConfig(sc.big)));
    continue;
  }

  const text: string = sc.text;
  const overrides: Record<string, number> = sc.overrides ?? {};
  let widths: number[];
  if (sc.widthKind === 'en') {
    widths = Array.from(text, (c) => (c === ' ' ? D.enSpaceWidthPx : D.enWordWidthPx));
  } else {
    widths = uniform(text);
  }
  const alignment = sc.alignment === 'CENTER' ? ReaderTextAlignment.CENTER : ReaderTextAlignment.START;
  const letterSpacing = sc.letterSpacingPx ?? null;
  const blocks: unknown[] = [];
  if (sc.blocks === 2) {
    blocks.push(textBlock(text, widths, 0, sc.indent ?? 0, alignment, D.lineHeightPx, letterSpacing));
    if (sc.blankLine) {
      blocks.push(new ReaderMeasuredBlockBlankLine({
        chapterPosition: text.length,
        lineHeightPx: D.lineHeightPx,
        lineSpacingMultiplier: 1,
      }));
      blocks.push(textBlock(text, widths, text.length + 1, sc.indent ?? 0, alignment, D.lineHeightPx, letterSpacing));
    } else {
      blocks.push(textBlock(text, widths, text.length, sc.indent ?? 0, alignment, D.lineHeightPx, letterSpacing));
    }
  } else {
    blocks.push(textBlock(text, widths, 0, sc.indent ?? 0, alignment, D.lineHeightPx, letterSpacing));
  }
  out.push(run(name, blocks, config(overrides)));
}

console.log(JSON.stringify(out));

function stressText(n: number): string {
  let s = '';
  for (let i = 0; i < n; i++) s += stress.alphabet.charAt(i % stress.alphabet.length);
  return s;
}
function stressWidths(t: string): number[] {
  return Array.from({ length: t.length }, (_, i) => 8 + ((i * 37) % 13));
}
