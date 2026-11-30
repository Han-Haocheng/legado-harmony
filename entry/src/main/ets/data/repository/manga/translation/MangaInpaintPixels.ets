/**
 * MangaInpaintPixels —— 上游 MangaInpaintPixels.kt（51 行）的纯算部分复刻。
 * 张量准备与遮罩合成留在共享层：它们是纯像素数学，仓储需要 `mangaCompositeInpainting`
 * 保证 runtime 返回整帧结果时，修复像素也只落在遮罩内。
 *
 * 拆分（C 类）：
 *  - 纯算且已实现：mangaInpaintTargetSize / mangaInpaintPixelsFromResized / mangaCompositeInpainting
 *  - 平台部分：mangaInpaintInput 需要 Bitmap.createScaledBitmap + getPixels 的等价物（PixelMap 缩放读像素），留 TODO
 *
 * 静默数值差异（不会报错只会计错，审计先看这里）：
 *  1. `(512 - width) / 2`、`index / 512`、`index / bitmap.width`、`index % bitmap.width * width / bitmap.width`
 *     全是 **Kotlin 整数除法**（向零取整）→ 全部 Math.floor；写成 `/` 会得到浮点下标，数组取值变 undefined 且不抛错。
 *  2. `roundToInt()` -> Math.round（.5 向正无穷，与 java.lang.Math.round 同语义）；再 `.coerceIn(1, 512)`。
 *  3. `floor((x + .5) * bw / width - .5).toInt()` 是**反向映射**（目标像素中心 → 源坐标），不是正向缩放；
 *     漏掉 `- .5` 会让映射整体右移半像素。
 *  4. `(0..1).any { dy -> (0..1).any { dx -> mask[...] } }` 是 **2×2 双线性覆盖**：
 *     降采样时每个目标像素由 2×2 源像素贡献，只采单点会让小笔画在张量里消失且不报错。
 *  5. `(sy + dy).coerceIn(0, h - 1)` 两端都要夹，漏掉上界会让越界读成 undefined。
 *  6. 遮罩反向投影 `((index / bw) * height / bh + top) * 512 + (index % bw) * width / bw + left` 是**左结合整数除法**，
 *     不能先乘后除（会溢出/偏差）。
 *  7. `mangaCompositeInpainting` 用 `original[i] and 0xff000000` **保留原 alpha、只替换 RGB**；
 *     写成 `or (repaired[i] and 0x00ffffff)` 少了 alpha 保护会把修复图的 alpha 带进来（颜色错但不崩）。
 *  8. `0xff000000.toInt()` 在 Kotlin 是负常量；JS 侧用 `-0x1000000` 或 `0xff000000 | 0`，别写成 4278190080（超出 32 位有符号）。
 *
 * 形态差异：`data class MangaInpaintInput` -> class（readonly 字段）；`IntArray` -> number[]；`BooleanArray` -> boolean[]；
 * `require(...)` -> 抛 Error（消息与上游语义一致）。
 */
import { image } from '@kit.ImageKit';

/** 上游 data class MangaInpaintInput（6 字段）。 */
export class MangaInpaintInput {
  readonly pixels: number[];
  readonly mask: boolean[];
  readonly left: number;
  readonly top: number;
  readonly width: number;
  readonly height: number;

  constructor(pixels: number[], mask: boolean[], left: number, top: number, width: number, height: number) {
    this.pixels = pixels;
    this.mask = mask;
    this.left = left;
    this.top = top;
    this.width = width;
    this.height = height;
  }
}

/** 上游 scale/width/height/left/top 四步（纯算，字节对照见文件头）。 */
export class MangaInpaintTarget {
  readonly width: number;
  readonly height: number;
  readonly left: number;
  readonly top: number;

  constructor(width: number, height: number, left: number, top: number) {
    this.width = width;
    this.height = height;
    this.left = left;
    this.top = top;
  }
}

export function mangaInpaintTargetSize(bitmapWidth: number, bitmapHeight: number): MangaInpaintTarget {
  const scale = Math.min(512 / bitmapWidth, 512 / bitmapHeight);
  let width = Math.round(bitmapWidth * scale);
  width = Math.min(Math.max(width, 1), 512);
  let height = Math.round(bitmapHeight * scale);
  height = Math.min(Math.max(height, 1), 512);
  // Kotlin (512 - width) / 2 是整数除法
  const left = Math.floor((512 - width) / 2);
  const top = Math.floor((512 - height) / 2);
  return new MangaInpaintTarget(width, height, left, top);
}

/**
 * 上游 mangaInpaintInput 的纯算后半段：给定**已缩放**的 source（width×height）与全分辨率 mask，
 * 生成 512×512 张量像素与 holes 遮罩。缩放本身（createScaledBitmap + getPixels）由平台提供。
 */
export function mangaInpaintPixelsFromResized(source: number[], bitmapWidth: number, bitmapHeight: number,
  mask: boolean[]): MangaInpaintInput {
  if (mask.length !== bitmapWidth * bitmapHeight) {
    throw new Error('mask size does not match the bitmap');
  }
  const target = mangaInpaintTargetSize(bitmapWidth, bitmapHeight);
  const width = target.width;
  const height = target.height;
  const left = target.left;
  const top = target.top;
  if (source.length < width * height) {
    throw new Error('resized source is smaller than the target size');
  }
  const pixels: number[] = new Array<number>(512 * 512).fill(0);
  for (let index = 0; index < pixels.length; index++) {
    const row = Math.floor(index / 512);
    const column = index % 512;
    const sy = Math.min(Math.max(row - top, 0), height - 1);
    const sx = Math.min(Math.max(column - left, 0), width - 1);
    pixels[index] = source[sy * width + sx];
  }
  const holes: boolean[] = new Array<boolean>(pixels.length).fill(false);
  // RGB 走双线性：把 2×2 贡献源像素全部计入，避免把模糊后的字形当成完好背景喂给模型
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const sx = Math.floor(Math.floor((x + 0.5) * bitmapWidth / width - 0.5));
      const sy = Math.floor(Math.floor((y + 0.5) * bitmapHeight / height - 0.5));
      let covered = false;
      for (let dy = 0; dy <= 1 && !covered; dy++) {
        for (let dx = 0; dx <= 1; dx++) {
          const my = Math.min(Math.max(sy + dy, 0), bitmapHeight - 1);
          const mx = Math.min(Math.max(sx + dx, 0), bitmapWidth - 1);
          if (mask[my * bitmapWidth + mx]) {
            covered = true;
            break;
          }
        }
      }
      holes[(y + top) * 512 + x + left] = covered;
    }
  }
  for (let index = 0; index < mask.length; index++) {
    if (!mask[index]) {
      continue;
    }
    const row = Math.floor(Math.floor(Math.floor(index / bitmapWidth) * height) / bitmapHeight);
    const column = Math.floor(Math.floor((index % bitmapWidth) * width) / bitmapWidth);
    holes[(row + top) * 512 + column + left] = true;
  }
  return new MangaInpaintInput(pixels, holes, left, top, width, height);
}

/** 上游 mangaCompositeInpainting：遮罩内保留原 alpha、只取修复图 RGB。 */
export function mangaCompositeInpainting(original: number[], repaired: number[], mask: boolean[]): number[] {
  if (!(original.length === repaired.length && original.length === mask.length)) {
    throw new Error('original, repaired and mask must have the same size');
  }
  const result: number[] = new Array<number>(original.length).fill(0);
  for (let i = 0; i < original.length; i++) {
    if (mask[i]) {
      result[i] = ((original[i] & -0x1000000) | (repaired[i] & 0x00ffffff));
    } else {
      result[i] = original[i];
    }
  }
  return result;
}

/**
 * 上游 mangaInpaintInput：平台部分留 TODO。
 * 缺的两件事：
 *  ① `Bitmap.createScaledBitmap(bitmap, width, height, true)` 的等价物（PixelMap 缩放，@kit.ImageKit 有 scaling 能力但需异步接口）；
 *  ② `Bitmap.getPixels(...)` 的等价物（PixelMap.readPixelsToBuffer / getPixelMap 后读像素）。
 * 拿到 source（width×height）后直接调用 `mangaInpaintPixelsFromResized` 即可，纯算部分已验证。
 */
export function mangaInpaintInput(bitmap: image.PixelMap, mask: boolean[]): MangaInpaintInput {
  throw new Error('TODO: mangaInpaintInput 依赖 PixelMap 缩放与读像素（createScaledBitmap/getPixels 等价物），尚未落地');
}

