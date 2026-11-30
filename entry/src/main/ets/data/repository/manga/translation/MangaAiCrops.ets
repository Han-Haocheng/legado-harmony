/**
 * MangaAiCrops —— 上游 data/repository/manga/translation/MangaAiCrops.kt（107 行）逐项复刻。
 * 判据：AI 裁剪框与「按原图测字号」。**纯计算真实现 + 不变量 oracle；像素/解码部分只留签名 + TODO**。
 * 上游注释（语义要保留）：Unrotated crops in the decoder's displayed EXIF-corrected frame. No preview pixel rounding.
 *
 * 三层判类（docs/arkts-three-layer-spec.md §2 Q1：能脱离 UI 独立算 → 数据面 1:1 + oracle）：
 *  | 上游成员                                          | 判类                                  | 本文件状态                        |
 *  | MangaCropFrame（data class）                       | 值对象                                | 真实现（class + clone）            |
 *  | MangaCropFrame.hint(box)                           | 纯计算（1000 归一化双向映射 + 夹取）   | 真实现                            |
 *  | mangaCropFrame(region, width, height, index)       | 纯计算（外扩量 + 容器并集 + floor/ceil）| 真实现                           |
 *  | withMangaOriginalCrop(decoder, band, frame, block) | 像素/解码（decodeRegion + 缩放 + 回收） | 只留签名 + TODO                  |
 *  | measureMangaOriginalFonts(decoder, band, plan)      | 像素（getPixel + background + sourceSize）| 只留签名 + TODO                |
 *
 * TODO(像素层)：2 个 suspend 成员只留签名并抛 TODO，缺口是平台能力与未落地依赖，不是算术——
 *   ① MangaRegionDecoder.decodeRegion 的 Bitmap 瓦片（本仓 MangaRegionDecoder.ets 已是泛型接缝，Tile 取 PixelMap）；
 *   ② Bitmap.createScaledBitmap / recycle / isRecycled 的等价物（ImageKit PixelMap 缩放 + release）；
 *   ③ Bitmap.getPixel(x, y) 逐像素读数（PixelMap readPixelsToBuffer）；
 *   ④ MangaPageComposer.background(bitmap, rect)（本批已留签名，实现卡在 ③）；
 *   ⑤ MangaPageComposer.sourceSize(bitmap, region)（读像素 + 连通域）；
 *   ⑥ MangaTextBox.pixels(width, height) —— 已落地为同目录 MangaPageComposer.mangaTextBoxPixels；
 *   ⑦ mangaTranslationPreview(width, height, 1024*1024, 2048) —— 已落地在
 *      domain/model/manga/MangaTranslation.ets（落地本函数时 import，别在此重写一份比例算式）；
 *   ⑧ kotlinx.coroutines NonCancellable / ensureActive / withContext(Dispatchers.Default) 的取消面
 *      （取消后仍持有工作图直到消费者退出——这是所有权语义，不是算术，替身会静默丢语义）。
 * 纯几何（frame 构造 + hint 映射）已全部真实现，落地时本文件只补解码与逐像素动作。
 *
 * 静默数值差异（不报错只算错，审计先看这里）：
 *  1. hint 的四个夹取**上下界不同**：left/top 是 coerceIn(0f, 999f)，right/bottom 是 coerceIn(1f, 1000f)。
 *     四边都用 (0, 1000) 会让贴边框的左/上取到 1000（越界），反之会把右/下压到 0（空框）。
 *  2. hint 的算式是 `box.left * bandWidth / 1000`（先乘后除）再减 bounds.left，最后 `* 1000 / bounds.width`；
 *     改成先归一化再缩放会因 Float 精度差 1 个 unit（0..1000 的整数边界会被跨过）。
 *  3. mangaCropFrame 的 `x = maxOf((right - left) * .3f, 12_000f / width)`：12_000f / width 是 **Float 除法**，
 *     宽度超过 12000 时它 < 1，外扩量小于 1 单位；写成整数除法会直接变 0（再被 maxOf 取另一个分支）。
 *  4. `minOf(source.left - x, container?.left ?: source.left) * width / 1000` 是 **Float * Int / Int**；
 *     乘除顺序与 hint 相反（hint 是 * 1000 再 / bounds.width），两处不能统一。
 *  5. 容器并集用 min 取左上、max 取右下：容器可能完全包住源框，也可能只在一侧超出，两个方向都要并。
 *  6. 取整：左/上是 **floor**、右/下是 **ceil**（外扩取整，保证裁剪覆盖），随后分别 coerceIn(0, width-1)
 *     与 coerceIn(1, width)——右/下的下界是 1（MangaImageRegion 不能是空区间）。
 *  7. MangaImageRegion 是半开区间 [left, right) × [top, bottom)，width = right - left；把它当闭区间会让
 *     裁剪少/多一列像素，而 band 偏移 `top + band.top` 是按半开区间写的。
 *  8. band 偏移只加在 top/bottom 上（`bounds.copy(top = bounds.top + band.top, bottom = bounds.bottom + band.top)`），
 *     不是把整块 offset 平移：左右沿用解码器显示帧的绝对横坐标。
 *  9. measure 的归一化 `glyph * frame.bounds.height / bitmap.height * 1000 / frame.bandHeight` 依次是
 *     「局部像素 -> 裁剪高比 -> 带高比」，先除后乘会在整数像素上丢掉分数部分。
 * 10. `area > budget` 时整条跳过且**不扣减** budget（不是扣减后再退回）。
 * 11. samples 过滤是 `role == BODY && 不含小假名/小字 && 字母码点数 == 1`，ruby 与多字母样本都要排除。
 * 12. `reliable = ink >= 3 && ink < w*h*.65 && matching >= edge*.85f`：三个条件都要，且墨迹上限是**严格小于**。
 *
 * 形态差异：
 *  - data class MangaCropFrame -> class（readonly 字段 + clone()，沿用同目录 data class 口径）；
 *  - suspend fun <T> withMangaOriginalCrop(...) / suspend fun measureMangaOriginalFonts(...) -> Promise<T>；
 *  - android.graphics.Bitmap -> image.PixelMap（平台替身口径见同目录 MangaPageComposer.ets 文件头）；
 *    MangaRegionDecoder<Bitmap> -> MangaRegionDecoder<image.PixelMap>；
 *  - android.graphics.Rect -> MangaTextBox（归一化 0..1000）/ MangaImageRegion（像素，半开区间），上游本就两者混用；
 *  - 只在类型位置出现的 MangaAiGeometry / MangaSourceGlyph / MangaGlyphRole / MangaFontMeasurement /
 *    MangaFontEvidence 不 import（TODO 落地时再按需引入），避免把整张模型图拖进可达闭包。
 */
import { image } from '@kit.ImageKit';
import {
  MangaTextBox, MangaTranslatedRegion, MangaTranslationBand, MangaTranslationPlan
} from '../../../../domain/model/manga/MangaTranslation';
import { MangaImageRegion, MangaRegionDecoder } from '../../../../domain/reader/MangaRegionDecoder';

/** 上游 kotlin.math.floor 后接 toInt()：正数截断与 floor 同值，负数按 flo 语义（本处坐标非负）。 */
function mangaFloorToInt(value: number): number {
  return Math.trunc(Math.floor(value));
}

/** 上游 kotlin.math.ceil 后接 toInt()。 */
function mangaCeilToInt(value: number): number {
  return Math.trunc(Math.ceil(value));
}

/** 上游 coerceIn(min, max)（Int）。 */
function mangaClampInt(value: number, minimum: number, maximum: number): number {
  return Math.min(Math.max(value, minimum), maximum);
}

/** 上游 coerceIn(min, max)（Float）。 */
function mangaClampFloat(value: number, minimum: number, maximum: number): number {
  return Math.min(Math.max(value, minimum), maximum);
}

/**
 * 上游 data class MangaCropFrame：解码器**显示帧（EXIF 已校正）**里的未旋转裁剪框，
 * bandWidth/bandHeight 是该帧的整幅尺寸（不是裁剪框自身尺寸）。
 */
export class MangaCropFrame {
  readonly id: string;
  readonly regionId: string;
  readonly bounds: MangaImageRegion;
  readonly bandWidth: number;
  readonly bandHeight: number;

  constructor(id: string, regionId: string, bounds: MangaImageRegion, bandWidth: number, bandHeight: number) {
    this.id = id;
    this.regionId = regionId;
    this.bounds = bounds;
    this.bandWidth = bandWidth;
    this.bandHeight = bandHeight;
  }

  /** 上游 data class copy()：本端只做整实例重建（同目录 data class 口径）。 */
  clone(): MangaCropFrame {
    return new MangaCropFrame(this.id, this.regionId,
      new MangaImageRegion(this.bounds.left, this.bounds.top, this.bounds.right, this.bounds.bottom),
      this.bandWidth, this.bandHeight);
  }

  /**
   * 上游 fun hint(box)：把整幅归一化框（0..1000）映射到**裁剪框自己的**归一化坐标，并夹进 0..999 / 1..1000。
   * 先乘后除，四个夹取上下界不同（见静默数值差异 1、2）。
   */
  hint(box: MangaTextBox): MangaTextBox {
    return new MangaTextBox(
      mangaClampFloat((box.left * this.bandWidth / 1000 - this.bounds.left) * 1000 / this.bounds.width, 0, 999),
      mangaClampFloat((box.top * this.bandHeight / 1000 - this.bounds.top) * 1000 / this.bounds.height, 0, 999),
      mangaClampFloat((box.right * this.bandWidth / 1000 - this.bounds.left) * 1000 / this.bounds.width, 1, 1000),
      mangaClampFloat((box.bottom * this.bandHeight / 1000 - this.bounds.top) * 1000 / this.bounds.height, 1, 1000));
  }
}

/**
 * 上游 fun mangaCropFrame(region, width, height, index)：按源框相对外扩（横 30% / 竖 20%，且不小于
 * 12000/边长）与 AI 容器框的并集，得到外扩裁剪框；左/上 floor、右/下 ceil（裁剪必须覆盖源框）。
 */
export function mangaCropFrame(region: MangaTranslatedRegion, width: number, height: number,
  index: number): MangaCropFrame {
  const source = region.textBox;
  const padX = Math.max((source.right - source.left) * 0.3, 12000 / width);
  const padY = Math.max((source.bottom - source.top) * 0.2, 12000 / height);
  const geometry = region.aiGeometry;
  const container = geometry === null ? null : geometry.containerBox;
  const left = Math.min(source.left - padX, container === null ? source.left : container.left) * width / 1000;
  const top = Math.min(source.top - padY, container === null ? source.top : container.top) * height / 1000;
  const right = Math.max(source.right + padX, container === null ? source.right : container.right) * width / 1000;
  const bottom = Math.max(source.bottom + padY, container === null ? source.bottom : container.bottom) * height / 1000;
  return new MangaCropFrame('crop-' + index, region.id,
    new MangaImageRegion(mangaClampInt(mangaFloorToInt(left), 0, width - 1),
      mangaClampInt(mangaFloorToInt(top), 0, height - 1),
      mangaClampInt(mangaCeilToInt(right), 1, width),
      mangaClampInt(mangaCeilToInt(bottom), 1, height)),
    width, height);
}

/**
 * 上游 suspend fun <T> withMangaOriginalCrop(decoder, band, frame, block)：按预览采样解码**原图**裁剪
 * （top/bottom 加 band 偏移），尺寸不符时缩放到预览尺寸，并在消费者退出后只回收自己创建的副本。
 * 整条是解码/像素/所有权通道，纯几何已由 MangaCropFrame.hint 提供。
 */
export async function withMangaOriginalCrop<T>(decoder: MangaRegionDecoder<image.PixelMap>,
  band: MangaTranslationBand, frame: MangaCropFrame, block: (tile: image.PixelMap) => Promise<T>): Promise<T> {
  throw new Error('TODO(依赖像素层): MangaAiCrops.withMangaOriginalCrop 需要 ① decodeRegion 的 PixelMap 瓦片、'
    + '② createScaledBitmap / recycle 等价物、③ NonCancellable/ensureActive 的取消面，以及'
    + ' mangaTranslationPreview(bounds.width, bounds.height, 1024*1024, 2048) 的采样尺寸');
}

/**
 * 上游 suspend fun measureMangaOriginalFonts(decoder, band, plan)：在**原图**裁剪的像素上测字形高
 * （BODY 且单字母码点样本取中位数；否则用 sourceSize 墨迹高度），只有可靠才写入 fontMeasurement。
 * 整条是逐像素通道，纯几何（frame + hint）已真实现。
 */
export async function measureMangaOriginalFonts(decoder: MangaRegionDecoder<image.PixelMap>,
  band: MangaTranslationBand, plan: MangaTranslationPlan): Promise<MangaTranslationPlan> {
  throw new Error('TODO(依赖像素层): MangaAiCrops.measureMangaOriginalFonts 需要 ① decodeRegion、'
    + '② Bitmap.getPixel 等价接口、③ MangaPageComposer.background、④ MangaPageComposer.sourceSize、'
    + '⑤ MangaTextBox.pixels（已落地为 mangaTextBoxPixels），以及 8MB 预算的逐条跳过口径');
}
