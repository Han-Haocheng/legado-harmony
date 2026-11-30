/**
 * MangaImageEditor —— 上游 data/repository/manga/translation/MangaImageEditor.kt（57 行）逐项复刻。
 * 判据：**纯计算真实现 + 不变量 oracle；像素/编解码通道已接 MangaImageCodec（贴图为本文件手写 blit）**。
 *
 * 上游意图（注释逐字保留语义）：Preserve reader geometry while the shared image gateway owns native
 * provider protocols. —— 用 1024x1024 正方形画布喂给图片服务（服务商只接受受支持的宽高比），
 * 回来后按原图尺寸裁回左上角，页面尺寸与阅读器几何**永不依赖模型输出尺寸**。
 *
 * 判类（docs/arkts-three-layer-spec.md §2）：
 *  | 上游成员                                               | 判类                     | 本文件状态                     |
 *  | side = max(input.width, input.height)                  | 纯算                     | 真实现 mangaImageEditorSide    |
 *  | scale = 1024f / side                                   | 纯算（Float32）          | 真实现 mangaImageEditorSquareScale |
 *  | 1024x1024 白底画布 + drawBitmap(滤波)                  | 像素（绘制）             | 真实现（mangaImageEditorBlit 手写贴图） |
 *  | square.compress(PNG, 100) + Base64                     | 像素（编码）             | 真实现（MangaImageCodec 编码 + Base64） |
 *  | AiImageModels.editProtocol(model.provider.protocol)     | 纯算                     | 复用既有（domain/model/AiImageModels.ets） |
 *  | endpoint = path.takeIf { ... }                          | 纯算                     | 真实现 mangaImageEditorEndpoint |
 *  | 提示词拼接                                              | 纯算（字符串）           | 真实现 mangaImageEditorPrompt  |
 *  | gateway.generate(AiImageRequest(...))                   | 网络                     | 已落地（data/repository/ai/AiImageRepository.ets） |
 *  | BitmapFactory inJustDecodeBounds 尺寸探测               | 像素（解码）             | 真实现（mangaImageInfoFromBytes） |
 *  | 输出尺寸 + 长宽比闸                                     | 纯算（Float32 比较）     | 真实现 mangaImageEditorAspectAccepted |
 *  | 结果图裁回原尺寸的源矩形                                | 纯算（Float32 + 截断）   | 真实现 mangaImageEditorSourceRect |
 *  | Canvas.drawBitmap(src, srcRect, dstRect, 滤波)          | 像素（绘制）             | 真实现（mangaImageEditorBlit 手写贴图） |
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. side 是 Int 比较（max），恒 >= 1；画布边长写死 1024，与 side 无关（放大和缩小都用同一个 1024 画布）。
 *  2. scale = 1024f / side 是 **Float32** 除法；Canvas.scale 吃的也是 Float。用 double 会在某些边长上
 *     差 float 末位，缩放后落点差 1 像素。
 *  3. 长宽比闸 abs(outWidth.toFloat() / outHeight - 1) < 0.02f 全程 **Float32**：
 *     1020/1000 在 float32 是 1.01999998092…，减 1 得 0.01999998092 < 0.02f(0.01999999955) → **通过**；
 *     用 double 算得 0.020000000000000018，与 0.02 比较是 **不通过**。必须用 Math.fround 建模，否则边界误杀。
 *  4. 尺寸闸是闭区间 1..4096（Kotlin 的 in 1..4096），4096 本身合法；写成 < 4096 会拒掉合法输出。
 *  5. 源矩形 (input.width.toFloat() / side * edited.width).toInt() 是 **Float32 运算后向零截断**
 *     （正数即 floor），最后 coerceAtLeast(1)；用 double 承接个别尺寸会差 1 像素。
 *  6. 端点回落只对 path == "/images/edits" 且协议不是 OPENAI_IMAGES 生效：老版本单书设置里存的是
 *     OpenAI 的默认路径，原生协议要用各自默认路径，所以要丢掉这个值。其它非空 path 一律原样透传。
 *  7. 提示词里的三个数字是 Int 原文（不带小数点、不带千分位），句子以空格分段拼接；少一个空格下游表现会变。
 *  8. path.isNotBlank() 走 Kotlin 口径（U+00A0 不算空白）——复用同目录 MangaCloudOcrConfigRepository
 *     的 mangaCloudOcrKotlinTrim（本仓唯一导出的 Kotlin trim 实现，见该文件头 TODO 的合并计划）。
 *  9. 上传的是 **PNG 无损 quality=100**（不走 JPEG）：上游依赖「形式不变」这一前提，改成 JPEG 会引入压缩伪影。
 * 10. 长宽比闸在**解码尺寸**上做（inJustDecodeBounds），失败文案是 "Image editor changed the canvas aspect ratio"；
 *     解码失败文案是 "Cannot decode edited image"，两者别合并。
 *
 * 形态差异：
 *  - suspend fun edit -> async + Promise<image.PixelMap>；android.graphics.Bitmap -> image.PixelMap。
 *  - 上游构造器默认值 AiImageRepository() 保留（本端已落地同名实现）；ArkTS 默认参数不能引用类型名以外的东西，
 *    这里用可选参数 + 构造体内解析表达同样语义。
 *  - Canvas / Paint / BitmapFactory -> MangaPixelBuffer 手写 blit + MangaImageCodec 编解码（详见接线状态）；
 *    具体调用点：drawing 无 drawBitmap（blit 手写）、ImagePacker.packToData（PNG）、ImageSource.getImageInfo（探测）、
 *    createImageSource().createPixelMap（解码），全部经能力层封装，见 edit 的注释。
 *
 * 接线状态（2026-11-30 接 domain/reader/MangaImageCodec + 本文件手写贴图）：
 *  - 全链已接：白底画布 -> 滤波缩放贴图 -> PNG(100) -> NO_WRAP Base64 -> 网关 -> 尺寸探测/长宽比闸 -> 解码 -> 回裁贴图。
 *  - **drawBitmap 没有等价组件**：MangaTextCanvas 的窄接口只有 fill / erase / clip / drawText（没有 drawImage /
 *    drawPixelMap），drawing.Canvas 的 drawImage 也没挂到任何已落地能力层。本文件是唯一需要「源矩形 + 缩放 + 滤波」
 *    贴图的调用点，故用 MangaPixelBuffer 手写 mangaImageEditorBlit，不伪称有 drawBitmap、也不去改别的文件的能力层。
 *  - 仍**未验证**：手写 blit 与 Skia 的逐像素等价（预乘 alpha 滤波、边界钳制）、PNG 编码字节、PixelMap.scale 的滤波档位
 *    （见 MangaImageCodec §4）。
 */
import { image } from '@kit.ImageKit';
import { AiImageInput, AiModelConfig, AiProtocol } from '../../../../domain/model/AiModels';
import { AiImageModels, AiImageRequest, AiImageResult } from '../../../../domain/model/AiImageModels';
import { AiImageGateway } from '../../../../domain/gateway/AiImageGateway';
import { AiImageRepository } from '../../ai/AiImageRepository';
import { mangaCloudOcrKotlinTrim } from './MangaCloudOcrConfigRepository';
import {
  MangaPixelBuffer,
  mangaColorAlpha,
  mangaColorArgb,
  mangaColorBlue,
  mangaColorGreen,
  mangaColorRed,
  mangaPixelBufferCreate,
  mangaPixelBufferFromPixelMap,
  mangaPixelBufferGetPixel,
  mangaPixelBufferSetPixel,
  mangaPixelBufferToPixelMap
} from '../../../../domain/reader/MangaPixelBuffer';
import {
  MangaImageInfo,
  mangaBase64Encode,
  mangaImageDecode,
  mangaImageEncodePng,
  mangaImageInfoFromBytes
} from '../../../../domain/reader/MangaImageCodec';

/** 上游画布边长（硬编码 1024，与输入尺寸无关）。 */
export const MANGA_IMAGE_EDITOR_CANVAS_SIDE: number = 1024;
/** 上游尺寸闸 1..4096 的上界。 */
export const MANGA_IMAGE_EDITOR_MAX_SIDE: number = 4096;
/** 上游长宽比容差 0.02f（Float32）。 */
const MANGA_IMAGE_EDITOR_ASPECT_TOLERANCE: number = Math.fround(0.02);
/** 上游 OpenAI 图片编辑的默认路径（老版本单书设置存的就是这个值）。 */
export const MANGA_IMAGE_EDITOR_OPENAI_EDITS_PATH: string = '/images/edits';
/** 上游错误文案（inline 字符串，无 R.string）。 */
export const MANGA_IMAGE_EDITOR_ASPECT_CHANGED: string = 'Image editor changed the canvas aspect ratio';
export const MANGA_IMAGE_EDITOR_DECODE_FAILED: string = 'Cannot decode edited image';
/** 上游 `AiImageInput("image/png", ...)` 的 MIME 字面量（PNG 无损上传，见静默差异 9）。 */
export const MANGA_IMAGE_EDITOR_PNG_MIME: string = 'image/png';

/** 矩形（对应 android.graphics.Rect 的四个边界，只用于贴图源/目标）。 */
export class MangaImageEditorRect {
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

  width(): number {
    return this.right - this.left;
  }

  height(): number {
    return this.bottom - this.top;
  }
}

/** 上游 kotlin.math.max(input.width, input.height)：正方形画布的边长基准。 */
export function mangaImageEditorSide(inputWidth: number, inputHeight: number): number {
  return inputWidth > inputHeight ? inputWidth : inputHeight;
}

/** 上游 scale = 1024f / side（Float32，见静默差异 2）。 */
export function mangaImageEditorSquareScale(side: number): number {
  return Math.fround(MANGA_IMAGE_EDITOR_CANVAS_SIDE / Math.fround(side));
}

/**
 * 上游 endpoint = path.takeIf { it.isNotBlank() && (it != "/images/edits" || protocol == OPENAI_IMAGES) }
 * protocol 是 AiImageModels.editProtocol(...) 的返回值（可能为 null，null 不等于 OPENAI_IMAGES）。
 */
export function mangaImageEditorEndpoint(path: string, protocol: string | null): string | null {
  if (mangaCloudOcrKotlinTrim(path).length === 0) {
    return null;
  }
  if (path !== MANGA_IMAGE_EDITOR_OPENAI_EDITS_PATH || protocol === AiProtocol.OPENAI_IMAGES) {
    return path;
  }
  return null;
}

/** 上游提示词逐字拼接（注意三段之间的空格与句点，见静默差异 7）。 */
export function mangaImageEditorPrompt(inputWidth: number, inputHeight: number, side: number,
  prompt: string): string {
  return 'Edit only the comic in the top-left ' + String(inputWidth) + ' by ' + String(inputHeight) +
    ' portion of an original ' + String(side) + ' by ' + String(side) +
    ' square canvas. Preserve the square framing and padding. ' + prompt;
}

/** 上游输出尺寸 + 长宽比闸（Float32，见静默差异 3/4）。 */
export function mangaImageEditorAspectAccepted(width: number, height: number): boolean {
  if (!(width >= 1 && width <= MANGA_IMAGE_EDITOR_MAX_SIDE)) {
    return false;
  }
  if (!(height >= 1 && height <= MANGA_IMAGE_EDITOR_MAX_SIDE)) {
    return false;
  }
  const ratio: number = Math.fround(Math.fround(width) / Math.fround(height));
  const delta: number = Math.fround(ratio - 1);
  return Math.abs(delta) < MANGA_IMAGE_EDITOR_ASPECT_TOLERANCE;
}

/**
 * 上游 Canvas(output).drawBitmap(edited, src, dst) 里的 **源矩形**：
 * right = (input.width.toFloat() / side * edited.width).toInt().coerceAtLeast(1)，bottom 同理（见静默差异 5）。
 * 目标矩形恒为 (0, 0, input.width, input.height)，由调用方补。
 */
export function mangaImageEditorSourceRect(inputWidth: number, inputHeight: number, side: number,
  editedWidth: number, editedHeight: number): MangaImageEditorRect {
  const scaleX: number = Math.fround(Math.fround(inputWidth) / Math.fround(side));
  const scaleY: number = Math.fround(Math.fround(inputHeight) / Math.fround(side));
  const right: number = Math.trunc(Math.fround(scaleX * Math.fround(editedWidth)));
  const bottom: number = Math.trunc(Math.fround(scaleY * Math.fround(editedHeight)));
  return new MangaImageEditorRect(0, 0, right < 1 ? 1 : right, bottom < 1 ? 1 : bottom);
}

/** 把采样下标夹进源矩形（Skia 在 srcRect 边界钳制，不越界取邻）。 */
function mangaImageEditorClampIndex(value: number, low: number, high: number): number {
  if (value < low) {
    return low;
  }
  if (value > high) {
    return high;
  }
  return value;
}

/** 最近邻采样（filter=false）：drawBitmap 不带 FILTER_BITMAP_FLAG 时的口径，取最近像素中心。 */
function mangaImageEditorSampleNearest(src: MangaPixelBuffer, rect: MangaImageEditorRect,
  u: number, v: number): number {
  const x: number = mangaImageEditorClampIndex(Math.floor(u + 0.5), rect.left, rect.right - 1);
  const y: number = mangaImageEditorClampIndex(Math.floor(v + 0.5), rect.top, rect.bottom - 1);
  return mangaPixelBufferGetPixel(src, x, y);
}

/**
 * 双线性采样（filter=true）：四个邻点在**预乘 alpha** 空间按权重求和（与 Skia 的滤波口径同向），
 * 再除回非预乘 ARGB；邻点下标钳在 srcRect 内。**未验证**：与 Skia 逐像素等价。
 */
function mangaImageEditorSampleBilinear(src: MangaPixelBuffer, rect: MangaImageEditorRect,
  u: number, v: number): number {
  const x0: number = Math.floor(u);
  const y0: number = Math.floor(v);
  const fx: number = u - x0;
  const fy: number = v - y0;
  const xa: number = mangaImageEditorClampIndex(x0, rect.left, rect.right - 1);
  const xb: number = mangaImageEditorClampIndex(x0 + 1, rect.left, rect.right - 1);
  const ya: number = mangaImageEditorClampIndex(y0, rect.top, rect.bottom - 1);
  const yb: number = mangaImageEditorClampIndex(y0 + 1, rect.top, rect.bottom - 1);
  const p00: number = mangaPixelBufferGetPixel(src, xa, ya);
  const p10: number = mangaPixelBufferGetPixel(src, xb, ya);
  const p01: number = mangaPixelBufferGetPixel(src, xa, yb);
  const p11: number = mangaPixelBufferGetPixel(src, xb, yb);
  const w00: number = (1 - fx) * (1 - fy);
  const w10: number = fx * (1 - fy);
  const w01: number = (1 - fx) * fy;
  const w11: number = fx * fy;
  const a00: number = mangaColorAlpha(p00) * w00;
  const a10: number = mangaColorAlpha(p10) * w10;
  const a01: number = mangaColorAlpha(p01) * w01;
  const a11: number = mangaColorAlpha(p11) * w11;
  const alpha: number = a00 + a10 + a01 + a11;
  if (alpha <= 0) {
    return 0;
  }
  const red: number = (mangaColorRed(p00) * a00 + mangaColorRed(p10) * a10
    + mangaColorRed(p01) * a01 + mangaColorRed(p11) * a11) / alpha;
  const green: number = (mangaColorGreen(p00) * a00 + mangaColorGreen(p10) * a10
    + mangaColorGreen(p01) * a01 + mangaColorGreen(p11) * a11) / alpha;
  const blue: number = (mangaColorBlue(p00) * a00 + mangaColorBlue(p10) * a10
    + mangaColorBlue(p01) * a01 + mangaColorBlue(p11) * a11) / alpha;
  return mangaColorArgb(Math.round(alpha), Math.round(red), Math.round(green), Math.round(blue));
}

/** Canvas SRC_OVER：把非预乘 ARGB 的 source 叠到非预乘 ARGB 的 dest 上（画布已铺白底也不影响语义）。 */
function mangaImageEditorSrcOver(source: number, dest: number): number {
  const sourceAlpha: number = mangaColorAlpha(source);
  if (sourceAlpha >= 255) {
    return source | 0;
  }
  if (sourceAlpha <= 0) {
    return dest | 0;
  }
  const sa: number = sourceAlpha / 255;
  const da: number = (mangaColorAlpha(dest) / 255) * (1 - sa);
  const outAlpha: number = sa + da;
  const red: number = (mangaColorRed(source) * sa + mangaColorRed(dest) * da) / outAlpha;
  const green: number = (mangaColorGreen(source) * sa + mangaColorGreen(dest) * da) / outAlpha;
  const blue: number = (mangaColorBlue(source) * sa + mangaColorBlue(dest) * da) / outAlpha;
  return mangaColorArgb(Math.round(outAlpha * 255), Math.round(red), Math.round(green), Math.round(blue));
}

/**
 * 上游 `Canvas.drawBitmap(src, srcRect, dstRect, Paint(FILTER_BITMAP_FLAG))` 的手写等价物。
 *
 * 为什么手写：MangaTextCanvas 的窄接口只有 fill / erase / clip / drawText / drawTextVertical，**没有 drawBitmap**
 * （grep 确认，见文件头接线状态）；drawing.Canvas 的 drawImage 也没挂到任何已落地能力层。而「源矩形 -> 目标矩形
 * + 滤波」贴图只有本文件需要，所以在调用点用 MangaPixelBuffer 实现，不改别的文件的能力层、也不伪称有 drawBitmap。
 *
 * 语义：目标矩形内每个像素按**像素中心**反算源坐标；filter=true 走双线性、false 走最近邻；
 * 采样结果用 SRC_OVER 叠到目标；目标矩形与画布求交，越界按 Canvas 裁剪丢弃。
 * **未验证**：与 Skia 逐像素等价 —— Skia 的滤波核与边界钳制更细，本实现只在「整像素对齐 + 不透明」
 * 这类情形上可期望逐像素一致，不能宣称普遍等价。
 */
export function mangaImageEditorBlit(src: MangaPixelBuffer, sourceRect: MangaImageEditorRect,
  dest: MangaPixelBuffer, destRect: MangaImageEditorRect, filter: boolean): void {
  if (sourceRect.width() <= 0 || sourceRect.height() <= 0 || destRect.width() <= 0 || destRect.height() <= 0) {
    return;
  }
  const left: number = Math.max(0, Math.ceil(destRect.left));
  const top: number = Math.max(0, Math.ceil(destRect.top));
  const right: number = Math.min(dest.width, Math.ceil(destRect.right));
  const bottom: number = Math.min(dest.height, Math.ceil(destRect.bottom));
  const stepX: number = sourceRect.width() / destRect.width();
  const stepY: number = sourceRect.height() / destRect.height();
  for (let y = top; y < bottom; y++) {
    const v: number = sourceRect.top + ((y + 0.5) - destRect.top) * stepY - 0.5;
    for (let x = left; x < right; x++) {
      const u: number = sourceRect.left + ((x + 0.5) - destRect.left) * stepX - 0.5;
      const sample: number = filter ? mangaImageEditorSampleBilinear(src, sourceRect, u, v)
        : mangaImageEditorSampleNearest(src, sourceRect, u, v);
      if (mangaColorAlpha(sample) <= 0) {
        continue;
      }
      mangaPixelBufferSetPixel(dest, x, y, mangaImageEditorSrcOver(sample, mangaPixelBufferGetPixel(dest, x, y)));
    }
  }
}
/** 上游 private data class 语义的请求快照：edit 拼 AiImageRequest 时用的四个字段。 */
export class MangaImageEditorRequestParts {
  readonly side: number;
  readonly prompt: string;
  readonly endpoint: string | null;
  readonly sourceRect: MangaImageEditorRect;

  constructor(side: number, prompt: string, endpoint: string | null, sourceRect: MangaImageEditorRect) {
    this.side = side;
    this.prompt = prompt;
    this.endpoint = endpoint;
    this.sourceRect = sourceRect;
  }
}

/**
 * 把 edit 里「与像素无关」的那一段提成纯函数：从输入尺寸、模型协议、路径与用户提示词
 * 算出 画布边长 / 提示词 / 端点 / 回裁源矩形。像素编解码落地后 edit 只需按这四个值行动。
 */
export function mangaImageEditorPlan(inputWidth: number, inputHeight: number, protocol: string | null,
  path: string, prompt: string, editedWidth: number, editedHeight: number): MangaImageEditorRequestParts {
  const side: number = mangaImageEditorSide(inputWidth, inputHeight);
  // editProtocol(protocol: string) 不吃 null（上游 protocol 是非空 String）；null 映射成空串，
  // 结果仍不等于 OPENAI_IMAGES，与 endpoint 的「null 不等于 OPENAI_IMAGES」口径一致。
  const protocolValue: string = protocol === null ? '' : protocol;
  return new MangaImageEditorRequestParts(side, mangaImageEditorPrompt(inputWidth, inputHeight, side, prompt),
    mangaImageEditorEndpoint(path, AiImageModels.editProtocol(protocolValue)),
    mangaImageEditorSourceRect(inputWidth, inputHeight, side, editedWidth, editedHeight));
}

/**
 * 上游 `BitmapFactory.Options().apply { inJustDecodeBounds = true }` 那一步：解码失败**不抛错**，
 * 只留 outWidth/outHeight = -1（随后被长宽比闸拒掉 -> ASPECT_CHANGED）。
 */
async function mangaImageEditorProbeSize(bytes: ArrayBuffer): Promise<number[]> {
  try {
    const info: MangaImageInfo = await mangaImageInfoFromBytes(bytes);
    return [info.width, info.height];
  } catch (error) {
    return [-1, -1];
  }
}

/** 上游 `BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: error("Cannot decode edited image")`。 */
async function mangaImageEditorDecodeOrFail(bytes: ArrayBuffer): Promise<MangaPixelBuffer> {
  try {
    return await mangaImageDecode(bytes);
  } catch (error) {
    throw new Error(MANGA_IMAGE_EDITOR_DECODE_FAILED);
  }
}

export class MangaImageEditor {
  private readonly gateway: AiImageGateway;

  constructor(gateway: AiImageGateway | null = null) {
    this.gateway = gateway === null ? new AiImageRepository() : gateway;
  }

  /**
   * 上游 suspend fun edit(input, model, path, prompt): Bitmap。
   *
   * 实现链逐段对应上游 MangaImageEditor.kt:26-54，顺序不改：
   *  ① side = max(w, h) / scale = 1024f/side —— mangaImageEditorSide / mangaImageEditorSquareScale（纯算，未重算）；
   *  ② 1024x1024 白底 + canvas.scale(scale) + drawBitmap(input, 0, 0, FILTER)
   *     -> 白底缓冲 + mangaImageEditorBlit 贴到 (0, 0, w*scale, h*scale)（目标矩形允许小数，贴图像素中心反算）；
   *  ③ square.compress(PNG, 100) -> mangaImageEncodePng；NO_WRAP Base64 -> mangaBase64Encode；
   *  ④ gateway.generate(AiImageRequest(model, prompt, AiImageInput('image/png', base64), endpoint))；
   *  ⑤ inJustDecodeBounds 尺寸 + 长宽比闸 -> mangaImageEditorProbeSize + mangaImageEditorAspectAccepted
   *     （探测失败等价于 outWidth/outHeight = -1，仍由闸拒掉 -> ASPECT_CHANGED，与上游一致）；
   *  ⑥ 解码 -> mangaImageEditorDecodeOrFail（失败文案 "Cannot decode edited image"，对应上游 `?: error(...)`）；
   *  ⑦ 回裁 -> 源矩形 mangaImageEditorSourceRect（纯算），目标恒为 (0,0,w,h)，同样走 mangaImageEditorBlit。
   *
   * 生命周期：input 归调用方（本方法不释放）；square / edited 是内存 MangaPixelBuffer，没有 PixelMap 句柄，
   * 因此无需 release（上游 finally 回收的 square/edited 在本端不存在句柄）；返回的 PixelMap 由
   * mangaPixelBufferToPixelMap 新建、归调用方。
   * 为什么不再用 mangaImageEditorPlan：它把「请求前」与「解码后」两段算术打包成一个纯函数，两段的入参不同时可得
   * （edited 宽高要等网关返回），故按顺序直接调用各段纯函数，算术一条不重算。
   */
  async edit(input: image.PixelMap, model: AiModelConfig, path: string,
    prompt: string): Promise<image.PixelMap> {
    const info: image.ImageInfo = input.getImageInfoSync();
    const inputWidth: number = info.size.width;
    const inputHeight: number = info.size.height;
    const side: number = mangaImageEditorSide(inputWidth, inputHeight);
    const scale: number = mangaImageEditorSquareScale(side);
    // ① 白底画布 + 滤波缩放贴图（上游 canvas.drawColor(WHITE); canvas.scale(scale); drawBitmap(input, 0, 0, FILTER)）
    const square: MangaPixelBuffer = mangaPixelBufferCreate(MANGA_IMAGE_EDITOR_CANVAS_SIDE,
      MANGA_IMAGE_EDITOR_CANVAS_SIDE, 0xffffffff);
    const source: MangaPixelBuffer = await mangaPixelBufferFromPixelMap(input);
    mangaImageEditorBlit(source, new MangaImageEditorRect(0, 0, inputWidth, inputHeight), square,
      new MangaImageEditorRect(0, 0, inputWidth * scale, inputHeight * scale), true);
    // ② PNG(100) + NO_WRAP Base64（上游 compress(PNG, 100) + Base64.encodeToString(NO_WRAP)）
    const png: ArrayBuffer = await mangaImageEncodePng(square);
    const pngBase64: string = mangaBase64Encode(new Uint8Array(png));
    // ③ 端点与提示词都在网关调用之前算好（上游同序）
    const endpoint: string | null = mangaImageEditorEndpoint(path,
      AiImageModels.editProtocol(model.provider.protocol));
    const request: AiImageRequest = new AiImageRequest(model,
      mangaImageEditorPrompt(inputWidth, inputHeight, side, prompt),
      new AiImageInput(MANGA_IMAGE_EDITOR_PNG_MIME, pngBase64), endpoint);
    const result: AiImageResult = await this.gateway.generate(request);
    const bytes: Uint8Array = result.bytes;
    const raw: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
    // ④ 尺寸探测 + 长宽比闸（上游 require(1..4096 && |w/h - 1| < 0.02f)）
    const probe: number[] = await mangaImageEditorProbeSize(raw);
    if (!mangaImageEditorAspectAccepted(probe[0], probe[1])) {
      throw new Error(MANGA_IMAGE_EDITOR_ASPECT_CHANGED);
    }
    // ⑤ 解码（上游 decodeByteArray 返回 null -> "Cannot decode edited image"）
    const edited: MangaPixelBuffer = await mangaImageEditorDecodeOrFail(raw);
    // ⑥ 回裁到原尺寸（源矩形纯算；目标矩形恒为 (0,0,input.width,input.height)，滤波同上游）
    const output: MangaPixelBuffer = mangaPixelBufferCreate(inputWidth, inputHeight, 0x00000000);
    mangaImageEditorBlit(edited,
      mangaImageEditorSourceRect(inputWidth, inputHeight, side, edited.width, edited.height),
      output, new MangaImageEditorRect(0, 0, inputWidth, inputHeight), true);
    return await mangaPixelBufferToPixelMap(output);
  }
}
