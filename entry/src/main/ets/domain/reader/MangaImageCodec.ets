/**
 * MangaImageCodec —— 图像编解码能力层：补 MangaPixelBuffer / MangaTextCanvas 明确缺的四件事，
 * 输入输出**一律是 MangaPixelBuffer**（像素真身），不另造像素表示。
 *
 * ## 1. 为什么是这一层
 * 上游 Android 侧像素通道是 Bitmap + Canvas：
 *  - 编码：`bitmap.compress(JPEG, q, ByteArrayOutputStream)`（MangaCloudOcr.kt:68、MangaImageEditor.kt:34、
 *    MangaTranslationRepository.kt:1199、ui/widget/dialog/PhotoDialog.kt:87、utils/BitmapUtils.kt:237）；
 *  - Base64：`android.util.Base64.encodeToString(bytes, NO_WRAP)`（MangaCloudOcr.kt:72、MangaImageEditor.kt:41、
 *    MangaTranslationRepository.kt:1200、StringUtils.kt:347），解码默认 `Base64.DEFAULT`（EncoderUtils.kt:31/47）——
 *    DEFAULT 容忍换行、NO_WRAP 不产生换行，这是「分段」口径的来源；
 *  - 滤波缩放：`Canvas.drawBitmap(src, 0f, 0f, Paint{ isFilterBitmap = true })`（BitmapUtils.kt:299-304）、
 *    `Bitmap.createScaledBitmap(bitmap, w, h, true)`（MangaCloudOcr.kt:64）；
 *  - 尺寸探测：`BitmapFactory.Options{ inJustDecodeBounds = true }` 读 outWidth/outHeight（BitmapUtils.kt:47-50、
 *    ReaderTextBackgroundLoader.kt:48、ReaderBookmarkBadgeRenderer.kt:39-46）。
 * 本文件把这四条接到鸿蒙 ImageKit / util，并把「能脱离 ImageKit 的纯算」（Base64 分段、质量梯度选择、尺寸计算）
 * 单独提成可对拍的纯函数。
 *
 * 与既有落地层的分工：
 *  - domain/reader/MangaPixelBuffer.ets：ARGB int 块 ↔ image.PixelMap（fromPixelMap / toPixelMap / WriteToPixelMap）；
 *    本文件只调用它，不写像素；
 *  - domain/reader/MangaTextCanvas.ets：Canvas 绘制 → PixelMap（getPixelMap）；绘制完的图同样走本文件编码；
 *  - data/repository/manga/translation/MangaCloudOcr.ets:350-376 的 MangaCloudOcrPixelEncoder、
 *    data/repository/manga/translation/MangaImageEditor.ets:192-207 的 edit：**这两个 TODO 桩的解药就是本文件**，
 *    接上去即可（缩放 → 质量梯度 → 编码 → Base64）。
 *
 * ## 2. API 映射（签名全部来自本机 SDK 26.0.0 的 d.ts，行号为 /opt/deveco-sdk/openharmony-sdk/26.0.0/ets/api/）
 * | 上游 | 鸿蒙 | d.ts 出处 |
 * |---|---|---|
 * | `Bitmap.compress(format, quality, out)` | `ImagePacker.packToData(pixelMap, PackingOption)` | @ohos.multimedia.image.d.ts:12927（@since 13）；`packing(PixelMap, PackingOption)` 已废弃 :12897（@useinstead 指向 packToData :12895） |
 * | `new ByteArrayOutputStream` + compress | `image.createImagePacker()` + `packToData` 返回 ArrayBuffer | @ohos.multimedia.image.d.ts:4374（createImagePacker）、:12801（interface ImagePacker）、:13099（release） |
 * | `CompressFormat.JPEG/PNG` | `PackingOption.format`（MIME 串 image/jpeg / image/png / image/webp…） | @ohos.multimedia.image.d.ts:3013（interface PackingOption）、:3029（format，支持格式列表见注释） |
 * | `quality` | `PackingOption.quality`（[0,100]，仅 JPEG/HEIF 生效；webp/png 无损） | :3046（quality 及注释） |
 * | `Base64.encodeToString(bytes, NO_WRAP)` | `util.Base64Helper.encodeToStringSync(bytes)`（默认 Type.BASIC=不换行） | @ohos.util.d.ts:1739（class Base64Helper）、:1790（encodeToStringSync）、:1679/:1689（enum Type.BASIC） |
 * | `Base64.decode(str, DEFAULT)` | `util.Base64Helper.decodeSync(text)`（先按 DEFAULT 口径剥 CR/LF） | @ohos.util.d.ts:1806（decodeSync）、:1689（Type.BASIC） |
 * | `Canvas.drawBitmap(paint{isFilterBitmap=true})` / `createScaledBitmap(...,true)` | `PixelMap.scale(sx, sy, AntiAliasingLevel)` | @ohos.multimedia.image.d.ts:5217/:5233（scale）、:5269（带 level 的 scale）、:2495（enum AntiAliasingLevel，成员 :2503/:2511/:2519/:2527） |
 * | `BitmapFactory.Options{inJustDecodeBounds}` 读宽高 | `ImageSource.getImageInfo()` → `ImageInfo.size` | :11719（interface ImageSource）、:11763（getImageInfo(index?)）、:2801（interface ImageInfo）、:2811（size）、:2868（mimeType=格式） |
 * | `BitmapFactory.decodeByteArray` | `image.createImageSource(buf).createPixelMap(DecodingOptions)` | :4258（createImageSource(buf)）、:11811（createPixelMap(options?)）、:3239（interface DecodingOptions）、:3296（desiredSize）、:3322（desiredPixelFormat） |
 * | `Bitmap.recycle()` | `PixelMap.release()` / `ImageSource.release()` | :5868（PixelMap.release 返回 Promise）、:13300（ImageSource.release） |
 *
 * ## 3. 纯算（可脱离 ImageKit 对拍）
 *  - `mangaImageClampQuality`：质量夹取（[0,100] 整数）；
 *  - `mangaImageSelectQualityIndex`：质量梯度选择（上游 MangaCloudOcr.kt:67-71 的「取第一个 <= 预算的档，全超则失败」）；
 *  - `mangaBase64ChunkRanges` / `mangaBase64Wrap` / `mangaBase64Unwrap`：Base64 分段与换行口径；
 *  - `mangaImageScaleFactor(s)` / `mangaImageFitScaleFactor` / `mangaImageScaledDimension` / `mangaImageSampleSize`：
 *    缩放比与尺寸计算（PixelMap.scale 吃的是**缩放因子**，不是目标尺寸；Canvas.drawBitmap 吃 dstRect）。
 *
 * ## 4. 未验证（ImageKit 调用；部分项已设备验证，见 `docs/facts/device-verified.md`；Node 里没有 ImageKit）
 *  - `mangaImageEncode` / `mangaImageEncodePng` / `mangaImageEncodeJpeg` / `mangaImageEncodeBase64` /
 *    `mangaImageEncodeWithinBudget`：**已设备验证（见 facts/device-verified.md，E 段）**——`packToData` 的 JPEG
 *    质量单调（jpeg92=2670 > jpeg80=1824 > jpeg65=1386 字节）、PNG 编码→解码 `diff=0/16384`（**仅 alpha=255
 *    全不透明像素**）。仍未验证：编码字节是否与 Skia 逐字节一致；**含半透明像素的 PNG 无损未验证**；
 *    质量参数语义仍按 d.ts 注释（仅 JPEG/HEIF 生效、webp/png 无损）落地。
 *  - `mangaImageDecode` / `mangaImageDecodeFromUri`：desiredPixelFormat=RGBA_8888 能否保证返回 RGBA_8888
 *    （MangaPixelBuffer 只收 RGBA_8888/BGRA_8888），**未验证**；desiredSize 的取整口径未验证。
 *    **BGRA 语义仍未验证**：C 段只做了写读对称往返，语义字节序未单独证明。
 *    已设备验证的部分（D 段）：平台接受 ARGB_8888（pixelFormat 未被改写），rgba-red 读回 `ffff0000`（A 在首），
 *    能力层拒绝 ARGB 的理由成立，与 RGBA 内存序 R,G,B,A（C 段）不矛盾。
 *  - `mangaImageInfoFromBytes` / `mangaImageInfoFromUri`：mimeType 是否就是「格式」、EXIF 方向是否影响 size，**未验证**。
 *  - `mangaImageScale` / `mangaImageScaleToSize` / `mangaImageScaleWithLevel`：PixelMap.scale 是**原地**缩放
 *    （d.ts:5219 "Scales this image"）；**档位开关已设备验证生效（见 facts/device-verified.md，F 段）**：
 *    LOW≠NONE（3060 字节差）、LOW≠HIGH（3060），但本机 **LOW 与 MEDIUM 输出逐字节相同（diff=0）**、**LOW 不是最近邻**——
 *    **LOW/MEDIUM 塌档仍未验证/属平台异常**，未与参照实现同参对照；滤波档位与上游 `isFilterBitmap=true` 的
 *    等价关系**仍未验证**；`mangaImageAntiAliasingLevel(true)` 取 LOW 仍是推断。
 *  - util.Base64Helper：签名与类型来自 d.ts（:1739/:1790/:1806/-:1679），运行时输出未在本机验证；
 *    编码用 BASIC（=NO_WRAP，不产生换行），解码先按 Android DEFAULT 口径剥 \r\n 再 BASIC 解码。
 *
 * ## 5. 所有权与生命周期
 *  - 所有 PixelMap / ImagePacker / ImageSource 都是本函数内新建，函数返回前 release；传入的 MangaPixelBuffer 不被改写；
 *  - 返回的 ArrayBuffer / string / MangaPixelBuffer 都归调用方；
 *  - 上游 `finally` 里 recycle 工作副本、source 归调用方的约定与此一致（MangaCloudOcr.kt:92）。
 *
 * ## 6. 用法
 * ```ts
 * // 1) MangaTextCanvas 画完 → JPEG 编码 → Base64（对应 MangaImageEditor 的 PNG 分支换成 PNG 即可）
 * const canvas: MangaTextCanvas = MangaTextCanvas.create(1024, 1024, null);
 * ...draw...
 * const png: ArrayBuffer = await mangaImageEncodePng(await mangaPixelBufferFromPixelMap(canvas.getPixelMap()));
 * const base64: string = mangaBase64Encode(new Uint8Array(png));
 * // 2) OCR：三重上限缩放 → 三档质量 → 3MB 预算内取第一个（对应 MangaCloudOcr.detect）
 * const scaled: MangaPixelBuffer = await mangaImageScaleToSize(buffer, targetW, targetH, true);
 * const encoded: MangaEncodedImage = await mangaImageEncodeWithinBudget(
 *   scaled, MANGA_CLOUD_OCR_JPEG_QUALITIES, MANGA_CLOUD_OCR_MAX_IMAGE_BYTES);
 * // 3) 尺寸探测（对应 BitmapFactory inJustDecodeBounds）
 * const info: MangaImageInfo = await mangaImageInfoFromBytes(bytes);
 * ```
 */
import { image } from '@kit.ImageKit';
import { util } from '@kit.ArkTS';
import {
  MangaPixelBuffer,
  mangaPixelBufferFromPixelMap,
  mangaPixelBufferToPixelMap
} from './MangaPixelBuffer';
import { MangaImageSize } from './MangaRegionDecoder';

/** 上游 CompressFormat.JPEG 的 MIME 口径（PackingOption.format，image.d.ts:3029）。 */
export const MANGA_IMAGE_MIME_JPEG: string = 'image/jpeg';
/** 上游 CompressFormat.PNG 的 MIME 口径。 */
export const MANGA_IMAGE_MIME_PNG: string = 'image/png';
/** webp：d.ts:3017-3019 列出的可编码格式之一（无损，quality 不生效）。 */
export const MANGA_IMAGE_MIME_WEBP: string = 'image/webp';

/** PackingOption.quality 下界（image.d.ts:3031-3033 [0,100]）。 */
export const MANGA_IMAGE_MIN_QUALITY: number = 0;
/** PackingOption.quality 上界。 */
export const MANGA_IMAGE_MAX_QUALITY: number = 100;
/** 上游 MangaCloudOcr.kt:67 的首档质量（92）。 */
export const MANGA_IMAGE_DEFAULT_JPEG_QUALITY: number = 92;
/** d.ts:3031-3033 只对 JPEG/HEIF 生效；webp/png 无损，给 100 与上游 compress(PNG, 100) 同口径。 */
export const MANGA_IMAGE_LOSSLESS_QUALITY: number = 100;

/** image.d.ts:3017-3019 支持编码的 MIME 列表里，本层实际会用的三种。 */
export const MANGA_IMAGE_PACKING_FORMATS: string[] = [MANGA_IMAGE_MIME_JPEG, MANGA_IMAGE_MIME_PNG, MANGA_IMAGE_MIME_WEBP];

/** RFC 2045 MIME Base64 的行长（Android `Base64.DEFAULT` 编码时的换行长度）。 */
export const MANGA_BASE64_MIME_LINE_LENGTH: number = 76;

/** 一次编码尝试的产物：字节 + 等价 Base64 + 实际质量/格式。 */
export class MangaEncodedImage {
  readonly bytes: ArrayBuffer;
  readonly base64: string;
  /** 实际使用的质量；PNG/WEBP 无损时等于传入值（不参与编码，见 d.ts:3031-3033）。 */
  readonly quality: number;
  readonly format: string;

  constructor(bytes: ArrayBuffer, base64: string, quality: number, format: string) {
    this.bytes = bytes;
    this.base64 = base64;
    this.quality = quality;
    this.format = format;
  }

  get byteLength(): number {
    return this.bytes.byteLength;
  }
}

/** 读到的图像头信息（等价 BitmapFactory.Options.outWidth/outHeight + 格式）。 */
export class MangaImageInfo {
  readonly width: number;
  readonly height: number;
  /** ImageInfo.mimeType（image.d.ts:2868）；空串表示平台没给。 */
  readonly mimeType: string;
  /** image.PixelMapFormat 数值（解码格式，不是编码格式）。 */
  readonly pixelFormat: number;
  /** image.AlphaType 数值。 */
  readonly alphaType: number;

  constructor(width: number, height: number, mimeType: string, pixelFormat: number, alphaType: number) {
    this.width = width;
    this.height = height;
    this.mimeType = mimeType;
    this.pixelFormat = pixelFormat;
    this.alphaType = alphaType;
  }

  /** 便于日志：与 upstream 的「宽x高」口径一致。 */
  get size(): MangaImageSize {
    return new MangaImageSize(this.width, this.height);
  }
}

/** data URI 拆解结果（上游 AiImageRepository.kt:168 的 `data:image/...;base64,` 前缀判断）。 */
export class MangaImageDataUri {
  readonly mimeType: string;
  readonly base64: string;

  constructor(mimeType: string, base64: string) {
    this.mimeType = mimeType;
    this.base64 = base64;
  }
}

/** Base64 分段区间：编码时按 3 的倍数切，保证每段独立编码后可直接拼接。 */
export class MangaBase64Chunk {
  readonly offset: number;
  readonly length: number;

  constructor(offset: number, length: number) {
    this.offset = offset;
    this.length = length;
  }
}

// ---------------------------------------------------------------------------
// 纯算（可脱离 ImageKit 对拍）
// ---------------------------------------------------------------------------

/** 质量夹取：上游给的是字面量整数；异常输入按 [0,100] 夹取（NaN -> 0）。 */
export function mangaImageClampQuality(quality: number): number {
  if (Number.isNaN(quality)) {
    return MANGA_IMAGE_MIN_QUALITY;
  }
  const truncated: number = Math.trunc(quality);
  if (truncated < MANGA_IMAGE_MIN_QUALITY) {
    return MANGA_IMAGE_MIN_QUALITY;
  }
  if (truncated > MANGA_IMAGE_MAX_QUALITY) {
    return MANGA_IMAGE_MAX_QUALITY;
  }
  return truncated;
}

/**
 * 质量梯度选择：返回**第一个**编码后字节数 <= 预算的档位下标；全部超预算返回 -1。
 * 对齐上游 MangaCloudOcr.kt:67-71：`for (quality in listOf(92, 80, 65)) { bytes = compress(...); if (bytes.size <= 3MB) break }`
 * 之后 `require(bytes.size <= 3MB)` 失败即抛错 —— 所以「全部超预算」= 上游失败分支，-1 由调用方转成 throw。
 */
export function mangaImageSelectQualityIndex(encodedSizes: number[], budgetBytes: number): number {
  if (Number.isNaN(budgetBytes) || budgetBytes <= 0) {
    throw new Error('mangaImageSelectQualityIndex 预算非法: ' + budgetBytes + '（必须 > 0）');
  }
  for (let i = 0; i < encodedSizes.length; i++) {
    const size: number = encodedSizes[i];
    if (size >= 0 && size <= budgetBytes) {
      return i;
    }
  }
  return -1;
}

/**
 * Base64 分段区间：步长向上对齐到 3 的倍数（一个 Base64 三元组 = 4 字符），
 * 这样除最后一段外每段都能独立编码且拼接后与原串逐字符一致（最后一段允许 1~2 字节余数，自带 '=' 补齐）。
 */
export function mangaBase64ChunkRanges(totalBytes: number, chunkBytes: number): MangaBase64Chunk[] {
  if (Number.isNaN(totalBytes) || totalBytes < 0 || Math.floor(totalBytes) !== totalBytes) {
    throw new Error('mangaBase64ChunkRanges 字节数非法: ' + totalBytes);
  }
  if (Number.isNaN(chunkBytes) || chunkBytes < 3) {
    throw new Error('mangaBase64ChunkRanges 分段大小非法: ' + chunkBytes + '（至少 3 字节）');
  }
  if (totalBytes === 0) {
    return [];
  }
  const aligned: number = Math.floor(chunkBytes / 3) * 3;
  const ranges: MangaBase64Chunk[] = [];
  let offset: number = 0;
  while (offset < totalBytes) {
    const remaining: number = totalBytes - offset;
    const length: number = remaining < aligned ? remaining : aligned;
    ranges.push(new MangaBase64Chunk(offset, length));
    offset += length;
  }
  return ranges;
}

/** 去掉 Base64 里的 CR/LF（Android `Base64.DEFAULT` 解码容忍换行；编码端 NO_WRAP 不产生换行）。 */
export function mangaBase64Unwrap(text: string): string {
  let out: string = '';
  for (let i = 0; i < text.length; i++) {
    const code: number = text.charCodeAt(i);
    if (code === 0x0d || code === 0x0a) {
      continue;
    }
    out += text.charAt(i);
  }
  return out;
}

/**
 * 按 MIME 口径折行（Android `Base64.DEFAULT` 编码会产生 76 字符换行，`NO_WRAP` 不会）。
 * 先剥掉已有 CR/LF，再以 '\n' 每 lineLength 字符插入换行；末行不补换行。
 */
export function mangaBase64Wrap(text: string, lineLength: number = MANGA_BASE64_MIME_LINE_LENGTH): string {
  if (Number.isNaN(lineLength) || lineLength <= 0 || Math.floor(lineLength) !== lineLength) {
    throw new Error('mangaBase64Wrap 行长非法: ' + lineLength);
  }
  const flat: string = mangaBase64Unwrap(text);
  if (flat.length <= lineLength) {
    return flat;
  }
  let out: string = '';
  for (let at = 0; at < flat.length; at += lineLength) {
    if (at > 0) {
      out += '\n';
    }
    const end: number = at + lineLength < flat.length ? at + lineLength : flat.length;
    out += flat.substring(at, end);
  }
  return out;
}

/** 缩放因子 = 目标尺寸 / 源尺寸（PixelMap.scale 吃因子，不吃目标尺寸：d.ts:5224-5225）。 */
export function mangaImageScaleFactor(sourceSize: number, targetSize: number): number {
  if (!(sourceSize > 0) || Number.isNaN(sourceSize)) {
    throw new Error('mangaImageScaleFactor 源尺寸非法: ' + sourceSize);
  }
  if (!(targetSize > 0) || Number.isNaN(targetSize)) {
    throw new Error('mangaImageScaleFactor 目标尺寸非法: ' + targetSize);
  }
  return targetSize / sourceSize;
}

/** 宽高各一个因子：返回 [scaleX, scaleY]（ArkTS 无 Pair，用定长数组）。 */
export function mangaImageScaleFactors(sourceWidth: number, sourceHeight: number,
  targetWidth: number, targetHeight: number): number[] {
  return [
    mangaImageScaleFactor(sourceWidth, targetWidth),
    mangaImageScaleFactor(sourceHeight, targetHeight)
  ];
}

/**
 * 等比缩放到盒子内（等价 `createScaledBitmap` 前的比例计算）。
 * allowUpscale=false 时因子封顶 1（不放大），与上游「只缩不放」的用法一致。
 */
export function mangaImageFitScaleFactor(width: number, height: number, maxWidth: number,
  maxHeight: number, allowUpscale: boolean = false): number {
  if (!(width > 0) || !(height > 0) || Number.isNaN(width) || Number.isNaN(height)) {
    throw new Error('mangaImageFitScaleFactor 源尺寸非法: ' + width + 'x' + height);
  }
  if (!(maxWidth > 0) || !(maxHeight > 0) || Number.isNaN(maxWidth) || Number.isNaN(maxHeight)) {
    throw new Error('mangaImageFitScaleFactor 盒子上限非法: ' + maxWidth + 'x' + maxHeight);
  }
  const fit: number = Math.min(maxWidth / width, maxHeight / height);
  if (!allowUpscale && fit > 1) {
    return 1;
  }
  return fit;
}

/**
 * 缩放后的边长：`floor(size * factor + 0.5)` 且至少 1。
 * 与上游 MangaCloudOcr.kt:64 / MangaCloudOcr.ets:187-189（mangaCloudOcrScaledDimension）同口径；
 * **未验证**：PixelMap.scale 实际取整由平台决定，本函数只给「期望值」。
 */
export function mangaImageScaledDimension(size: number, factor: number): number {
  if (!(size > 0) || Number.isNaN(size)) {
    throw new Error('mangaImageScaledDimension 尺寸非法: ' + size);
  }
  if (!(factor > 0) || Number.isNaN(factor)) {
    throw new Error('mangaImageScaledDimension 因子非法: ' + factor);
  }
  const scaled: number = Math.floor(size * factor + 0.5);
  return scaled < 1 ? 1 : scaled;
}

/**
 * 上游 utils/BitmapUtils.kt:65-80 的 calculateInSampleSize 逐字复刻：
 * `wRatio = outW / targetW`（整数除法截断）、`hRatio = outH / targetH`，两者都 >1 取 max，否则取较大的那个，否则 1。
 * Kotlin 里 width/height 可空，这里用 null 表示「没给」。
 */
export function mangaImageSampleSize(outWidth: number, outHeight: number,
  targetWidth: number | null, targetHeight: number | null): number {
  if (!(outWidth > 0) || !(outHeight > 0) || Number.isNaN(outWidth) || Number.isNaN(outHeight)) {
    throw new Error('mangaImageSampleSize 原图尺寸非法: ' + outWidth + 'x' + outHeight);
  }
  if (targetWidth !== null && !(targetWidth > 0)) {
    throw new Error('mangaImageSampleSize 目标宽非法: ' + targetWidth);
  }
  if (targetHeight !== null && !(targetHeight > 0)) {
    throw new Error('mangaImageSampleSize 目标高非法: ' + targetHeight);
  }
  const wRatio: number = targetWidth === null ? -1 : Math.floor(outWidth / targetWidth);
  const hRatio: number = targetHeight === null ? -1 : Math.floor(outHeight / targetHeight);
  if (wRatio > 1 && hRatio > 1) {
    return Math.max(wRatio, hRatio);
  }
  if (wRatio > 1) {
    return wRatio;
  }
  if (hRatio > 1) {
    return hRatio;
  }
  return 1;
}

/** 该 MIME 是否在本层允许编码的清单里（image.d.ts:3017-3019）。 */
export function mangaImageIsSupportedPackingFormat(format: string): boolean {
  return MANGA_IMAGE_PACKING_FORMATS.indexOf(format) >= 0;
}

/** quality 是否对该格式生效（d.ts:3031-3033：只有 JPEG 与 HEIF 生效，webp/png 无损）。 */
export function mangaImageFormatSupportsQuality(format: string): boolean {
  return format === MANGA_IMAGE_MIME_JPEG || format === 'image/heic' || format === 'image/heif';
}

/**
 * 滤波开关 → AntiAliasingLevel（image.d.ts:2495-2527）。
 * 上游 `isFilterBitmap = true` 是双线性采样；鸿蒙的 NONE=最近邻、LOW..HIGH=逐级更好的抗锯齿。
 * 这里把 true 映射到 LOW（最接近双线性的推断值），**未验证**；需要实测时用 mangaImageScaleWithLevel 显式传档。
 */
export function mangaImageAntiAliasingLevel(filter: boolean): image.AntiAliasingLevel {
  return filter ? image.AntiAliasingLevel.LOW : image.AntiAliasingLevel.NONE;
}

/** 等价 Android `Base64.encodeToString(bytes, NO_WRAP)`（默认 Type.BASIC 不折行，@ohos.util.d.ts:1689/1790）。 */
export function mangaBase64Encode(bytes: Uint8Array): string {
  const helper: util.Base64Helper = new util.Base64Helper();
  return helper.encodeToStringSync(bytes);
}

/**
 * 分段编码再拼接：用于超大字节块（3MB 级 JPEG）避免一次性构造超长串。
 * 分段边界来自 mangaBase64ChunkRanges（3 的倍数），拼接结果与整体编码逐字符一致（纯算已对拍）。
 */
export function mangaBase64EncodeChunked(bytes: Uint8Array, chunkBytes: number): string {
  const ranges: MangaBase64Chunk[] = mangaBase64ChunkRanges(bytes.length, chunkBytes);
  const helper: util.Base64Helper = new util.Base64Helper();
  let out: string = '';
  for (let i = 0; i < ranges.length; i++) {
    const chunk: MangaBase64Chunk = ranges[i];
    out += helper.encodeToStringSync(bytes.slice(chunk.offset, chunk.offset + chunk.length));
  }
  return out;
}

/**
 * 等价 `Base64.decode(str, DEFAULT)`：先按 DEFAULT 口径剥 CR/LF，再用 BASIC 解码（@ohos.util.d.ts:1689/1806）。
 */
export function mangaBase64Decode(text: string): Uint8Array {
  const helper: util.Base64Helper = new util.Base64Helper();
  return helper.decodeSync(mangaBase64Unwrap(text));
}

/** 组 data URI（上游 AiImageRepository 里 `data:<mime>;base64,<data>` 的写侧）。 */
export function mangaImageDataUri(mimeType: string, base64: string): string {
  if (mimeType.length === 0) {
    throw new Error('mangaImageDataUri mimeType 不能为空');
  }
  return 'data:' + mimeType + ';base64,' + base64;
}

/** 拆 data URI（上游 AiImageRepository.kt:168 `image.substringAfter(";base64,")` 的读侧）；不是 data URI 返回 null。 */
export function mangaImageDataUriParse(uri: string): MangaImageDataUri | null {
  const marker: string = ';base64,';
  const at: number = uri.indexOf(marker);
  if (at < 0 || !uri.startsWith('data:')) {
    return null;
  }
  const mimeType: string = uri.substring('data:'.length, at);
  if (mimeType.length === 0) {
    return null;
  }
  const base64: string = uri.substring(at + marker.length);
  return new MangaImageDataUri(mimeType, base64);
}

// ---------------------------------------------------------------------------
// ImageKit 通道（全部「未验证」：本机无设备，Node 无 ImageKit）
// ---------------------------------------------------------------------------

/**
 * 编码：MangaPixelBuffer -> ArrayBuffer（等价 `bitmap.compress(format, quality, out)`）。
 * 先用 mangaPixelBufferToPixelMap 建 RGBA_8888/非预乘的可释放 PixelMap，再 packToData，
 * 结束后 release PixelMap 与 ImagePacker（d.ts:12927 / :13099 / :5868）。
 */
export async function mangaImageEncode(buffer: MangaPixelBuffer, format: string,
  quality: number): Promise<ArrayBuffer> {
  if (!mangaImageIsSupportedPackingFormat(format)) {
    throw new Error('mangaImageEncode 不支持的编码格式: ' + format +
      '（支持 ' + MANGA_IMAGE_PACKING_FORMATS.join('/') + '，见 image.d.ts:3017-3019）');
  }
  const pixelMap: image.PixelMap = await mangaPixelBufferToPixelMap(buffer);
  const packer: image.ImagePacker = image.createImagePacker();
  try {
    const options: image.PackingOption = {
      format: format,
      quality: mangaImageClampQuality(quality)
    };
    return await packer.packToData(pixelMap, options);
  } finally {
    try {
      await pixelMap.release();
    } finally {
      await packer.release();
    }
  }
}

/** 等价 `compress(PNG, 100)`（上游 MangaImageEditor.kt:34、MangaTranslationRepository.kt:824/1199）。 */
export function mangaImageEncodePng(buffer: MangaPixelBuffer): Promise<ArrayBuffer> {
  return mangaImageEncode(buffer, MANGA_IMAGE_MIME_PNG, MANGA_IMAGE_LOSSLESS_QUALITY);
}

/** 等价 `compress(JPEG, quality)`（上游 MangaCloudOcr.kt:68、PhotoDialog.kt:87、MangaReaderActionRepository.kt:452/466）。 */
export function mangaImageEncodeJpeg(buffer: MangaPixelBuffer,
  quality: number = MANGA_IMAGE_DEFAULT_JPEG_QUALITY): Promise<ArrayBuffer> {
  return mangaImageEncode(buffer, MANGA_IMAGE_MIME_JPEG, quality);
}

/** 编码后直接给 NO_WRAP Base64（上游 compress + Base64.encodeToString 的两步合并）。 */
export async function mangaImageEncodeBase64(buffer: MangaPixelBuffer, format: string,
  quality: number): Promise<string> {
  const bytes: ArrayBuffer = await mangaImageEncode(buffer, format, quality);
  return mangaBase64Encode(new Uint8Array(bytes));
}

/**
 * 质量梯度 + 预算：按顺序编码，取第一个 <= budgetBytes 的档；全部超预算就抛错（上游 require 失败分支）。
 * 一次成功即停，返回字节 + Base64 + 实际质量（MangaCloudOcr.kt:66-72 的等价物）。
 */
export async function mangaImageEncodeWithinBudget(buffer: MangaPixelBuffer, qualities: number[],
  budgetBytes: number, format: string = MANGA_IMAGE_MIME_JPEG): Promise<MangaEncodedImage> {
  if (qualities.length === 0) {
    throw new Error('mangaImageEncodeWithinBudget qualities 不能为空');
  }
  if (!(budgetBytes > 0) || Number.isNaN(budgetBytes)) {
    throw new Error('mangaImageEncodeWithinBudget 预算非法: ' + budgetBytes);
  }
  const sizes: number[] = new Array<number>(qualities.length).fill(0);
  let encoded: ArrayBuffer | null = null;
  let chosenIndex: number = -1;
  for (let i = 0; i < qualities.length; i++) {
    const bytes: ArrayBuffer = await mangaImageEncode(buffer, format, qualities[i]);
    sizes[i] = bytes.byteLength;
    if (bytes.byteLength <= budgetBytes) {
      encoded = bytes;
      chosenIndex = i;
      break;
    }
  }
  if (chosenIndex < 0 || encoded === null) {
    throw new Error('mangaImageEncodeWithinBudget 编码超过预算: format=' + format +
      '，预算=' + budgetBytes + ' 字节，各档大小=[' + sizes.join(', ') + ']' +
      '（上游 MangaCloudOcr.kt:69-71 同情形 require 失败）');
  }
  const base64: string = mangaBase64Encode(new Uint8Array(encoded));
  return new MangaEncodedImage(encoded, base64, mangaImageClampQuality(qualities[chosenIndex]), format);
}

/** 从 ImageSource 解码到 MangaPixelBuffer；内部复用，释放由调用方负责的 source 也在内部处理。 */
async function mangaImageDecodeSource(source: image.ImageSource, desiredWidth: number | null,
  desiredHeight: number | null): Promise<MangaPixelBuffer> {
  try {
    const options: image.DecodingOptions = {
      desiredPixelFormat: image.PixelMapFormat.RGBA_8888
    };
    if (desiredWidth !== null && desiredHeight !== null) {
      if (!(desiredWidth > 0) || !(desiredHeight > 0)) {
        throw new Error('mangaImageDecode 目标尺寸非法: ' + desiredWidth + 'x' + desiredHeight);
      }
      const size: image.Size = { width: desiredWidth, height: desiredHeight };
      options.desiredSize = size;
    } else if (desiredWidth !== null || desiredHeight !== null) {
      throw new Error('mangaImageDecode 目标尺寸必须同时给出宽和高，不允许只给一边');
    }
    const pixelMap: image.PixelMap = await source.createPixelMap(options);
    try {
      return await mangaPixelBufferFromPixelMap(pixelMap);
    } finally {
      await pixelMap.release();
    }
  } finally {
    await source.release();
  }
}

/**
 * 解码字节流（等价 `BitmapFactory.decodeByteArray`）：createImageSource(buf) -> createPixelMap -> fromPixelMap。
 * desiredWidth/desiredHeight 都非空时才设 desiredSize（对应 inSampleSize 的替代，但**取整口径未验证**）。
 */
export async function mangaImageDecode(bytes: ArrayBuffer, desiredWidth: number | null = null,
  desiredHeight: number | null = null): Promise<MangaPixelBuffer> {
  const source: image.ImageSource = image.createImageSource(bytes);
  return await mangaImageDecodeSource(source, desiredWidth, desiredHeight);
}

/** 从 URI 解码（uri 需带 scheme，如 `file:///data/.../a.jpg`；d.ts:4182 createImageSource(uri)）。 */
export async function mangaImageDecodeFromUri(uri: string, desiredWidth: number | null = null,
  desiredHeight: number | null = null): Promise<MangaPixelBuffer> {
  const source: image.ImageSource = image.createImageSource(uri);
  return await mangaImageDecodeSource(source, desiredWidth, desiredHeight);
}

/** 从 ImageSource 读 ImageInfo；释放由本函数负责。 */
async function mangaImageInfoOfSource(source: image.ImageSource): Promise<MangaImageInfo> {
  try {
    const info: image.ImageInfo = await source.getImageInfo();
    return new MangaImageInfo(info.size.width, info.size.height, info.mimeType,
      info.pixelFormat, info.alphaType);
  } finally {
    await source.release();
  }
}

/** 等价 `BitmapFactory.Options{inJustDecodeBounds=true}` 的宽高/格式探测（不分配像素）。 */
export async function mangaImageInfoFromBytes(bytes: ArrayBuffer): Promise<MangaImageInfo> {
  const source: image.ImageSource = image.createImageSource(bytes);
  return await mangaImageInfoOfSource(source);
}

/** 从 URI（file://…）读宽高/格式；不分配像素。 */
export async function mangaImageInfoFromUri(uri: string): Promise<MangaImageInfo> {
  const source: image.ImageSource = image.createImageSource(uri);
  return await mangaImageInfoOfSource(source);
}

/**
 * 按显式 AntiAliasingLevel 缩放（PixelMap.scale 是**原地**缩放，d.ts:5219，故先由 buffer 新建 PixelMap，
 * 缩放后读回成新 buffer；入参 buffer 不变）。
 */
export async function mangaImageScaleWithLevel(buffer: MangaPixelBuffer, scaleX: number, scaleY: number,
  level: image.AntiAliasingLevel): Promise<MangaPixelBuffer> {
  if (!(scaleX > 0) || !(scaleY > 0) || Number.isNaN(scaleX) || Number.isNaN(scaleY)) {
    throw new Error('mangaImageScaleWithLevel 缩放因子非法: ' + scaleX + ', ' + scaleY);
  }
  const pixelMap: image.PixelMap = await mangaPixelBufferToPixelMap(buffer);
  try {
    await pixelMap.scale(scaleX, scaleY, level);
    return await mangaPixelBufferFromPixelMap(pixelMap);
  } finally {
    await pixelMap.release();
  }
}

/**
 * 滤波缩放（等价 `Canvas.drawBitmap(..., Paint{isFilterBitmap=filter})` / `createScaledBitmap(..., filter)`）。
 * filter=true 映射 AntiAliasingLevel.LOW，见 mangaImageAntiAliasingLevel 的说明（**未验证**）。
 */
export function mangaImageScale(buffer: MangaPixelBuffer, scaleX: number, scaleY: number,
  filter: boolean = true): Promise<MangaPixelBuffer> {
  return mangaImageScaleWithLevel(buffer, scaleX, scaleY, mangaImageAntiAliasingLevel(filter));
}

/** 缩放到指定像素尺寸：因子由 mangaImageScaleFactors 算（纯算），实际落图仍走 scale（**未验证**）。 */
export function mangaImageScaleToSize(buffer: MangaPixelBuffer, targetWidth: number, targetHeight: number,
  filter: boolean = true): Promise<MangaPixelBuffer> {
  const factors: number[] = mangaImageScaleFactors(buffer.width, buffer.height, targetWidth, targetHeight);
  return mangaImageScale(buffer, factors[0], factors[1], filter);
}

/** 缩放到盒子内（只缩不放），等价 `createScaledBitmap` 的调用点。 */
export async function mangaImageScaleToFit(buffer: MangaPixelBuffer, maxWidth: number, maxHeight: number,
  filter: boolean = true): Promise<MangaPixelBuffer> {
  const factor: number = mangaImageFitScaleFactor(buffer.width, buffer.height, maxWidth, maxHeight);
  const targetWidth: number = mangaImageScaledDimension(buffer.width, factor);
  const targetHeight: number = mangaImageScaledDimension(buffer.height, factor);
  return await mangaImageScaleToSize(buffer, targetWidth, targetHeight, filter);
}
