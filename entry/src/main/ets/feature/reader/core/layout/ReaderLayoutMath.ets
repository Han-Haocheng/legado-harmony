// Kotlin 源: .refs/pag-exp/src/layout/ReaderLayoutMath.kt
//
// 约定同 model/ReaderPage.ts。Kotlin Int / Int 是整除，这里用 Math.trunc 保持同一结果。

/** 宽度是原始数组：整章每字一份，装箱会在排版期翻倍字形级的临时占用。 */
export class GlyphClusters {
  readonly text: string[];
  readonly widthsPx: number[];

  constructor(text: string[], widthsPx: number[]) {
    this.text = text;
    this.widthsPx = widthsPx;
  }
}

export function clusterGlyphs(
  text: string,
  measuredWidthsPx: number[],
  start: number = 0,
): GlyphClusters {
  if (!(start >= 0 && start + text.length <= measuredWidthsPx.length)) {
    throw new Error("require failed: start >= 0 && start + text.length <= measuredWidthsPx.size");
  }
  const clusters: string[] = [];
  // 簇数只会少于或等于字符数：先按上限开数组，扫完再收缩。
  const widths: number[] = new Array<number>(text.length).fill(0);
  let index = 0;
  let clusterCount = 0;
  while (index < text.length) {
    const clusterStart = index++;
    widths[clusterCount++] = measuredWidthsPx[start + clusterStart];
    while (index < text.length && measuredWidthsPx[start + index] === 0 &&
      !CODE_POINT_EXCLUSIONS.has(text.charCodeAt(index))
    ) index++;
    clusters.push(text.slice(clusterStart, index));
  }
  return new GlyphClusters(clusters, widths.slice(0, clusterCount));
}

/** ReaderContentBounds 的 copy 补丁（语义等同 Partial<ReaderContentBounds>，全部字段可选）。 */
export interface ReaderContentBoundsPatch {
  widthPx?: number;
  heightPx?: number;
  rightPx?: number;
  bottomPx?: number;
}

export class ReaderContentBounds {
  readonly widthPx: number;
  readonly heightPx: number;
  readonly rightPx: number;
  readonly bottomPx: number;

  constructor(widthPx: number, heightPx: number, rightPx: number, bottomPx: number) {
    this.widthPx = widthPx;
    this.heightPx = heightPx;
    this.rightPx = rightPx;
    this.bottomPx = bottomPx;
  }

  copy(patch: ReaderContentBoundsPatch): ReaderContentBounds {
    return new ReaderContentBounds(
      patch.widthPx ?? this.widthPx,
      patch.heightPx ?? this.heightPx,
      patch.rightPx ?? this.rightPx,
      patch.bottomPx ?? this.bottomPx,
    );
  }
}

export function calculateContentBounds(
  viewportWidthPx: number,
  viewportHeightPx: number,
  paddingLeftPx: number,
  paddingTopPx: number,
  paddingRightPx: number,
  paddingBottomPx: number,
  columns: number = 1,
): ReaderContentBounds {
  if (!(columns > 0)) throw new Error("require failed: columns > 0");
  // Kotlin Int / Int 整除（参数可能为负，所以按向零截断）。
  const columnWidth = Math.trunc(viewportWidthPx / columns);
  const width = Math.max(columnWidth - paddingLeftPx - paddingRightPx, 0);
  const height = Math.max(viewportHeightPx - paddingTopPx - paddingBottomPx, 0);
  return new ReaderContentBounds(width, height, columnWidth - paddingRightPx, paddingTopPx + height);
}

const CODE_POINT_EXCLUSIONS: Set<number> = new Set<number>([0x200B, 0x200C, 0x200D, 0x2060]);
