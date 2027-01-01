/**
 * 上游 utils/SvgBitmapSizePolicy.kt（19 行）1:1 落地。
 *
 *   internal data class SvgBitmapSize(val width: Int, val height: Int)
 *   internal object SvgBitmapSizePolicy {
 *       fun fitWithin(sourceWidth: Int, sourceHeight: Int, maxWidth: Int?, maxHeight: Int?): SvgBitmapSize?
 *   }
 *
 *  - 源宽/高任一 <= 0 → null。
 *  - maxWidth / maxHeight 为 null 或 <= 0 时该维度缩放比按 1.0（即不限制）。
 *  - scale = min(1.0, min(widthScale, heightScale))；结果 floor 后 coerceAtLeast(1)。
 *
 * 类型映射：data class → class（两只读字段）；object → 静态方法类（仓内 AlphanumComparator 同类约定）；
 * 上游 internal 可见性在 ArkTS 无对应，改为 export 供 case 重放与后续 SvgUtils 使用。
 */
export class SvgBitmapSize {
  readonly width: number;
  readonly height: number;

  constructor(width: number, height: number) {
    this.width = width;
    this.height = height;
  }
}

export class SvgBitmapSizePolicy {
  static fitWithin(sourceWidth: number, sourceHeight: number, maxWidth: number | null, maxHeight: number | null): SvgBitmapSize | null {
    if (sourceWidth <= 0 || sourceHeight <= 0) {
      return null;
    }
    let widthScale: number = 1.0;
    if (maxWidth !== null && maxWidth > 0) {
      widthScale = maxWidth / sourceWidth;
    }
    let heightScale: number = 1.0;
    if (maxHeight !== null && maxHeight > 0) {
      heightScale = maxHeight / sourceHeight;
    }
    const scale: number = Math.min(1.0, Math.min(widthScale, heightScale));
    const width: number = Math.max(1, Math.floor(sourceWidth * scale));
    const height: number = Math.max(1, Math.floor(sourceHeight * scale));
    return new SvgBitmapSize(width, height);
  }
}
