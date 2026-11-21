// Kotlin 源: .refs/pag-exp/src/model/ReaderUnderlineRun.kt
//
// 约定同 ReaderPage.ts。Kotlin 的 data class == 已换成 equals(...)（结构相等）。

import type { ReaderPage, ReaderRect } from "./ReaderPage.ts";
import type { ReaderUnderline } from "./ReaderPage.ts";

/** ReaderUnderlineRun 的构造参数。 */
export interface ReaderUnderlineRunOptions {
  bounds: ReaderRect;
  underline: ReaderUnderline;
}

/** ReaderUnderlineRun 的 copy 补丁（语义等同 Partial<ReaderUnderlineRun>，全部字段可选）。 */
export interface ReaderUnderlineRunPatch {
  bounds?: ReaderRect;
  underline?: ReaderUnderline;
}

export class ReaderUnderlineRun {
  readonly bounds: ReaderRect;
  readonly underline: ReaderUnderline;

  constructor(options: ReaderUnderlineRunOptions) {
    this.bounds = options.bounds;
    this.underline = options.underline;
  }

  copy(patch: ReaderUnderlineRunPatch): ReaderUnderlineRun {
    return new ReaderUnderlineRun({
      bounds: patch.bounds ?? this.bounds,
      underline: patch.underline ?? this.underline,
    });
  }
}

/** Coalesces adjacent styled text exactly once per visual line. */
export function underlineRuns(page: ReaderPage): ReaderUnderlineRun[] {
  const runs: ReaderUnderlineRun[] = [];
  let previousUnderlinedText: boolean = false;
  for (const element of page.elements) {
    if (element.kind !== "Text") continue;
    const underline = element.style.underline;
    if (underline === null) {
      previousUnderlinedText = false;
      continue;
    }
    const previous = runs.length > 0 ? runs[runs.length - 1] : null;
    if (
      previous !== null && previousUnderlinedText && previous.underline.equals(underline) &&
      Math.abs(previous.bounds.top - element.bounds.top) < 0.5 &&
      Math.abs(previous.bounds.bottom - element.bounds.bottom) < 0.5 &&
      // Glyph bounds intentionally exclude letter- and justification-spacing: a continuous rule
      // on the same visual row must span those gaps.
      element.bounds.left >= previous.bounds.right
    ) {
      runs[runs.length - 1] = previous.copy({
        bounds: previous.bounds.copy({ right: element.bounds.right }),
      });
    } else {
      runs.push(new ReaderUnderlineRun({ bounds: element.bounds, underline: underline }));
    }
    previousUnderlinedText = true;
  }
  return runs;
}
