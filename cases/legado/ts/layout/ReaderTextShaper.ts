// Kotlin 源: .refs/pag-exp/src/layout/ReaderTextShaper.kt
//
// 约定同 model/ReaderPage.ts。

import type { GlyphClusters } from "./ReaderLayoutMath.ts";

/** Actual font bounds at the shaped size, without leaking Android Paint into pagination. */
export class ReaderFontBounds {
  readonly topPx: number;
  readonly bottomPx: number;
  readonly descentPx: number;

  constructor(topPx: number, bottomPx: number, descentPx: number) {
    this.topPx = topPx;
    this.bottomPx = bottomPx;
    this.descentPx = descentPx;
  }

  get heightPx(): number {
    return this.bottomPx - this.topPx;
  }

  get baselineOffsetPx(): number {
    return this.heightPx - this.descentPx;
  }

  copy(patch: Partial<ReaderFontBounds>): ReaderFontBounds {
    return new ReaderFontBounds(
      patch.topPx ?? this.topPx,
      patch.bottomPx ?? this.bottomPx,
      patch.descentPx ?? this.descentPx,
    );
  }
}

/** Line box used by Android Layout: ascent/descent/leading rather than glyph-extreme bounds. */
export class ReaderFontLineMetrics {
  readonly heightPx: number;
  readonly baselineOffsetPx: number;
  /** Positive distances from the baseline, excluding leading. */
  readonly ascentPx: number;
  readonly descentPx: number;

  constructor(heightPx: number, baselineOffsetPx: number, ascentPx?: number, descentPx?: number) {
    this.heightPx = heightPx;
    this.baselineOffsetPx = baselineOffsetPx;
    this.ascentPx = ascentPx !== undefined ? ascentPx : baselineOffsetPx;
    this.descentPx = descentPx !== undefined ? descentPx : heightPx - baselineOffsetPx;
  }

  copy(patch: Partial<ReaderFontLineMetrics>): ReaderFontLineMetrics {
    return new ReaderFontLineMetrics(
      patch.heightPx ?? this.heightPx,
      patch.baselineOffsetPx ?? this.baselineOffsetPx,
      patch.ascentPx ?? this.ascentPx,
      patch.descentPx ?? this.descentPx,
    );
  }
}

/**
 * Kotlin 的 fun interface。分页算法本身不调用它（宽度由平台侧量好传入），
 * 这里保留契约以便将来接 ArkUI 的文本测量。
 */
export interface ReaderTextShaper {
  shape(text: string): GlyphClusters;
  readonly fontBounds?: ReaderFontBounds | null;
  readonly fontLineMetrics?: ReaderFontLineMetrics | null;
}
