/**
 * MangaImageEditor —— 上游 data/repository/manga/translation/MangaImageEditor.kt（57 行）逐项复刻。
 * 判据：**纯计算真实现 + 不变量 oracle；像素/解码通道只留签名 + 依赖清单**。
 *
 * 上游意图（注释逐字保留语义）：Preserve reader geometry while the shared image gateway owns native
 * provider protocols. —— 用 1024x1024 正方形画布喂给图片服务（服务商只接受受支持的宽高比），
 * 回来后按原图尺寸裁回左上角，页面尺寸与阅读器几何**永不依赖模型输出尺寸**。
 *
 * 判类（docs/arkts-three-layer-spec.md §2）：
 *  | 上游成员                                               | 判类                     | 本文件状态                     |
 *  | side = max(input.width, input.height)                  | 纯算                     | 真实现 mangaImageEditorSide    |
 *  | scale = 1024f / side                                   | 纯算（Float32）          | 真实现 mangaImageEditorSquareScale |
 *  | 1024x1024 白底画布 + drawBitmap(滤波)                  | 像素（绘制）             | 只留签名（edit 内 TODO）        |
 *  | square.compress(PNG, 100) + Base64                     | 像素（编码）             | 只留签名（edit 内 TODO）        |
 *  | AiImageModels.editProtocol(model.provider.protocol)     | 纯算                     | 复用既有（domain/model/AiImageModels.ets） |
 *  | endpoint = path.takeIf { ... }                          | 纯算                     | 真实现 mangaImageEditorEndpoint |
 *  | 提示词拼接                                              | 纯算（字符串）           | 真实现 mangaImageEditorPrompt  |
 *  | gateway.generate(AiImageRequest(...))                   | 网络                     | 已落地（data/repository/ai/AiImageRepository.ets） |
 *  | BitmapFactory inJustDecodeBounds 尺寸探测               | 像素（解码）             | 只留签名（edit 内 TODO）        |
 *  | 输出尺寸 + 长宽比闸                                     | 纯算（Float32 比较）     | 真实现 mangaImageEditorAspectAccepted |
 *  | 结果图裁回原尺寸的源矩形                                | 纯算（Float32 + 截断）   | 真实现 mangaImageEditorSourceRect |
 *  | Canvas.drawBitmap(src, srcRect, dstRect, 滤波)          | 像素（绘制）             | 只留签名（edit 内 TODO）        |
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
 *  - Canvas / Paint / BitmapFactory 无对应物（见 edit 的 TODO 依赖清单）。
 *
 * TODO 共 1 个站点：edit（像素 + 编解码通道），依赖清单见该方法注释。
 * 2026-11-30 像素层（domain/reader/MangaPixelBuffer.ets）落地后本文件**仍不接线**：见 edit 的注释说明——
 * 整条链没有「取像素 -> 算 -> 写回像素」或「画字」实现体，全是滤波缩放与 PNG 编解码。
 */
import { image } from '@kit.ImageKit';
import { AiModelConfig, AiProtocol } from '../../../../domain/model/AiModels';
import { AiImageModels } from '../../../../domain/model/AiImageModels';
import { AiImageGateway } from '../../../../domain/gateway/AiImageGateway';
import { AiImageRepository } from '../../ai/AiImageRepository';
import { mangaCloudOcrKotlinTrim } from './MangaCloudOcrConfigRepository';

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

export class MangaImageEditor {
  private readonly gateway: AiImageGateway;

  constructor(gateway: AiImageGateway | null = null) {
    this.gateway = gateway === null ? new AiImageRepository() : gateway;
  }

  /**
   * 上游 suspend fun edit(input, model, path, prompt): Bitmap。
   *
   * 本批**仍未接线**（像素层 MangaPixelBuffer.ets 落地后重核）：整条链是「画布合成（缩放贴图）-> PNG 编码 ->
   * 网关请求 -> 解码探测 -> 回裁（再次缩放贴图）」，**没有一处属于本批的两类实现体**（取像素 -> 算 -> 写回像素、
   * 画字），缺口全是滤波缩放与 PNG 编解码；二者都被 MangaPixelBuffer 头注 §5 明确列为「不提供」（各自要独立
   * golden）。故只把依赖清单改准，不写自证替身。纯算术已提成 mangaImageEditorPlan（边长 / 提示词 / 端点 /
   * 源矩形），落地时直接调用，不要再算一遍：
   *  ① 1024x1024 白底画布：**铺底可做**（mangaPixelBufferCreate / mangaPixelBufferFill，白 = 0xffffffff）；
   *     但 Canvas.scale + drawBitmap(FILTER_BITMAP_FLAG) 的**滤波缩放贴图仍缺** —— mangaPixelBufferCopyInto 是
   *     replace 语义、只做等尺寸块拷贝，拿来冒充缩放贴图会静默产出未缩放的图；
   *  ② Bitmap.compress(PNG, 100)：平台侧是 ImagePacker.packToData(PixelMap, PackingOption{format:'image/png'})
   *     （api/@ohos.multimedia.image.d.ts:12927 / PackingOption :3013 / createImagePacker :4374），属**编解码通道**，
   *     不在本批范围；
   *  ③ Base64（**已可用**）：util.Base64Helper.encodeToStringSync，同目录 MangaCloudOcr.ets 末尾已有既有用法；
   *  ④ 输出尺寸探测（inJustDecodeBounds）：ImageSource.getImageInfo()（createImageSource(buf) 在 image.d.ts:4258），
   *     属编解码通道，未接；
   *  ⑤ 结果解码：createImageSource(buf).createPixelMap()（image.d.ts:4296 系列），同上未接；
   *  ⑥ 回裁贴图：源矩形由 mangaImageEditorSourceRect 给出（纯算，已就绪），但把 edited 缩放到 input 尺寸同样是
   *     滤波缩放，与 ① 是同一个缺口；
   *  ⑦ 生命周期：上游 finally 回收 square/edited，本端对应 PixelMap.release()；释放后句柄失效，调用方复用入参会
   *     拿到已释放对象 —— 所有权约定需在落地时写清楚（本批未涉及）；
   *  ⑧ 网关侧已就绪：AiImageRepository.generate(AiImageRequest) 在 data/repository/ai/AiImageRepository.ets，
   *     本方法只负责组装 AiImageRequest(model, prompt, AiImageInput('image/png', base64), endpoint)。
   */
  async edit(input: image.PixelMap, model: AiModelConfig, path: string,
    prompt: string): Promise<image.PixelMap> {
    throw new Error('TODO(滤波缩放 + PNG 编解码): MangaImageEditor.edit 需要 ① 1024 画布上的滤波缩放贴图'
      + '（createScaledBitmap/drawBitmap 的等价物）② PNG 编码（ImagePacker.packToData）③ 结果解码'
      + '（createImageSource().createPixelMap）④ 回裁滤波缩放 ⑤ PixelMap 生命周期；Base64 已可用'
      + '（util.Base64Helper）；纯算术（边长 / 缩放比 / 端点回落 / 提示词 / 源矩形 / 长宽比闸）已由'
      + ' mangaImageEditorPlan 等函数提供，网关 AiImageRepository.generate 已落地');
  }
}
