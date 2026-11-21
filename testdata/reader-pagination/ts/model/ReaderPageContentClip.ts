// Kotlin 源: .refs/pag-exp/src/model/ReaderPageContentClip.kt
//
// 约定同 ReaderPage.ts。Kotlin 里有两个同名扩展（ReaderPage.contentClipRect(backgroundRuns) 与
// ReaderPageWindow.contentClipRect()），TS 模块级函数不能重载，窗口版改名为
// contentClipRectOfWindow。

import type { ReaderPage, ReaderPageWindow, ReaderElement, ReaderRect } from "./ReaderPage.ts";
import { ReaderRect as ReaderRectClass } from "./ReaderPage.ts";
import type { ReaderUnderline } from "./ReaderPage.ts";
import type { ReaderTextBackgroundRun } from "./ReaderTextBackgroundRun.ts";
import { textBackgroundRuns } from "./ReaderTextBackgroundRun.ts";

/**
 * 滚动模式内容裁剪的外扩量：阴影半径 + 2 与斜体字号 * 0.25。
 * 取页内所有文字元素的最大值。
 */
export function contentClipPadPx(page: ReaderPage): number {
  let pad = 0;
  for (const element of page.elements) {
    if (element.kind !== "Text") continue;
    const shadow = element.style.shadow;
    if (shadow !== null) {
      pad = Math.max(pad, Math.max(shadow.radiusPx, 0) + SHADOW_RADIUS_PADDING_PX);
    }
    if (element.style.italic) {
      // F32: font-size * 0.25f
      pad = Math.max(pad, element.style.fontSizePx * ITALIC_PAD_RATIO);
    }
  }
  return pad;
}

/** 背景图真正画出来的那一块：只有九宫格会越出文字框。 */
export function drawnBounds(run: ReaderTextBackgroundRun): ReaderRect {
  return run.image.fit === 3 ? run.bounds : run.contentBounds;
}

/** 下划线最低像素相对文字行盒底边的距离。 */
function bottomOverhangPx(underline: ReaderUnderline): number {
  const halfStroke = Math.max(underline.widthPx, 1) / 2;
  let overhang: number;
  if (underline.mode === 1 || underline.mode === 2) {
    overhang = underline.offsetPx + halfStroke;
  } else if (underline.mode === 3) {
    overhang = underline.offsetPx + Math.abs(underline.waveAmplitudePx) + halfStroke;
  } else if (underline.mode === 4) {
    overhang = underline.offsetPx + Math.max(underline.doubleLineGapPx, 0) + underline.widthPx + halfStroke;
  } else if (underline.mode === 5) {
    overhang = underline.offsetPx + SVG_BASELINE_PX + halfStroke;
  } else {
    overhang = 0;
  }
  return Math.max(overhang, 0);
}

/** 只报告会画到行盒下方的装饰。 */
function decorationBottomPx(element: ReaderElement): number | null {
  if (element.kind === "Text") {
    const underline = element.style.underline;
    return underline !== null ? element.bounds.bottom + bottomOverhangPx(underline) : null;
  }
  if (element.kind === "Rule") {
    return element.bounds.bottom + Math.max(element.widthPx, 1) / 2;
  }
  return null;
}

/** 内容裁剪框：内容矩形 ∪ 每个背景实际画出来的矩形 ∪ 底部下划线装饰。 */
export function contentClipRect(
  page: ReaderPage,
  backgroundRuns: ReaderTextBackgroundRun[],
): ReaderRect {
  const pad = contentClipPadPx(page);
  let left = page.contentLeftPx - pad;
  let top = page.contentTopPx - pad;
  let right = page.contentRightPx + pad;
  let bottom = page.contentBottomPx + pad;
  for (const element of page.elements) {
    const elementBottom = decorationBottomPx(element);
    if (elementBottom !== null) bottom = Math.max(bottom, elementBottom);
  }
  for (const run of backgroundRuns) {
    const drawn = drawnBounds(run);
    left = Math.min(left, drawn.left);
    top = Math.min(top, drawn.top);
    right = Math.max(right, drawn.right);
    bottom = Math.max(bottom, drawn.bottom);
  }
  return new ReaderRectClass(left, top, right, bottom);
}

/** 滚动四页共用固定视口。Kotlin: ReaderPageWindow.contentClipRect()。 */
export function contentClipRectOfWindow(window: ReaderPageWindow): ReaderRect | null {
  const viewport = window.current;
  if (viewport === null) return null;
  const pages: ReaderPage[] = [];
  if (window.previous !== null) pages.push(window.previous);
  pages.push(viewport);
  if (window.next !== null) pages.push(window.next);
  if (window.nextPlus !== null) pages.push(window.nextPlus);
  let pad = Number.NEGATIVE_INFINITY;
  for (const page of pages) {
    pad = Math.max(pad, contentClipPadPx(page));
  }
  let left = viewport.contentLeftPx - pad;
  let right = viewport.contentRightPx + pad;
  for (const page of pages) {
    for (const run of textBackgroundRuns(page)) {
      const drawn = drawnBounds(run);
      left = Math.min(left, drawn.left);
      right = Math.max(right, drawn.right);
    }
  }
  return new ReaderRectClass(
    left,
    viewport.contentTopPx - pad,
    right,
    viewport.contentBottomPx + pad,
  );
}

const SHADOW_RADIUS_PADDING_PX = 2;
const ITALIC_PAD_RATIO = 0.25;
const SVG_BASELINE_PX = 50;
