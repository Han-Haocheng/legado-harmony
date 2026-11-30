/**
 * MangaShapeGeometry —— 上游 data/repository/manga/translation/MangaShapeGeometry.kt（15 行）逐项复刻。
 * 几何适配自 ciddwd/overlay-translator（64a7aa2），Apache-2.0，见上游 assets/manga-vision/NOTICE.txt。
 * 形态差异：data class -> class；internal -> export（ArkTS 无模块内可见性，导出仅为跨文件可见）；
 * BooleanArray -> boolean[]；init { require(...) } -> 构造器校验；until 区间 -> 显式比较。
 */

export class MangaShapeRect {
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

  get width(): number {
    return this.right - this.left;
  }

  get height(): number {
    return this.bottom - this.top;
  }
}

export class MangaInstanceMask {
  readonly left: number;
  readonly top: number;
  readonly width: number;
  readonly height: number;
  readonly pixels: boolean[];

  constructor(left: number, top: number, width: number, height: number, pixels: boolean[]) {
    if (!(width >= 0 && height >= 0 && pixels.length === width * height)) {
      throw new Error('Invalid instance mask dimensions');
    }
    this.left = left;
    this.top = top;
    this.width = width;
    this.height = height;
    this.pixels = pixels;
  }

  get right(): number {
    return this.left + this.width;
  }

  get bottom(): number {
    return this.top + this.height;
  }

  contains(x: number, y: number): boolean {
    return x >= this.left && x < this.right && y >= this.top && y < this.bottom &&
      this.pixels[(y - this.top) * this.width + x - this.left];
  }
}
