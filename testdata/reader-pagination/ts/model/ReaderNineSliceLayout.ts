// Kotlin 源: .refs/pag-exp/src/model/ReaderNineSliceLayout.kt
//
// 约定同 ReaderPage.ts。

import type { ReaderRect, ReaderTextBackgroundImage } from "./ReaderPage.ts";
import { ReaderRect as ReaderRectClass, bandOverhangPx, stretchLeftPx, stretchRightPx } from "./ReaderPage.ts";

/** ReaderIntRect 的 copy 补丁（语义等同 Partial<ReaderIntRect>，全部字段可选）。 */
export interface ReaderIntRectPatch {
  left?: number;
  top?: number;
  right?: number;
  bottom?: number;
}

export class ReaderIntRect {
  readonly left: number;
  readonly top: number;
  readonly right: number;
  readonly bottom: number;

  constructor(left: number, top: number, right: number, bottom: number) {
    this.left = left;
    this.top = top;
    this.right = right;
    this.bottom = bottom;
  }

  copy(patch: ReaderIntRectPatch): ReaderIntRect {
    return new ReaderIntRect(
      patch.left ?? this.left,
      patch.top ?? this.top,
      patch.right ?? this.right,
      patch.bottom ?? this.bottom,
    );
  }
}

/** ReaderNineSliceCell 的构造参数。 */
export interface ReaderNineSliceCellOptions {
  source: ReaderIntRect;
  destination: ReaderRect;
  painted: ReaderRect;
}

/** ReaderNineSliceCell 的 copy 补丁（语义等同 Partial<ReaderNineSliceCell>，全部字段可选）。 */
export interface ReaderNineSliceCellPatch {
  source?: ReaderIntRect;
  destination?: ReaderRect;
  painted?: ReaderRect;
}

export class ReaderNineSliceCell {
  readonly source: ReaderIntRect;
  readonly destination: ReaderRect;
  /** 绘制覆盖范围：内部边界外扩半像素，外框边缘保持原位。 */
  readonly painted: ReaderRect;

  constructor(options: ReaderNineSliceCellOptions) {
    this.source = options.source;
    this.destination = options.destination;
    this.painted = options.painted;
  }

  copy(patch: ReaderNineSliceCellPatch): ReaderNineSliceCell {
    return new ReaderNineSliceCell({
      source: patch.source ?? this.source,
      destination: patch.destination ?? this.destination,
      painted: patch.painted ?? this.painted,
    });
  }
}

export class ReaderNineSliceLayout {
  static cells(
    bitmapWidth: number,
    bitmapHeight: number,
    content: ReaderRect,
    frame: ReaderRect,
    image: ReaderTextBackgroundImage,
  ): ReaderNineSliceCell[] {
    if (bitmapWidth <= 0 || bitmapHeight <= 0) return [];
    const borderPx = image.hasNinePatchBorder ? 1 : 0;
    const sourceLeft = borderPx;
    const sourceTop = borderPx;
    const sourceRight = Math.max(bitmapWidth - borderPx, sourceLeft);
    const sourceBottom = Math.max(bitmapHeight - borderPx, sourceTop);
    const sourceWidth = sourceRight - sourceLeft;
    const sourceHeight = sourceBottom - sourceTop;
    const sx: number[] = [
      sourceLeft,
      sourceLeft + Math.round(sourceWidth * coerceIn(image.ninePatchLeft, 0, 1)),
      sourceRight - Math.round(sourceWidth * coerceIn(image.ninePatchRight, 0, 1)),
      sourceRight,
    ];
    const sy: number[] = [
      sourceTop,
      sourceTop + Math.round(sourceHeight * coerceIn(image.ninePatchTop, 0, 1)),
      sourceBottom - Math.round(sourceHeight * coerceIn(image.ninePatchBottom, 0, 1)),
      sourceBottom,
    ];
    // 两条切分线交叉时给中间那一格至少留一个像素可拉，不清空整个列表。
    sx[2] = Math.max(sx[2], Math.min(sx[1] + 1, sourceRight));
    sy[2] = Math.max(sy[2], Math.min(sy[1] + 1, sourceBottom));
    const textWidthPx = content.right - content.left;
    // 中间那一行的上下界是**带子**的两条边，不是文字框。
    const overhangPx = bandOverhangPx(image, content.height);
    const dx: number[] = [
      frame.left,
      content.left - stretchLeftPx(image, textWidthPx),
      content.right + stretchRightPx(image, textWidthPx),
      frame.right,
    ];
    const dy: number[] = [
      frame.top,
      content.top - overhangPx,
      content.bottom + overhangPx,
      frame.bottom,
    ];
    // 目标坐标本来不会交叉，这里同样只夹平、不清空。
    if (dx[1] > dx[2]) dx[2] = dx[1];
    if (dy[1] > dy[2]) dy[2] = dy[1];
    const cells: ReaderNineSliceCell[] = [];
    for (let row = 0; row <= 2; row++) {
      for (let column = 0; column <= 2; column++) {
        if (sx[column] === sx[column + 1] || sy[row] === sy[row + 1]) continue;
        const destination = new ReaderRectClass(dx[column], dy[row], dx[column + 1], dy[row + 1]);
        if (destination.width <= 0 || destination.height <= 0) continue;
        cells.push(new ReaderNineSliceCell({
          source: new ReaderIntRect(sx[column], sy[row], sx[column + 1], sy[row + 1]),
          destination: destination,
          painted: new ReaderRectClass(
            dx[column] > dx[0] ? dx[column] - seamOverlapPx : dx[column],
            dy[row] > dy[0] ? dy[row] - seamOverlapPx : dy[row],
            dx[column + 1] < dx[3] ? dx[column + 1] + seamOverlapPx : dx[column + 1],
            dy[row + 1] < dy[3] ? dy[row + 1] + seamOverlapPx : dy[row + 1],
          ),
        }));
      }
    }
    return cells;
  }
}

function coerceIn(value: number, minimum: number, maximum: number): number {
  if (value < minimum) return minimum;
  if (value > maximum) return maximum;
  return value;
}

/** 内部边界外扩半像素保证切片覆盖到拼缝；外框边缘保持原位。 */
const seamOverlapPx = 0.5;
