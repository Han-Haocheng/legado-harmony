// Kotlin 源: .refs/pag-exp/src/model/ReaderTipRowLayout.kt
//
// 约定同 ReaderPage.ts。

export class ReaderTipRowLayout {
  static lineHeight(fontTopPx: number, fontBottomPx: number): number {
    return Math.max(fontBottomPx - fontTopPx, 0);
  }

  static extent(
    paddingTopPx: number,
    fontTopPx: number,
    fontBottomPx: number,
    paddingBottomPx: number,
    dividerExtentPx: number = 0,
  ): number {
    // F32: 连续 Float 相加
    return paddingTopPx + ReaderTipRowLayout.lineHeight(fontTopPx, fontBottomPx) +
      paddingBottomPx + dividerExtentPx;
  }

  static headerBaseline(paddingTopPx: number, fontTopPx: number): number {
    return paddingTopPx - fontTopPx;
  }

  static footerBaseline(heightPx: number, paddingBottomPx: number, fontBottomPx: number): number {
    return heightPx - paddingBottomPx - fontBottomPx;
  }
}
