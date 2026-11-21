// Kotlin 源: .refs/pag-exp/src/model/ReaderTextBackgroundRun.kt
//
// 约定同 ReaderPage.ts。Kotlin 的 data class == 已换成 equals(...)（结构相等），
// 因为这里要靠它判断「前一个字和后一个字用同一张背景图」。

import type { ReaderPage, ReaderElement, ReaderElementText } from "./ReaderPage.ts";
import { ReaderRect, stretchLeftPx, stretchRightPx } from "./ReaderPage.ts";
import type { ReaderTextBackgroundImage } from "./ReaderPage.ts";

/** ReaderTextBackgroundRun 的构造参数。 */
export interface ReaderTextBackgroundRunOptions {
  bounds: ReaderRect;
  contentBounds: ReaderRect;
  image: ReaderTextBackgroundImage;
}

/** ReaderTextBackgroundRun 的 copy 补丁（语义等同 Partial<ReaderTextBackgroundRun>，全部字段可选）。 */
export interface ReaderTextBackgroundRunPatch {
  bounds?: ReaderRect;
  contentBounds?: ReaderRect;
  image?: ReaderTextBackgroundImage;
}

export class ReaderTextBackgroundRun {
  readonly bounds: ReaderRect;
  readonly contentBounds: ReaderRect;
  readonly image: ReaderTextBackgroundImage;

  constructor(options: ReaderTextBackgroundRunOptions) {
    this.bounds = options.bounds;
    this.contentBounds = options.contentBounds;
    this.image = options.image;
  }

  copy(patch: ReaderTextBackgroundRunPatch): ReaderTextBackgroundRun {
    return new ReaderTextBackgroundRun({
      bounds: patch.bounds ?? this.bounds,
      contentBounds: patch.contentBounds ?? this.contentBounds,
      image: patch.image ?? this.image,
    });
  }
}

export function textBackgroundRuns(page: ReaderPage): ReaderTextBackgroundRun[] {
  const runs: ReaderTextBackgroundRun[] = [];
  // 行级合并对照旧 View TextLine.drawStyledBackgrounds：同一行内相邻且同背景图的字合并为一段。
  let previousElement: ReaderElement | null = null;
  for (const element of page.elements) {
    // 胶囊（角色分配 / 背景音乐）对背景完全透明：既不更新 previousElement 也不打断 run。
    if (element.kind === "RoleCast" || element.kind === "BgmScene") continue;
    if (element.kind !== "Text") {
      previousElement = element;
      continue;
    }
    const text: ReaderElementText = element;
    const image = text.style.backgroundImage;
    if (image === null) {
      previousElement = text;
      continue;
    }
    const previous = runs.length > 0 ? runs[runs.length - 1] : null;
    const previousText = previousElement !== null && previousElement.kind === "Text" ? previousElement : null;
    const previousImage = previousText !== null ? previousText.style.backgroundImage : null;
    const previousIsSameImage = previousImage !== null ? previousImage.equals(image) : false;
    const sameRow = previous !== null &&
      Math.abs(previous.contentBounds.top - text.bounds.top) < 0.5 &&
      Math.abs(previous.contentBounds.bottom - text.bounds.bottom) < 0.5;
    const contiguous = previous !== null &&
      Math.abs(previous.contentBounds.right - text.bounds.left) < 1;
    if (
      previous !== null && previousIsSameImage && sameRow &&
      (contiguous || text.continuesBackgroundRun)
    ) {
      runs[runs.length - 1] = previous.copy({
        bounds: previous.bounds.copy({
          right: text.bounds.right + text.backgroundFrameRightPx,
          top: Math.min(previous.bounds.top, text.bounds.top - text.backgroundFrameTopPx),
          bottom: Math.max(previous.bounds.bottom, text.bounds.bottom + text.backgroundFrameBottomPx),
        }),
        contentBounds: previous.contentBounds.copy({ right: text.bounds.right }),
      });
    } else {
      runs.push(new ReaderTextBackgroundRun({
        bounds: text.bounds.copy({
          left: text.bounds.left - text.backgroundFrameLeftPx,
          right: text.bounds.right + text.backgroundFrameRightPx,
          top: text.bounds.top - text.backgroundFrameTopPx,
          bottom: text.bounds.bottom + text.backgroundFrameBottomPx,
        }),
        contentBounds: text.bounds,
        image: image,
      }));
    }
    previousElement = text;
  }
  const framed: ReaderTextBackgroundRun[] = [];
  for (const run of runs) {
    framed.push(run.copy({ bounds: nineSliceFrame(run.image, run.bounds, run.contentBounds.width) }));
  }
  return framed;
}

/**
 * 外框的最后一笔：中间那一格按左/右偏移各自往两侧推出去多少。
 * 夹住用的文字宽必须是**纯文字宽**，不含四周一圈。
 */
export function nineSliceFrame(
  image: ReaderTextBackgroundImage,
  content: ReaderRect,
  textWidthPx: number,
): ReaderRect {
  if (image.fit !== 3) return content;
  return content.copy({
    left: content.left - stretchLeftPx(image, textWidthPx),
    right: content.right + stretchRightPx(image, textWidthPx),
  });
}
