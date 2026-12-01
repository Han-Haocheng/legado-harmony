/**
 * MangaRegionDecoder —— 上游 domain/reader/MangaRegionDecoder.kt（51 行，3 个类型）逐项复刻。
 *
 * 上游注释（语义要保留）：坐标位于**显示用、已按 EXIF 校正**的原图上，且在采样之前。
 * 解码边界由宿主选瓦片表示 Tile，契约里不含任何平台句柄/渲染类型；不支持的格式必须显式失败；
 * 实现内部串行化调用；close() 幂等且等待原生任务结束；关闭后已解码的瓦片仍可用；
 * 取消不得产出瓦片。（上游注明该契约目前在 :app 内，不在已校验的 KMP 模块里。）
 *
 * 形态差异：
 *  - 泛型 interface MangaRegionDecoder<Tile> 原样保留（ArkTS 支持泛型接口）；
 *  - val width/height（计算属性）-> 同名 getter；
 *  - 上游内部类 MangaImageOrientation 的 inverse() 返回 Pair<Int, Int>：本端没有 Pair，
 *    用私有类 MangaImagePoint(替换 Pair) 承载；该类 internal，不导出（模块内可见即够）。
 */
export class MangaImageSize {
  readonly width: number;
  readonly height: number;

  constructor(width: number, height: number) {
    this.width = width;
    this.height = height;
  }
}

export class MangaImageRegion {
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

  /** 上游 val width: Int get() = right - left */
  get width(): number {
    return this.right - this.left;
  }

  /** 上游 val height: Int get() = bottom - top */
  get height(): number {
    return this.bottom - this.top;
  }
}

/** 上游 Pair<Int, Int> 的替身：仅用于 EXIF 反变换的坐标缓存 */
class MangaImagePoint {
  readonly x: number;
  readonly y: number;

  constructor(x: number, y: number) {
    this.x = x;
    this.y = y;
  }
}

/**
 * 平台解码边界：宿主选择瓦片表示 Tile。不支持的格式显式失败；调用由实现串行化；
 * close() 幂等并等待原生任务结束；已解码瓦片在关闭后仍可用；取消不得产出瓦片。
 */
export interface MangaRegionDecoder<Tile> {
  /** 上游 val imageSize: MangaImageSize */
  readonly imageSize: MangaImageSize;

  /** 上游 suspend fun decodeRegion(region: MangaImageRegion, sampleSize: Int): Tile */
  decodeRegion(region: MangaImageRegion, sampleSize: number): Promise<Tile>;

  /** 上游 fun close() */
  close(): void;
}

/** EXIF 的 8 种朝向，与 Android/Compose 无关（上游 internal class） */
class MangaImageOrientation {
  private readonly value: number;

  constructor(value: number) {
    this.value = value;
  }

  /** 上游 private val swapsAxes get() = value in 5..8 */
  private swapsAxes(): boolean {
    return this.value >= 5 && this.value <= 8;
  }

  /** 上游 fun displayedSize(raw: MangaImageSize): MangaImageSize */
  displayedSize(raw: MangaImageSize): MangaImageSize {
    return this.swapsAxes() ? new MangaImageSize(raw.height, raw.width) : raw;
  }

  /** 上游 fun rawRegion(region, raw): MangaImageRegion —— 四个角反变换后取包围盒 */
  rawRegion(region: MangaImageRegion, raw: MangaImageSize): MangaImageRegion {
    const corners: MangaImagePoint[] = [
      this.inverse(region.left, region.top, raw),
      this.inverse(region.right, region.top, raw),
      this.inverse(region.left, region.bottom, raw),
      this.inverse(region.right, region.bottom, raw)
    ];
    let minX: number = corners[0].x;
    let minY: number = corners[0].y;
    let maxX: number = corners[0].x;
    let maxY: number = corners[0].y;
    for (let i = 1; i < corners.length; i++) {
      if (corners[i].x < minX) {
        minX = corners[i].x;
      }
      if (corners[i].x > maxX) {
        maxX = corners[i].x;
      }
      if (corners[i].y < minY) {
        minY = corners[i].y;
      }
      if (corners[i].y > maxY) {
        maxY = corners[i].y;
      }
    }
    return new MangaImageRegion(minX, minY, maxX, maxY);
  }

  /** 上游局部函数 inverse(x, y): Pair<Int, Int>，按 8 种朝向逐分支照抄 */
  private inverse(x: number, y: number, raw: MangaImageSize): MangaImagePoint {
    if (this.value === 2) {
      return new MangaImagePoint(raw.width - x, y);
    }
    if (this.value === 3) {
      return new MangaImagePoint(raw.width - x, raw.height - y);
    }
    if (this.value === 4) {
      return new MangaImagePoint(x, raw.height - y);
    }
    if (this.value === 5) {
      return new MangaImagePoint(y, x);
    }
    if (this.value === 6) {
      return new MangaImagePoint(y, raw.height - x);
    }
    if (this.value === 7) {
      return new MangaImagePoint(raw.width - y, raw.height - x);
    }
    if (this.value === 8) {
      return new MangaImagePoint(raw.width - y, x);
    }
    return new MangaImagePoint(x, y);
  }
}
