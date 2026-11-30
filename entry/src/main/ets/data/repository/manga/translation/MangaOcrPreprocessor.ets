/**
 * MangaOcrPreprocessor —— 上游 data/repository/manga/translation/MangaOcrPreprocessor.kt（95 行）逐项复刻。
 * 判据：OCR 输入的工作副本（可选放大 / 反色 / 二值化）。**纯计算真实现 + 不变量 oracle；像素部分只留签名 + TODO**。
 * 上游 SPDX 头（要保留）：Apache-2.0；处理顺序与 Otsu 参考 overlay-translator BitmapPreprocessor（Apache-2.0）。
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                             | 判类                                        | 本文件状态                     |
 *  | MangaOcrInputSize（data class）       | 值对象                                      | 真实现（class + clone）         |
 *  | mangaOcrInputSize(w, h, upscale2x)    | 纯计算（2x / 4096 边长 / 4M 像素三重上限）   | 真实现                         |
 *  | withMangaOcrInput(source, options, b) | 像素/协程（预处理副本 + 回收 + 取消面）      | 只留签名 + TODO                |
 *  | mangaOcrPreprocess(source, options)   | 像素（createScaledBitmap / getPixels / setPixels）| 只留签名 + TODO            |
 *  | 局部 fun luma(pixel)                  | 纯计算（alpha 合成 + 299/587/114）           | 真实现，导出 mangaOcrLuma       |
 *  | 像素改写内联分支（binarize / invert）  | 纯计算（阈值比较 + 通道异或）                | 真实现，导出 mangaOcrBinarizedPixel / mangaOcrInvertedPixel |
 *  | mangaOtsuThreshold(histogram)          | 纯计算（类间方差最大，初始 127）             | 真实现                         |
 *
 * TODO(像素层)：2 个 suspend 成员只留签名并抛 TODO，缺口是平台能力与未落地依赖，不是算术——
 *   ① Bitmap.createScaledBitmap(src, w, h, true)（滤波缩放）与 Bitmap.copy(ARGB_8888, true) 的等价物；
 *   ② Bitmap.isMutable / Bitmap.recycle 的等价生命周期（PixelMap 无 mutable 概念，写回需重建）；
 *   ③ Bitmap.getPixels(row, offset, stride, x, y, w, 1) / setPixels(...) 的逐行读写；
 *   ④ withContext(Dispatchers.Default) 与 currentCoroutineContext().ensureActive() 的取消面
 *      （取消后仍持有工作图直到消费者退出）；
 *   ⑤ 「on failure every allocated working bitmap is released」的所有权分支（source 由调用方持有）。
 * 纯算术（尺寸上限、luma、二值/反色改写、Otsu 阈值）已全部真实现，落地时本文件只补像素读写与回收。
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. 尺寸上限是**三重**取小：`minOf(if (upscale2x) 2.0 else 1.0, 4096.0 / maxOf(w, h), sqrt(4_194_304.0 / (w*h)))`；
 *     漏掉 sqrt 那项会让 2000x3000 过不了 4M 像素上限，漏掉 4096 那项会让 1x200000 过不了长边上限。
 *  2. `(width * ratio).toInt()` 是 Double 向零截断 → Math.trunc（正数即 floor），最后 coerceAtLeast(1)。
 *  3. `ratio` 的分母是 `width.toLong() * height`（Long 乘法），不是 Int 乘法；大图上 Int 乘法会溢出成负。
 *  4. luma 的 alpha 合成是 `(channel * a + 255 * (255 - a) + 127) / 255` 的**整数除法**（四舍五入到最近），
 *     不是 `channel * a / 255`；丢掉 +127 与 +255*(255-a) 会把半透明像素算成黑。
 *  5. 灰度是 `(299 * r + 587 * g + 114 * b) / 1000` 整数除法（非负处 trunc == floor），不是浮点后四舍五入。
 *  6. invert 在 luma **里面**（先反色再灰度），二值化阈值比较是 `luma > threshold` 的**严格大于**：
 *     等号归黑；改成 >= 会把整幅纯色图翻成黑。
 *  7. 二值输出是 -1（白）与 0xff000000（黑）两个 Int，不是 0xffffffff / 0x000000（前者在 JS 里会变成 4294967295）。
 *  8. 非二值分支是 `(pixel and 0xff000000) or ((pixel xor 0x00ffffff) and 0x00ffffff)`：保留 alpha、翻转 RGB；
 *     写成 `0xffffffff - pixel` 会连 alpha 一起翻。
 *  9. Otsu 的 `threshold` 初值 127：全图同色时循环里 background==0 一直 continue，直到最后 foreground==0 直接 break，
 *     因此阈值**保持 127**——纯白图二值化后仍是白（上游测试就锁这条），别把初值改成 0 或 255。
 * 10. Otsu 的 variance 用 Double（`background.toDouble() * foreground * delta * delta`），比较是**严格大于**：
 *     改成 >= 会让阈值在平台期取到最后一档而不是第一档。
 * 11. `require(histogram.size == 256 && histogram.all { it >= 0 })` 是入参契约，落地时保留（本端 throw）。
 *
 * 形态差异：
 *  - data class MangaOcrInputSize -> class（readonly 字段 + clone()）；
 *  - suspend fun withMangaOcrInput / mangaOcrPreprocess -> async + Promise<T> / Promise<image.PixelMap>；
 *  - android.graphics.Bitmap -> image.PixelMap（平台替身口径见同目录 MangaPageComposer.ets 文件头）；
 *  - 局部 fun luma(pixel) 提到模块级并导出为 mangaOcrLuma（上游是 mangaOcrPreprocess 内的局部函数，
 *    oracle 需要直接对拍这条算术）；两条内联改写分支同理导出为 mangaOcrBinarizedPixel / mangaOcrInvertedPixel；
 *  - `require(w > 0 && h > 0)` -> throw new Error（上游无消息，本端给一条可读消息，属错误处理细节）。
 */
import { image } from '@kit.ImageKit';
import { MangaOcrOptions } from '../../../../domain/model/manga/MangaOcrOptions';

/** 上游 coerceAtLeast(1)。 */
function mangaAtLeastOne(value: number): number {
  return value < 1 ? 1 : value;
}

/** 上游 data class MangaOcrInputSize：工作副本的像素尺寸。 */
export class MangaOcrInputSize {
  readonly width: number;
  readonly height: number;

  constructor(width: number, height: number) {
    this.width = width;
    this.height = height;
  }

  /** 上游 data class copy()：本端只做整实例重建（同目录 data class 口径）。 */
  clone(): MangaOcrInputSize {
    return new MangaOcrInputSize(this.width, this.height);
  }
}

/**
 * 上游 fun mangaOcrInputSize(width, height, upscale2x)：在不改变页面/瓦片归属与归一化帧的前提下，
 * 给可选工作副本设上限——2x 放大、长边 4096、总像素 4M，三者取小后向零截断且不小于 1。
 */
export function mangaOcrInputSize(width: number, height: number, upscale2x: boolean): MangaOcrInputSize {
  if (!(width > 0 && height > 0)) {
    throw new Error('Unsupported OCR input dimensions');
  }
  const scale = upscale2x ? 2 : 1;
  const ratio = Math.min(scale, Math.min(4096 / Math.max(width, height),
    Math.sqrt(4194304 / (width * height))));
  return new MangaOcrInputSize(mangaAtLeastOne(Math.trunc(width * ratio)),
    mangaAtLeastOne(Math.trunc(height * ratio)));
}

/**
 * 上游 suspend fun <T> withMangaOcrInput(source, options, block)：无预处理选项时**直接把原图交给消费者**
 * （不复制、不回收）；否则在后台线程做工作副本，消费者退出后才回收副本，source 永远归调用方。
 */
export async function withMangaOcrInput<T>(source: image.PixelMap, options: MangaOcrOptions,
  block: (prepared: image.PixelMap) => Promise<T>): Promise<T> {
  throw new Error('TODO(依赖像素层): MangaOcrPreprocessor.withMangaOcrInput 需要 ① createScaledBitmap / copy、'
    + '② recycle 等价生命周期、③ Dispatchers.Default 与 ensureActive 的取消面；'
    + '无预处理直接透传 source 的分支与 hasPreprocessing 判据已就位');
}

/**
 * 上游 suspend fun mangaOcrPreprocess(source, options)：按三重上限建工作副本，按需反色/二值化，
 * 失败时只回收自己创建的副本。逐行 getPixels/setPixels 属像素通道。
 */
export async function mangaOcrPreprocess(source: image.PixelMap, options: MangaOcrOptions): Promise<image.PixelMap> {
  throw new Error('TODO(依赖像素层): MangaOcrPreprocessor.mangaOcrPreprocess 需要 ① createScaledBitmap / copy、'
    + '② isMutable 等价物、③ 逐行 getPixels/setPixels；'
    + '纯算术已由 mangaOcrInputSize / mangaOcrLuma / mangaOcrBinarizedPixel / mangaOcrInvertedPixel / '
    + 'mangaOtsuThreshold 提供');
}

/**
 * 上游 mangaOcrPreprocess 内的局部 fun luma(pixel)：先把每个通道按 alpha 合到白底（+127 四舍五入），
 * 再按 299/587/114 求灰度（整数除法），最后按需反色。
 */
export function mangaOcrLuma(pixel: number, invert: boolean): number {
  const alpha = pixel >>> 24;
  const red = Math.floor((((pixel >>> 16) & 0xff) * alpha + 255 * (255 - alpha) + 127) / 255);
  const green = Math.floor((((pixel >>> 8) & 0xff) * alpha + 255 * (255 - alpha) + 127) / 255);
  const blue = Math.floor(((pixel & 0xff) * alpha + 255 * (255 - alpha) + 127) / 255);
  const gray = Math.floor((299 * red + 587 * green + 114 * blue) / 1000);
  return invert ? 255 - gray : gray;
}

/** 上游二值化分支：`if (luma(pixel) > threshold) -1 else 0xff000000`（严格大于，等号归黑）。 */
export function mangaOcrBinarizedPixel(pixel: number, threshold: number, invert: boolean): number {
  return mangaOcrLuma(pixel, invert) > threshold ? -1 : (0xff000000 | 0);
}

/** 上游非二值分支：`(pixel and 0xff000000) or ((pixel xor 0x00ffffff) and 0x00ffffff)` —— 保留 alpha、翻转 RGB。 */
export function mangaOcrInvertedPixel(pixel: number): number {
  return (pixel & 0xff000000) | ((pixel ^ 0x00ffffff) & 0x00ffffff);
}

/**
 * 上游 fun mangaOtsuThreshold(histogram)：类间方差最大化的 Otsu 阈值，初值 127。
 * 全图同色时循环在 foreground==0 处 break，阈值保持 127——纯白图二值化后仍是纯白，不制造黑字。
 */
export function mangaOtsuThreshold(histogram: number[]): number {
  if (!(histogram.length === 256)) {
    throw new Error('Invalid luminance histogram size');
  }
  let total = 0;
  let weighted = 0;
  for (let value = 0; value < histogram.length; value++) {
    if (!(histogram[value] >= 0)) {
      throw new Error('Invalid luminance histogram count');
    }
    total += histogram[value];
    weighted += value * histogram[value];
  }
  let background = 0;
  let backgroundSum = 0;
  let bestVariance = -1;
  let threshold = 127;
  for (let candidate = 0; candidate < histogram.length; candidate++) {
    background += histogram[candidate];
    backgroundSum += candidate * histogram[candidate];
    if (background === 0) {
      continue;
    }
    const foreground = total - background;
    if (foreground === 0) {
      break;
    }
    const delta = backgroundSum / background - (weighted - backgroundSum) / foreground;
    const variance = background * foreground * delta * delta;
    if (variance > bestVariance) {
      bestVariance = variance;
      threshold = candidate;
    }
  }
  return threshold;
}
