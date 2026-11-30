/**
 * MangaOcrPreprocessor —— 上游 data/repository/manga/translation/MangaOcrPreprocessor.kt（95 行）逐项复刻。
 * 判据：OCR 输入的工作副本（可选放大 / 反色 / 二值化）。**纯计算真实现 + 不变量 oracle；像素通道已接 MangaPixelBuffer**
 * （仅「需要滤波缩放」的那一支留 TODO，见下）。
 * 上游 SPDX 头（要保留）：Apache-2.0；处理顺序与 Otsu 参考 overlay-translator BitmapPreprocessor（Apache-2.0）。
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                             | 判类                                        | 本文件状态                     |
 *  | MangaOcrInputSize（data class）       | 值对象                                      | 真实现（class + clone）         |
 *  | mangaOcrInputSize(w, h, upscale2x)    | 纯计算（2x / 4096 边长 / 4M 像素三重上限）   | 真实现                         |
 *  | withMangaOcrInput(source, options, b) | 像素/协程（预处理副本 + 回收 + 取消面）      | 已接（透传/所有权/释放）       |
 *  | mangaOcrPreprocess(source, options)   | 像素（createScaledBitmap / getPixels / setPixels）| 已接（缩放分支留 TODO）        |
 *  | 局部 fun luma(pixel)                  | 纯计算（alpha 合成 + 299/587/114）           | 真实现，导出 mangaOcrLuma       |
 *  | 像素改写内联分支（binarize / invert）  | 纯计算（阈值比较 + 通道异或）                | 真实现，导出 mangaOcrBinarizedPixel / mangaOcrInvertedPixel |
 *  | mangaOtsuThreshold(histogram)          | 纯计算（类间方差最大，初始 127）             | 真实现                         |
 *
 * 接线状态（像素层 domain/reader/MangaPixelBuffer.ets 落地后，2026-11-30 接）：
 *  - withMangaOcrInput：**已接**。无预处理时直接透传 source（上游 `if (!options.hasPreprocessing) return block(source)`）；
 *    有预处理时先算工作副本，在 finally 里 await release()（上游 prepared.recycle()），source 永远归调用方。
 *  - mangaOcrPreprocess：**已接**「拷贝 -> 逐行读 -> 逐行算 -> 逐行写回」整条通道：
 *    Bitmap.copy(ARGB_8888, true) == mangaPixelBufferClone；
 *    getPixels(row, 0, width, 0, y, width, 1) / setPixels(...) == MangaPixelBuffer 的 8 参版本；
 *    返回值是**新建** PixelMap（mangaPixelBufferToPixelMap），不是 source 的别名。
 *  - **仍缺 ① 滤波缩放**：Bitmap.createScaledBitmap(src, w, h, true) 的等价物不在 MangaPixelBuffer 的窄接口里
 *    （PixelMap 的 scale/scaleSync 与 createImageSource 的 desiredSize 都是**平台滤波**，口径未与 Skia 对拍，
 *    按「不许造替身」留 TODO）。所以只有「工作副本尺寸 == 源尺寸」的分支可跑（例如只开 invert / binarize 的小图）；
 *    一旦三重上限要求缩放就抛 TODO，**不静默降采样**。
 *  - ② isMutable / recycle：PixelMap 没有 mutable 概念（MangaPixelBuffer 本身可变），
 *    recycle 对应 release()（见 withMangaOcrInput 的 finally）。
 *  - ④ withContext(Dispatchers.Default) 与 ensureActive()：Promise 没有派发与取消面，本端不模拟；
 *    「取消后工作图仍存活到消费者退出」这条语义改由 finally 里 release 的位置保证。
 *  - ⑤ 失败路径：本端 current 是 int 缓冲，mangaPixelBufferToPixelMap 之前没有任何平台句柄，
 *    故上游「on failure every allocated working bitmap is released」在本端天然成立（source 仍归调用方）。
 * 纯算术（尺寸上限、luma、二值/反色改写、Otsu 阈值）本来就是真实现，本次没有改动。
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
import {
  MangaPixelBuffer, mangaPixelBufferClone, mangaPixelBufferFromPixelMap, mangaPixelBufferGetPixels,
  mangaPixelBufferSetPixels, mangaPixelBufferToPixelMap
} from '../../../../domain/reader/MangaPixelBuffer';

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
  if (!options.hasPreprocessing) {
    return block(source);
  }
  const prepared: image.PixelMap = await mangaOcrPreprocess(source, options);
  try {
    return await block(prepared);
  } finally {
    // 上游 finally { prepared.recycle() }：消费者退出后（含抛错路径）才释放工作副本。
    await prepared.release();
  }
}

/**
 * 上游 suspend fun mangaOcrPreprocess(source, options)：按三重上限建工作副本，按需反色/二值化，
 * 失败时只回收自己创建的副本。逐行 getPixels/setPixels 属像素通道。
 * 现状：逐行读/算/写回已接（MangaPixelBuffer 的 8 参 getPixels/setPixels）；只有「尺寸需要缩放」那一支抛
 * TODO(滤波缩放)，因为 Bitmap.createScaledBitmap(..., true) 的滤波语义没有对拍过的等价物。
 */
export async function mangaOcrPreprocess(source: image.PixelMap, options: MangaOcrOptions): Promise<image.PixelMap> {
  const info: image.ImageInfo = source.getImageInfoSync();
  const size: MangaOcrInputSize = mangaOcrInputSize(info.size.width, info.size.height, options.upscale2x);
  if (size.width !== info.size.width || size.height !== info.size.height) {
    // 上游这一支是 Bitmap.createScaledBitmap(source, size.width, size.height, true)（滤波缩放）。
    throw new Error('TODO(滤波缩放): MangaOcrPreprocessor.mangaOcrPreprocess 需要 '
      + 'Bitmap.createScaledBitmap(src, w, h, true) 的等价物（源 ' + info.size.width + 'x' + info.size.height
      + ' -> 工作副本 ' + size.width + 'x' + size.height + '）；'
      + 'PixelMap.scale / createImageSource.desiredSize 的滤波口径未与 Skia 对拍，不在此处降级替代');
  }
  // 上游 source.copy(Bitmap.Config.ARGB_8888, true)：尺寸相同时的 ARGB_8888 深拷贝。
  const current: MangaPixelBuffer = mangaPixelBufferClone(await mangaPixelBufferFromPixelMap(source));
  // 上游 checkNotNull(current) 与 isMutable 分支：PixelMap 无 mutable 概念，缓冲恒可变，故无需第二份拷贝。
  if (!options.invert && !options.binarize) {
    return await mangaPixelBufferToPixelMap(current);
  }
  const row: number[] = new Array<number>(current.width).fill(0);
  const histogram: number[] = new Array<number>(256).fill(0);
  if (options.binarize) {
    for (let y = 0; y < current.height; y++) {
      // 上游 current.getPixels(row, 0, width, 0, y, width, 1)：逐行读，行距 = width。
      mangaPixelBufferGetPixels(current, row, 0, current.width, 0, y, current.width, 1);
      for (let x = 0; x < row.length; x++) {
        histogram[mangaOcrLuma(row[x], options.invert)]++;
      }
    }
  }
  const threshold: number = options.binarize ? mangaOtsuThreshold(histogram) : 0;
  for (let y = 0; y < current.height; y++) {
    mangaPixelBufferGetPixels(current, row, 0, current.width, 0, y, current.width, 1);
    for (let x = 0; x < row.length; x++) {
      const pixel: number = row[x];
      row[x] = options.binarize ? mangaOcrBinarizedPixel(pixel, threshold, options.invert)
        : mangaOcrInvertedPixel(pixel);
    }
    mangaPixelBufferSetPixels(current, row, 0, current.width, 0, y, current.width, 1);
  }
  return await mangaPixelBufferToPixelMap(current);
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
