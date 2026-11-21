// Kotlin 源: .refs/pag-exp/src/model/ReaderImageDrawLayout.kt
//
// 约定同 ReaderPage.ts。

import type { ReaderElementImage, ReaderRect } from "./ReaderPage.ts";

/** ReaderImageDrawLayout 的 copy 补丁（语义等同 Partial<ReaderImageDrawLayout>，全部字段可选）。 */
export interface ReaderImageDrawLayoutPatch {
  leftPx?: number;
  topPx?: number;
  widthPx?: number;
  heightPx?: number;
}

/** 阅读器图片与错误占位图的绘制几何。 */
export class ReaderImageDrawLayout {
  readonly leftPx: number;
  readonly topPx: number;
  readonly widthPx: number;
  readonly heightPx: number;

  constructor(leftPx: number, topPx: number, widthPx: number, heightPx: number) {
    this.leftPx = leftPx;
    this.topPx = topPx;
    this.widthPx = widthPx;
    this.heightPx = heightPx;
  }

  copy(patch: ReaderImageDrawLayoutPatch): ReaderImageDrawLayout {
    return new ReaderImageDrawLayout(
      patch.leftPx ?? this.leftPx,
      patch.topPx ?? this.topPx,
      patch.widthPx ?? this.widthPx,
      patch.heightPx ?? this.heightPx,
    );
  }

  /** 整图按比例内接居中。 */
  static fitCenter(
    container: ReaderRect,
    imageWidthPx: number,
    imageHeightPx: number,
  ): ReaderImageDrawLayout | null {
    if (
      container.width <= 0 || container.height <= 0 ||
      imageWidthPx <= 0 || imageHeightPx <= 0
    ) return null;
    const scale = Math.min(container.width / imageWidthPx, container.height / imageHeightPx);
    const width = imageWidthPx * scale;
    const height = imageHeightPx * scale;
    return new ReaderImageDrawLayout(
      container.left + (container.width - width) / 2,
      container.top + (container.height - height) / 2,
      width,
      height,
    );
  }

  /**
   * 文字嵌入的行内图几何，对照旧 View ImageColumn.draw：
   * 宽恒为一个字符格，高按**实际加载到的位图**长宽比换算，div 为负时向上下对称溢出。
   */
  static inlineCell(
    container: ReaderRect,
    imageWidthPx: number,
    imageHeightPx: number,
  ): ReaderImageDrawLayout | null {
    if (container.width <= 0 || imageWidthPx <= 0 || imageHeightPx <= 0) return null;
    // F32: container.width * imageHeightPx / imageWidthPx（Kotlin 里 Int 参与除法前先转 Float）
    const height = (container.width * imageHeightPx) / imageWidthPx;
    return new ReaderImageDrawLayout(
      container.left,
      container.top + (container.height - height) / 2,
      container.width,
      height,
    );
  }

  /** 行内图走旧 ImageColumn 的字符格几何；整图保持按比例内接居中。 */
  static forElement(
    element: ReaderElementImage,
    imageWidthPx: number,
    imageHeightPx: number,
  ): ReaderImageDrawLayout | null {
    return element.inline
      ? ReaderImageDrawLayout.inlineCell(element.bounds, imageWidthPx, imageHeightPx)
      : ReaderImageDrawLayout.fitCenter(element.bounds, imageWidthPx, imageHeightPx);
  }
}
